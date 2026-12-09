"""Export trained LightGBM / XGBoost trade-filter models to pure MQL5 (MLFilter.mqh)."""

from __future__ import annotations

import argparse
import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Sequence, Tuple

import joblib
import numpy as np
import pandas as pd

from Python.models.train_model import train_and_evaluate
from Python.smc_schema import NUMERIC_MODEL_FEATURES, preprocess_features


@dataclass(frozen=True)
class FlatTreeNode:
    """Flattened decision-tree node for deterministic MQL5 evaluation."""

    feat_idx: int      # -1 indicates a leaf node
    threshold: float   # Split threshold
    left: int          # Child offset when condition holds (<= for LGB, < for XGB)
    right: int         # Child offset otherwise
    leaf_val: float    # Leaf contribution in log-odds space
    use_lt: bool       # False => <= (LightGBM), True => < (XGBoost)


def _flatten_lgb_tree(tree_struct: Dict[str, Any]) -> List[FlatTreeNode]:
    """Flatten a LightGBM tree_structure dictionary into pre-order FlatTreeNodes."""
    nodes: List[FlatTreeNode] = []

    def visit(node: Dict[str, Any]) -> int:
        idx = len(nodes)
        if "leaf_value" in node:
            nodes.append(
                FlatTreeNode(
                    feat_idx=-1,
                    threshold=0.0,
                    left=-1,
                    right=-1,
                    leaf_val=float(node["leaf_value"]),
                    use_lt=False,
                )
            )
            return idx

        nodes.append(FlatTreeNode(-1, 0.0, -1, -1, 0.0, False))
        left_idx = visit(node["left_child"])
        right_idx = visit(node["right_child"])
        nodes[idx] = FlatTreeNode(
            feat_idx=int(node["split_feature"]),
            threshold=float(node["threshold"]),
            left=left_idx,
            right=right_idx,
            leaf_val=0.0,
            use_lt=False,
        )
        return idx

    visit(tree_struct)
    return nodes


def _extract_xgb_raw_trees(clf: Any) -> Tuple[float, List[List[FlatTreeNode]]]:
    """Parse exact float32 XGBoost model from save_raw(raw_format='json')."""
    raw = json.loads(clf.get_booster().save_raw(raw_format="json").decode("utf-8"))
    raw_bs = raw["learner"]["learner_model_param"]["base_score"]
    if isinstance(raw_bs, str):
        base_prob = float(raw_bs.strip().lstrip("[").rstrip("]").split(",")[0])
    elif isinstance(raw_bs, list):
        base_prob = float(raw_bs[0])
    else:
        base_prob = float(raw_bs)
    base_prob = min(1.0 - 1e-7, max(1e-7, base_prob))
    base_margin = math.log(base_prob / (1.0 - base_prob))

    trees: List[List[FlatTreeNode]] = []
    for t in raw["learner"]["gradient_booster"]["model"]["trees"]:
        lc = t["left_children"]
        rc = t["right_children"]
        sc = t["split_conditions"]
        si = t["split_indices"]
        t_nodes: List[FlatTreeNode] = []
        for idx in range(len(lc)):
            if lc[idx] == -1:
                t_nodes.append(
                    FlatTreeNode(
                        feat_idx=-1,
                        threshold=0.0,
                        left=-1,
                        right=-1,
                        leaf_val=float(sc[idx]),
                        use_lt=True,
                    )
                )
            else:
                t_nodes.append(
                    FlatTreeNode(
                        feat_idx=int(si[idx]),
                        threshold=float(sc[idx]),
                        left=int(lc[idx]),
                        right=int(rc[idx]),
                        leaf_val=0.0,
                        use_lt=True,
                    )
                )
        trees.append(t_nodes)
    return base_margin, trees


def extract_model_trees(
    clf: Any,
    model_type: str,
    features: Sequence[str] = NUMERIC_MODEL_FEATURES,
) -> Tuple[float, bool, List[List[FlatTreeNode]]]:
    """Extract (base_margin, use_lt, list_of_flattened_trees) from LightGBM or XGBoost."""
    kind = model_type.lower()
    if kind == "lightgbm":
        dump = clf.booster_.dump_model()
        trees = [_flatten_lgb_tree(t["tree_structure"]) for t in dump["tree_info"]]
        return 0.0, False, trees
    if kind == "xgboost":
        base_margin, trees = _extract_xgb_raw_trees(clf)
        return base_margin, True, trees
    raise ValueError(f"Unsupported model_type '{model_type}'.")


def evaluate_flat_trees(
    x_rows: np.ndarray,
    base_margin: float,
    use_lt: bool,
    trees: Sequence[Sequence[FlatTreeNode]],
) -> np.ndarray:
    """Pure Python mirror of the MQL5 flat-tree evaluator for parity verification."""
    n = x_rows.shape[0]
    probs = np.empty(n, dtype=float)
    for r in range(n):
        row = x_rows[r]
        margin = base_margin
        for tree in trees:
            idx = 0
            while True:
                node = tree[idx]
                if node.feat_idx < 0:
                    margin += node.leaf_val
                    break
                val = np.float32(row[node.feat_idx])
                thresh = np.float32(node.threshold) if use_lt else float(node.threshold)
                cmp_val = val if use_lt else float(row[node.feat_idx])
                go_left = (cmp_val < thresh) if use_lt else (cmp_val <= thresh)
                idx = node.left if go_left else node.right
        probs[r] = 1.0 / (1.0 + math.exp(-max(-50.0, min(50.0, margin))))
    return probs


def verify_model_parity(
    clf: Any,
    model_type: str,
    x_df: pd.DataFrame,
    tol: float = 1e-4,
) -> float:
    """Assert flattened tree predictions match scikit/GBDT predict_proba within tolerance."""
    base_margin, use_lt, trees = extract_model_trees(clf, model_type, list(x_df.columns))
    if model_type.lower() == "lightgbm":
        # LightGBM compares raw float64 feature values against double thresholds
        flat_probs = evaluate_flat_trees(x_df.to_numpy(dtype=float), base_margin, use_lt, trees)
    else:
        # XGBoost splits internally on float32 inputs
        x_f32 = x_df.to_numpy(dtype=np.float32)
        flat_probs = evaluate_flat_trees(x_f32.astype(float), base_margin, use_lt, trees)
    py_probs = clf.predict_proba(x_df)[:, 1]
    max_diff = float(np.max(np.abs(flat_probs - py_probs)))
    if max_diff > tol:
        raise AssertionError(
            f"Tree parity mismatch for {model_type}: max_diff={max_diff:.6f} > {tol}"
        )
    return max_diff


def _format_model_block(
    tag: str,
    symbol_prefix: str,
    model_type: str,
    threshold: float,
    base_margin: float,
    use_lt: bool,
    trees: Sequence[Sequence[FlatTreeNode]],
) -> str:
    """Emit static MQL5 node arrays and evaluator helper for one GBDT ensemble."""
    flat_nodes: List[FlatTreeNode] = []
    tree_roots: List[int] = []
    for tree in trees:
        offset = len(flat_nodes)
        tree_roots.append(offset)
        for node in tree:
            flat_nodes.append(
                FlatTreeNode(
                    feat_idx=node.feat_idx,
                    threshold=node.threshold,
                    left=(node.left + offset) if node.left >= 0 else -1,
                    right=(node.right + offset) if node.right >= 0 else -1,
                    leaf_val=node.leaf_val,
                    use_lt=use_lt,
                )
            )

    lines: List[str] = []
    lines.append(f"// --- Model [{tag}] ({model_type}, sym='{symbol_prefix}', trees={len(trees)}, nodes={len(flat_nodes)}, th={threshold:.4f}) ---")
    lines.append(f"static const int    g_{tag}_Roots[{len(tree_roots)}] = {{" + ", ".join(str(r) for r in tree_roots) + "};")
    lines.append(f"static const int    g_{tag}_Feat[{len(flat_nodes)}]  = {{" + ", ".join(str(n.feat_idx) for n in flat_nodes) + "};")
    lines.append(f"static const int    g_{tag}_Left[{len(flat_nodes)}]  = {{" + ", ".join(str(n.left) for n in flat_nodes) + "};")
    lines.append(f"static const int    g_{tag}_Right[{len(flat_nodes)}] = {{" + ", ".join(str(n.right) for n in flat_nodes) + "};")
    lines.append(f"static const double g_{tag}_Thresh[{len(flat_nodes)}] = {{" + ", ".join(f"{n.threshold:.10g}" for n in flat_nodes) + "};")
    lines.append(f"static const double g_{tag}_Leaf[{len(flat_nodes)}]   = {{" + ", ".join(f"{n.leaf_val:.10g}" for n in flat_nodes) + "};")
    lines.append("")
    lines.append(f"double EvalMLModel_{tag}(const double &f[])")
    lines.append("{")
    lines.append(f"   double margin = {base_margin:.12g};")
    lines.append(f"   int treeCount = {len(tree_roots)};")
    lines.append("   for(int t = 0; t < treeCount; t++)")
    lines.append("   {")
    lines.append(f"      int idx = g_{tag}_Roots[t];")
    lines.append("      while(idx >= 0)")
    lines.append("      {")
    lines.append(f"         int feat = g_{tag}_Feat[idx];")
    lines.append("         if(feat < 0)")
    lines.append("         {")
    lines.append(f"            margin += g_{tag}_Leaf[idx];")
    lines.append("            break;")
    lines.append("         }")
    cmp_op = "<" if use_lt else "<="
    if use_lt:
        lines.append(f"         idx = ((float)f[feat] {cmp_op} (float)g_{tag}_Thresh[idx]) ? g_{tag}_Left[idx] : g_{tag}_Right[idx];")
    else:
        lines.append(f"         idx = (f[feat] {cmp_op} g_{tag}_Thresh[idx]) ? g_{tag}_Left[idx] : g_{tag}_Right[idx];")
    lines.append("      }")
    lines.append("   }")
    lines.append("   if(margin > 50.0) margin = 50.0;")
    lines.append("   if(margin < -50.0) margin = -50.0;")
    lines.append("   return (1.0 / (1.0 + MathExp(-margin)));")
    lines.append("}")
    lines.append("")
    return "\n".join(lines)


def generate_ml_filter_mqh(
    models: Sequence[Tuple[str, str, Dict[str, Any]]],
    output_path: Path,
) -> None:
    """Generate complete MQL5/Include/SMC/MLFilter.mqh with feature extraction and symbol routing."""
    if not models:
        raise ValueError("At least one trained model bundle is required.")

    model_blocks: List[str] = []
    dispatch_score_branches: List[str] = []
    dispatch_thresh_branches: List[str] = []
    dispatch_name_branches: List[str] = []
    default_tag = models[-1][0]
    default_thresh = float(models[-1][2]["threshold"])
    default_name = f"{default_tag}:{models[-1][2]['model_type']}"

    for tag, sym_prefix, artifact in models:
        mtype = str(artifact["model_type"])
        thresh = float(artifact["threshold"])
        clf = artifact["model"]
        base_margin, use_lt, trees = extract_model_trees(clf, mtype, artifact["features"])
        model_blocks.append(_format_model_block(tag, sym_prefix, mtype, thresh, base_margin, use_lt, trees))
        if sym_prefix != "DEFAULT":
            dispatch_score_branches.append(
                f'   if(StringFind(upperSym, "{sym_prefix}") >= 0) return EvalMLModel_{tag}(features);'
            )
            dispatch_thresh_branches.append(
                f'   if(StringFind(upperSym, "{sym_prefix}") >= 0) return {thresh:.4f};'
            )
            dispatch_name_branches.append(
                f'   if(StringFind(upperSym, "{sym_prefix}") >= 0) return "{tag}:{mtype}";'
            )

    header = f"""//+------------------------------------------------------------------+
//|                                                     MLFilter.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
// Auto-generated by Python/models/export_mql5.py — DO NOT EDIT MANUALLY.
#ifndef __IMSF_MLFILTER_MQH__
#define __IMSF_MLFILTER_MQH__

#include "Types.mqh"
#include "Utilities.mqh"
#include "MarketData.mqh"
#include "TimeframeManager.mqh"

#define IMSF_ML_FEATURE_COUNT {len(NUMERIC_MODEL_FEATURES)}

"""

    body = "\n".join(model_blocks)
    footer = f"""double DispatchMLProbability(const string symbol, const double &features[])
{{
   string upperSym = symbol;
   StringToUpper(upperSym);
{chr(10).join(dispatch_score_branches)}
   return EvalMLModel_{default_tag}(features);
}}

double DispatchMLThreshold(const string symbol)
{{
   string upperSym = symbol;
   StringToUpper(upperSym);
{chr(10).join(dispatch_thresh_branches)}
   return {default_thresh:.4f};
}}

string DispatchMLModelName(const string symbol)
{{
   string upperSym = symbol;
   StringToUpper(upperSym);
{chr(10).join(dispatch_name_branches)}
   return "{default_name}";
}}

//+------------------------------------------------------------------+
//| Class CMLFilter                                                  |
//| Extracts the canonical 21-feature vector matching                |
//| Python/smc_schema.py and runs native GBDT inference in MQL5.     |
//+------------------------------------------------------------------+
class CMLFilter
{{
private:
   bool   m_enabled;
   double m_thresholdOverride;

   static int BiasToInt(const ENUM_TREND_BIAS b)
   {{
      if(b == BIAS_BULLISH) return 1;
      if(b == BIAS_BEARISH) return -1;
      return 0;
   }}

   static int SessionCodeUTC(const datetime barTime)
   {{
      long gmtOffset = TimeCurrent() - TimeGMT();
      datetime utcTime = (datetime)(barTime - gmtOffset);
      MqlDateTime dt;
      TimeToStruct(utcTime, dt);
      int h = dt.hour;
      if(h >= 8 && h < 13)  return 1; // London
      if(h >= 13 && h <= 21) return 2; // NY
      return 0;                        // Asian
   }}

   static double HourUTC(const datetime barTime)
   {{
      long gmtOffset = TimeCurrent() - TimeGMT();
      datetime utcTime = (datetime)(barTime - gmtOffset);
      MqlDateTime dt;
      TimeToStruct(utcTime, dt);
      return (double)dt.hour;
   }}

public:
   CMLFilter() : m_enabled(false), m_thresholdOverride(0.0) {{}}
   ~CMLFilter() {{}}

   void   SetEnabled(const bool enabled)           {{ m_enabled = enabled; }}
   bool   IsEnabled() const                        {{ return m_enabled; }}
   void   SetThresholdOverride(const double th)    {{ m_thresholdOverride = th; }}

   double GetEffectiveThreshold(const string symbol) const
   {{
      if(m_thresholdOverride > 0.0 && m_thresholdOverride < 1.0)
         return m_thresholdOverride;
      return DispatchMLThreshold(symbol);
   }}

   string GetActiveModelName(const string symbol) const
   {{
      return DispatchMLModelName(symbol);
   }}

   // Builds the 21-element feature vector matching Python/smc_schema.py NUMERIC_MODEL_FEATURES
   void BuildFeatureVector(const string symbol,
                           const CMarketData &macroData,
                           const CMarketData &triggerData,
                           const double closePrice,
                           const double openPrice,
                           const double highPrice,
                           const double lowPrice,
                           const datetime barTime,
                           const double atr,
                           const bool hasTriggerSweep,
                           const SLiquiditySweep &sweep,
                           const bool hasTriggerCHoCH,
                           const SSignalSetup &setup,
                           double &outFeatures[]) const
   {{
      ArrayResize(outFeatures, IMSF_ML_FEATURE_COUNT);
      ArrayInitialize(outFeatures, 0.0);
      double safeAtr = (atr > 0.0) ? atr : MathMax(0.00001, highPrice - lowPrice);

      // 0: Distance_To_Nearest_OB_ATR (clipped [0, 20])
      double minObDist = 99.0;
      for(int i = 0; i < triggerData.TotalOrderBlocks(); i++)
      {{
         SOrderBlock ob;
         if(triggerData.GetOrderBlock(i, ob) && !ob.isMitigated)
         {{
            double mid = (ob.highPrice + ob.lowPrice) * 0.5;
            double d = MathAbs(closePrice - mid) / safeAtr;
            if(d < minObDist) minObDist = d;
         }}
      }}
      outFeatures[0] = MathMin(20.0, MathMax(0.0, minObDist));

      // 1: HTF_Bias, 2: Trigger_Bias
      int htfBias  = BiasToInt(macroData.GetTrendBias());
      int trigBias = BiasToInt(triggerData.GetTrendBias());
      outFeatures[1] = (double)htfBias;
      outFeatures[2] = (double)trigBias;

      // 3: Active_Zone_Strength_Score
      int bestZoneScore = 0;
      for(int z = 0; z < triggerData.TotalZones(); z++)
      {{
         SZone zn;
         if(triggerData.GetZone(z, zn) && zn.mitigationState != STATE_MITIGATED)
         {{
            if(closePrice >= (zn.bottomPrice - safeAtr) && closePrice <= (zn.topPrice + safeAtr))
            {{
               if(zn.strengthScore > bestZoneScore)
                  bestZoneScore = zn.strengthScore;
            }}
         }}
      }}
      outFeatures[3] = (double)bestZoneScore;

      // 4: Is_Sweep_Forming (active sweep on closed bar 1)
      outFeatures[4] = (hasTriggerSweep && sweep.barIndex == 1) ? 1.0 : 0.0;

      // 5: In_FVG, 6: Distance_To_Nearest_FVG_ATR (clipped [0, 20])
      int inFvg = 0;
      double minFvgDist = 99.0;
      for(int f = 0; f < triggerData.TotalFVGs(); f++)
      {{
         SFairValueGap fvg;
         if(triggerData.GetFVG(f, fvg) && fvg.state != STATE_MITIGATED)
         {{
            if(closePrice >= fvg.bottomPrice && closePrice <= fvg.topPrice)
               inFvg = 1;
            double d = MathAbs(closePrice - fvg.midPrice) / safeAtr;
            if(d < minFvgDist) minFvgDist = d;
         }}
      }}
      outFeatures[5] = (double)inFvg;
      outFeatures[6] = MathMin(20.0, MathMax(0.0, minFvgDist));

      // 7: Body_ATR_Ratio, 8: Upper_Wick_Ratio, 9: Lower_Wick_Ratio
      double range = highPrice - lowPrice;
      outFeatures[7] = MathAbs(closePrice - openPrice) / safeAtr;
      outFeatures[8] = (range > 0.0) ? ((highPrice - MathMax(openPrice, closePrice)) / range) : 0.0;
      outFeatures[9] = (range > 0.0) ? ((MathMin(openPrice, closePrice) - lowPrice) / range) : 0.0;

      // 10: Session_Code, 11: Setup_Direction, 12: HTF_Setup_Aligned
      int setupDir = (setup.direction == SIGNAL_BUY) ? 1 : ((setup.direction == SIGNAL_SELL) ? -1 : 0);
      outFeatures[10] = (double)SessionCodeUTC(barTime);
      outFeatures[11] = (double)setupDir;
      outFeatures[12] = (htfBias != 0 && htfBias == setupDir) ? 1.0 : 0.0;

      // 13: Setup_Score, 14: Risk_Reward, 15: SL_ATR_Dist, 16: Has_HTF_POI, 17: Has_CHoCH
      outFeatures[13] = (double)setup.confluenceScore;
      outFeatures[14] = setup.riskReward;
      outFeatures[15] = MathAbs(setup.entryPrice - setup.stopLoss) / safeAtr;
      outFeatures[16] = setup.hasHTFZoneOrOB ? 1.0 : 0.0;
      outFeatures[17] = hasTriggerCHoCH ? 1.0 : 0.0;

      // 18: Hour_UTC, 19: Range_ATR, 20: Close_Pos
      outFeatures[18] = HourUTC(barTime);
      outFeatures[19] = MathMin(10.0, MathMax(0.0, range / safeAtr));
      outFeatures[20] = (range > 0.0) ? MathMin(1.0, MathMax(0.0, (closePrice - lowPrice) / range)) : 0.5;
   }}

   double PredictFromFeatures(const string symbol, const double &features[]) const
   {{
      return DispatchMLProbability(symbol, features);
   }}

   // Evaluates live 3-tier MTF setup against symbol-matched GBDT threshold
   bool EvaluateSetup(const string symbol,
                      CTimeframeManager &mtf,
                      const double atr,
                      const SSignalSetup &setup,
                      double &outProb,
                      double &outThresh) const
   {{
      outThresh = GetEffectiveThreshold(symbol);
      outProb   = 1.0;

      if(!m_enabled)
         return true;

      CMarketData* macroData   = mtf.GetMacroData();
      CMarketData* triggerData = mtf.GetTriggerData();
      if(macroData == NULL || triggerData == NULL)
         return true;

      ENUM_TIMEFRAMES trigTF = (mtf.TriggerTimeframe() == PERIOD_CURRENT) ? (ENUM_TIMEFRAMES)_Period : mtf.TriggerTimeframe();
      MqlRates bar1[];
      ArraySetAsSeries(bar1, true);
      if(CopyRates(symbol, trigTF, 1, 1, bar1) != 1)
         return true;

      double features[];
      BuildFeatureVector(symbol,
                         *macroData,
                         *triggerData,
                         bar1[0].close,
                         bar1[0].open,
                         bar1[0].high,
                         bar1[0].low,
                         bar1[0].time,
                         atr,
                         mtf.HasActiveTriggerSweep(),
                         mtf.GetLatestTriggerSweep(),
                         mtf.HasTriggerCHoCH(),
                         setup,
                         features);

      outProb = DispatchMLProbability(symbol, features);
      return (outProb >= outThresh);
   }}
}};

#endif // __IMSF_MLFILTER_MQH__
"""

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(header + body + footer, encoding="utf-8")


def build_and_export_from_data(
    data_dir: Path,
    output_mqh: Path,
    train_ratio: float = 0.70,
    file_prefix: str = "auto",
) -> Dict[str, Any]:
    """Train per-symbol + combined M15 filters on chronological training splits and export MQL5."""
    symbols = ["EURUSD", "GBPUSD", "USDJPY", "XAUUSD"]
    bundle_list: List[Tuple[str, str, Dict[str, Any]]] = []
    parity_report: Dict[str, Any] = {}
    combined_dfs: List[pd.DataFrame] = []

    parity_prefixes = {
        "XAUUSD": ("smc_v3_xaulim", "smc_v3", "smc_v2"),
        "EURUSD": ("smc_v3_fxptp", "smc_v3", "smc_v2"),
        "GBPUSD": ("smc_v3_fxptp", "smc_v3", "smc_v2"),
        "USDJPY": ("smc_v3_fxptp", "smc_v3", "smc_v2"),
    }

    for sym in symbols:
        if file_prefix == "auto":
            csv_path = data_dir / f"smc_v2_{sym}_M15.csv"
            for pref in parity_prefixes.get(sym, ("smc_v3", "smc_v2")):
                cand = data_dir / f"{pref}_{sym}_M15.csv"
                if cand.exists():
                    csv_path = cand
                    break
        else:
            csv_path = data_dir / f"{file_prefix}_{sym}_M15.csv"
        if not csv_path.exists():
            continue
        df = pd.read_csv(csv_path)
        combined_dfs.append(df)

        clf, report = train_and_evaluate(df, model_type="auto", train_ratio=train_ratio)
        best = report["best_summary"]
        setups = df[df["Setup_Direction"] != 0].sort_values("Epoch").reset_index(drop=True)
        x_all, _ = preprocess_features(setups)
        max_diff = verify_model_parity(clf, best["model_type"], x_all)

        artifact = {
            "model": clf,
            "model_type": best["model_type"],
            "features": report["features"],
            "threshold": best["threshold"],
        }
        bundle_list.append((sym, sym, artifact))
        parity_report[sym] = {
            "model_type": best["model_type"],
            "threshold": best["threshold"],
            "oos_roc_auc": best["oos_roc_auc"],
            "oos_pf": best["backtest_comparison"]["ml_filtered"]["profit_factor"],
            "base_pf": best["backtest_comparison"]["baseline"]["profit_factor"],
            "max_tree_parity_diff": round(max_diff, 8),
        }

    if combined_dfs:
        comb = pd.concat(combined_dfs, ignore_index=True)
        clf_c, rep_c = train_and_evaluate(comb, model_type="auto", train_ratio=train_ratio)
        best_c = rep_c["best_summary"]
        setups_c = comb[comb["Setup_Direction"] != 0].sort_values("Epoch").reset_index(drop=True)
        x_c, _ = preprocess_features(setups_c)
        max_diff_c = verify_model_parity(clf_c, best_c["model_type"], x_c)
        artifact_c = {
            "model": clf_c,
            "model_type": best_c["model_type"],
            "features": rep_c["features"],
            "threshold": best_c["threshold"],
        }
        bundle_list.append(("DEFAULT", "DEFAULT", artifact_c))
        parity_report["DEFAULT"] = {
            "model_type": best_c["model_type"],
            "threshold": best_c["threshold"],
            "oos_roc_auc": best_c["oos_roc_auc"],
            "oos_pf": best_c["backtest_comparison"]["ml_filtered"]["profit_factor"],
            "base_pf": best_c["backtest_comparison"]["baseline"]["profit_factor"],
            "max_tree_parity_diff": round(max_diff_c, 8),
        }

    generate_ml_filter_mqh(bundle_list, output_mqh)
    return parity_report


def main() -> None:
    parser = argparse.ArgumentParser(description="Export trained LightGBM/XGBoost filter to MQL5 MLFilter.mqh")
    parser.add_argument("--joblib", type=Path, default=None, help="Single .joblib artifact to export.")
    parser.add_argument("--data-dir", type=Path, default=Path("Python/data"), help="Directory containing smc_v2_*_M15.csv.")
    parser.add_argument("--output", type=Path, default=Path("MQL5/Include/SMC/MLFilter.mqh"), help="Target MQL5 header.")
    parser.add_argument("--prefix", type=str, default="auto", help="Dataset prefix ('auto', 'smc_v3', or 'smc_v2').")
    parser.add_argument("--train-ratio", type=float, default=0.70, help="Chronological training fraction.")
    args = parser.parse_args()

    if args.joblib is not None:
        art = joblib.load(args.joblib)
        generate_ml_filter_mqh([("DEFAULT", "DEFAULT", art)], args.output)
        print(f"Exported single model from {args.joblib} -> {args.output}")
        return

    report = build_and_export_from_data(
        args.data_dir, args.output, train_ratio=args.train_ratio, file_prefix=args.prefix
    )
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
