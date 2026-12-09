"""LightGBM & XGBoost trade-filtering classifier training and OOS validation."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any, Dict, Optional, Tuple

import joblib
import numpy as np
import pandas as pd
from scipy.stats import binomtest
from sklearn.metrics import brier_score_loss, precision_score, roc_auc_score
from sklearn.model_selection import TimeSeriesSplit

from Python.backtest.vector_backtester import BacktestConfig, compare_baseline_vs_ml
from Python.smc_schema import (
    NUMERIC_MODEL_FEATURES,
    TARGET_COLUMN,
    generate_synthetic_smc_dataset,
    preprocess_features,
)

try:
    from lightgbm import LGBMClassifier
except ImportError:  # pragma: no cover
    LGBMClassifier = None

try:
    from xgboost import XGBClassifier
except ImportError:  # pragma: no cover
    XGBClassifier = None


def _build_classifier(model_type: str, random_state: int = 42) -> Any:
    """Instantiate a regularized gradient-boosted tree classifier."""
    kind = model_type.lower()
    if kind == "lightgbm":
        if LGBMClassifier is None:
            raise ImportError("lightgbm is not installed.")
        return LGBMClassifier(
            n_estimators=120,
            learning_rate=0.03,
            max_depth=3,
            num_leaves=7,
            min_child_samples=25,
            subsample=0.80,
            colsample_bytree=0.80,
            reg_alpha=1.0,
            reg_lambda=2.0,
            random_state=random_state,
            verbose=-1,
        )
    if kind == "xgboost":
        if XGBClassifier is None:
            raise ImportError("xgboost is not installed.")
        return XGBClassifier(
            n_estimators=120,
            learning_rate=0.03,
            max_depth=3,
            min_child_weight=10,
            subsample=0.80,
            colsample_bytree=0.80,
            reg_alpha=1.0,
            reg_lambda=2.0,
            eval_metric="logloss",
            random_state=random_state,
            n_jobs=1,
        )
    raise ValueError(f"Unsupported model_type '{model_type}'. Expected 'lightgbm' or 'xgboost'.")


def _select_best_threshold(
    y_true: np.ndarray,
    probs: np.ndarray,
    realized_r: Optional[np.ndarray] = None,
) -> float:
    """Choose probability threshold from out-of-fold training probabilities."""
    base_wr = float(np.mean(y_true)) if len(y_true) > 0 else 0.35
    dynamic = [round(float(np.clip(base_wr + d, 0.25, 0.65)), 2) for d in (0.02, 0.05, 0.08, 0.12)]
    candidates = sorted(set(dynamic + [0.35, 0.40, 0.45, 0.50, 0.55]))

    best_thresh = round(float(np.clip(base_wr + 0.03, 0.30, 0.50)), 2)
    best_score = -np.inf

    for th in candidates:
        mask = probs >= th
        count = int(np.sum(mask))
        if count < max(15, int(0.15 * len(y_true))):
            continue
        if realized_r is not None:
            mean_r = float(np.mean(realized_r[mask]))
            score = mean_r * np.sqrt(count)
        else:
            wr = float(np.mean(y_true[mask]))
            # Proxy 2R expectancy weighted gently by sqrt(sample size)
            score = (wr * 2.0 - (1.0 - wr)) * np.sqrt(count)
        if score > best_score:
            best_score = score
            best_thresh = th

    return best_thresh


def _compute_oof_probabilities(
    model_type: str,
    x_train: pd.DataFrame,
    y_train: pd.Series,
    seed: int,
    realized_r_train: Optional[np.ndarray] = None,
) -> Tuple[np.ndarray, np.ndarray, Optional[np.ndarray]]:
    """Generate chronological out-of-fold probabilities on x_train to calibrate threshold without leakage."""
    y_arr = y_train.to_numpy(dtype=int)
    n_samples = len(x_train)
    n_splits = 3 if n_samples >= 120 else 2
    tscv = TimeSeriesSplit(n_splits=n_splits)

    oof_probs = np.full(n_samples, np.nan, dtype=float)
    for tr_idx, val_idx in tscv.split(x_train):
        if len(np.unique(y_arr[tr_idx])) < 2:
            continue
        fold_clf = _build_classifier(model_type, random_state=seed)
        fold_clf.fit(x_train.iloc[tr_idx], y_train.iloc[tr_idx])
        oof_probs[val_idx] = fold_clf.predict_proba(x_train.iloc[val_idx])[:, 1]

    valid_mask = ~np.isnan(oof_probs)
    if np.sum(valid_mask) < 20:
        # Fallback for tiny datasets: fit on first 75% and score last 25%
        cut = max(10, int(n_samples * 0.75))
        fold_clf = _build_classifier(model_type, random_state=seed)
        fold_clf.fit(x_train.iloc[:cut], y_train.iloc[:cut])
        sub_r = realized_r_train[cut:] if realized_r_train is not None else None
        return y_arr[cut:], fold_clf.predict_proba(x_train.iloc[cut:])[:, 1], sub_r

    sub_r = realized_r_train[valid_mask] if realized_r_train is not None else None
    return y_arr[valid_mask], oof_probs[valid_mask], sub_r


def train_and_evaluate(
    df: pd.DataFrame,
    model_type: str = "auto",
    train_ratio: float = 0.70,
    output_dir: Optional[Path] = None,
    seed: int = 42,
) -> Tuple[Any, Dict[str, Any]]:
    """Train LightGBM/XGBoost chronologically and validate statistical OOS edge vs random baseline."""
    if not (0.5 <= train_ratio < 0.95):
        raise ValueError("train_ratio must be within [0.5, 0.95).")

    # Filter to actionable trade setups while preserving chronological bar ordering
    work_df = df.copy()
    if "Epoch" in work_df.columns:
        work_df = work_df.sort_values("Epoch").reset_index(drop=True)

    setup_mask = work_df["Setup_Direction"].to_numpy(dtype=int) != 0
    setup_df = work_df.loc[setup_mask].reset_index(drop=True)
    if len(setup_df) < 100:
        raise ValueError(f"Need at least 100 candidate setups for ML training, got {len(setup_df)}.")

    x_all, y_all = preprocess_features(setup_df)
    if y_all is None:
        raise ValueError(f"Training requires target column '{TARGET_COLUMN}'.")

    split_idx = int(len(setup_df) * train_ratio)
    x_train, x_test = x_all.iloc[:split_idx], x_all.iloc[split_idx:]
    y_train, y_test = y_all.iloc[:split_idx], y_all.iloc[split_idx:]
    oos_df = setup_df.iloc[split_idx:].reset_index(drop=True)
    realized_r_train = (
        pd.to_numeric(setup_df["Realized_R"].iloc[:split_idx], errors="coerce").fillna(0.0).to_numpy(dtype=float)
        if "Realized_R" in setup_df.columns
        else None
    )

    candidate_types = ["lightgbm", "xgboost"] if model_type == "auto" else [model_type]
    results: Dict[str, Dict[str, Any]] = {}
    trained_models: Dict[str, Any] = {}

    for mtype in candidate_types:
        y_oof, oof_probs, oof_r = _compute_oof_probabilities(
            mtype, x_train, y_train, seed=seed, realized_r_train=realized_r_train
        )
        threshold = _select_best_threshold(y_oof, oof_probs, realized_r=oof_r)

        clf = _build_classifier(mtype, random_state=seed)
        clf.fit(x_train, y_train)
        oos_probs = clf.predict_proba(x_test)[:, 1]

        oos_auc = float(roc_auc_score(y_test, oos_probs))
        oos_brier = float(brier_score_loss(y_test, oos_probs))
        filtered_preds = (oos_probs >= threshold).astype(int)
        filtered_count = int(np.sum(filtered_preds))
        filtered_wins = int(np.sum(y_test.to_numpy(dtype=int)[filtered_preds == 1]))
        base_rate = float(np.mean(y_test))

        # Exact one-sided binomial test against the OOS unfiltered/random baseline win rate
        p_val = (
            float(binomtest(filtered_wins, n=filtered_count, p=base_rate, alternative="greater").pvalue)
            if filtered_count > 0 and 0.0 < base_rate < 1.0
            else 1.0
        )

        bt_cfg = BacktestConfig(prob_threshold=threshold)
        bt_comparison = compare_baseline_vs_ml(oos_df, oos_probs, config=bt_cfg)

        results[mtype] = {
            "model_type": mtype,
            "threshold": threshold,
            "oos_samples": int(len(y_test)),
            "oos_base_win_rate": round(base_rate, 4),
            "oos_roc_auc": round(oos_auc, 4),
            "oos_brier_score": round(oos_brier, 4),
            "oos_filtered_precision": round(
                float(precision_score(y_test, filtered_preds, zero_division=0)), 4
            ),
            "oos_filtered_trades": filtered_count,
            "oos_binomial_p_value": round(p_val, 6),
            "statistically_significant_edge": bool(oos_auc > 0.55 and p_val < 0.05),
            "backtest_comparison": bt_comparison,
        }
        trained_models[mtype] = (clf, oos_probs, threshold)

    best_name = max(results.keys(), key=lambda k: results[k]["oos_roc_auc"])
    best_model, _, best_thresh = trained_models[best_name]

    report: Dict[str, Any] = {
        "best_model": best_name,
        "features": NUMERIC_MODEL_FEATURES,
        "train_samples": int(len(x_train)),
        "oos_samples": int(len(x_test)),
        "models": results,
        "best_summary": results[best_name],
    }

    if output_dir is not None:
        output_dir.mkdir(parents=True, exist_ok=True)
        artifact = {
            "model": best_model,
            "model_type": best_name,
            "features": NUMERIC_MODEL_FEATURES,
            "threshold": best_thresh,
        }
        joblib.dump(artifact, output_dir / "smc_trade_filter.joblib")
        (output_dir / "evaluation_report.json").write_text(
            json.dumps(report, indent=2), encoding="utf-8"
        )

    return best_model, report


def main() -> None:
    parser = argparse.ArgumentParser(description="Train IMSF LightGBM/XGBoost trade filter.")
    parser.add_argument("--csv", type=Path, default=None, help="Path to ExportSMCFeatures CSV.")
    parser.add_argument(
        "--model-type",
        choices=["auto", "lightgbm", "xgboost"],
        default="auto",
        help="Model architecture to train.",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path(__file__).resolve().parent,
        help="Directory for saved model and evaluation report.",
    )
    parser.add_argument(
        "--demo",
        action="store_true",
        help="Generate synthetic institutional dataset if no CSV is provided.",
    )
    args = parser.parse_args()

    if args.csv is not None:
        df = pd.read_csv(args.csv)
    elif args.demo:
        df = generate_synthetic_smc_dataset(n_bars=3000, seed=42)
    else:
        raise SystemExit("Provide --csv <path> or --demo to run training.")

    _, report = train_and_evaluate(
        df=df,
        model_type=args.model_type,
        output_dir=args.output_dir,
    )
    print(json.dumps(report["best_summary"], indent=2))


if __name__ == "__main__":
    main()
