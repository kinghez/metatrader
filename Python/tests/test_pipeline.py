"""Automated verification suite for IMSF Phase 13 Python schema, backtester, and ML pipeline."""

from __future__ import annotations

from pathlib import Path
import numpy as np
import pandas as pd
import pytest

from Python.backtest.vector_backtester import (
    BacktestConfig,
    compare_baseline_vs_ml,
    compute_forward_outcomes,
    run_vector_backtest,
)
from Python.models.train_model import train_and_evaluate
from Python.smc_schema import (
    PHASE13_SPEC_COLUMNS,
    REQUIRED_EXPORT_COLUMNS,
    generate_synthetic_smc_dataset,
    preprocess_features,
    validate_feature_dataframe,
)


def test_schema_matches_mql5_export_columns() -> None:
    df = generate_synthetic_smc_dataset(n_bars=300, seed=7)
    validate_feature_dataframe(df, require_full_export=True)
    for col in PHASE13_SPEC_COLUMNS:
        assert col in df.columns
    assert list(df.columns) == REQUIRED_EXPORT_COLUMNS

    x, y = preprocess_features(df)
    assert len(x) == 300
    assert y is not None and len(y) == 300
    assert not x.isna().any().any()


def test_minimal_schema_validation_rejects_missing_columns() -> None:
    bad_df = pd.DataFrame({"HTF_Bias": [1, -1]})
    with pytest.raises(ValueError, match="Missing required SMC feature columns"):
        validate_feature_dataframe(bad_df)


def test_vector_backtester_and_forward_labeling() -> None:
    df = pd.DataFrame(
        {
            "Open": [1.1000, 1.1005, 1.1010, 1.1045, 1.1010, 1.1005, 1.0980],
            "High": [1.1008, 1.1012, 1.1050, 1.1055, 1.1015, 1.1008, 1.0985],
            "Low": [1.0995, 1.1000, 1.1008, 1.1040, 1.0985, 1.0980, 1.0975],
            "Close": [1.1005, 1.1010, 1.1045, 1.1050, 1.0990, 1.0982, 1.0978],
            "ATR": [0.0010] * 7,
            "Setup_Direction": [1, 0, 0, -1, 0, 0, 0],
            "Session_Phase": ["London"] * 7,
        }
    )
    outcomes = compute_forward_outcomes(df, lookahead_bars=3, reward_ratio=2.0)
    # Bar 0 buys at bar 1 open (1.1005), SL=1.09925, TP=1.1030 -> hits TP at bar 2 (high 1.1050)
    # Bar 3 sells at bar 4 open (1.1010), SL=1.10225, TP=1.0985 -> hits TP at bar 4 (low 1.0985)
    assert outcomes.iloc[0] == 1
    assert outcomes.iloc[3] == 1

    res = run_vector_backtest(df, config=BacktestConfig(cost_r=0.05))
    assert res.total_trades == 2
    assert res.wins == 2
    assert res.win_rate == 1.0
    assert res.final_equity > 10_000.0


def test_lightgbm_and_xgboost_achieve_significant_oos_edge(tmp_path: Path) -> None:
    df = generate_synthetic_smc_dataset(n_bars=3200, seed=42)
    model, report = train_and_evaluate(
        df=df,
        model_type="auto",
        train_ratio=0.70,
        output_dir=tmp_path,
        seed=42,
    )

    assert model is not None
    assert (tmp_path / "smc_trade_filter.joblib").exists()
    assert (tmp_path / "evaluation_report.json").exists()

    for mtype in ("lightgbm", "xgboost"):
        m = report["models"][mtype]
        assert m["oos_roc_auc"] > 0.60
        assert m["oos_binomial_p_value"] < 0.05
        assert m["statistically_significant_edge"] is True
        bt = m["backtest_comparison"]
        assert bt["ml_filtered"]["profit_factor"] > bt["baseline"]["profit_factor"]
        assert bt["ml_filtered"]["win_rate"] > bt["baseline"]["win_rate"]


def test_compare_baseline_vs_ml_rejects_mismatched_prob_length() -> None:
    df = generate_synthetic_smc_dataset(n_bars=50, seed=1)
    with pytest.raises(ValueError, match="win_probs length"):
        compare_baseline_vs_ml(df, np.array([0.5, 0.6]))


def test_extended_v2_export_columns_supported_in_preprocess() -> None:
    df = generate_synthetic_smc_dataset(n_bars=40, seed=9)
    df["Setup_Score"] = 85
    df["Risk_Reward"] = 2.65
    df["SL_ATR_Dist"] = 1.85
    df["Has_HTF_POI"] = 1
    df["Has_CHoCH"] = 1

    validate_feature_dataframe(df, require_full_export=True)
    x, y = preprocess_features(df)
    assert float(x["Setup_Score"].iloc[0]) == pytest.approx(85.0)
    assert float(x["Risk_Reward"].iloc[0]) == pytest.approx(2.65)
    assert float(x["SL_ATR_Dist"].iloc[0]) == pytest.approx(1.85)
    assert float(x["Has_HTF_POI"].iloc[0]) == 1.0
    assert float(x["Has_CHoCH"].iloc[0]) == 1.0
    assert y is not None and len(y) == 40


def test_export_mql5_parity_and_header_generation(tmp_path) -> None:
    from Python.models.export_mql5 import generate_ml_filter_mqh, verify_model_parity
    from Python.models.train_model import train_and_evaluate

    df = generate_synthetic_smc_dataset(n_bars=240, seed=17)
    setups = df[df["Setup_Direction"] != 0].reset_index(drop=True)
    x_setups, _ = preprocess_features(setups)

    bundles = []
    for sym, mtype in [("EURUSD", "lightgbm"), ("DEFAULT", "xgboost")]:
        clf, report = train_and_evaluate(df, model_type=mtype, train_ratio=0.70)
        max_diff = verify_model_parity(clf, mtype, x_setups, tol=1e-4)
        assert max_diff < 1e-4
        bundles.append(
            (
                sym,
                sym,
                {
                    "model": clf,
                    "model_type": mtype,
                    "features": report["features"],
                    "threshold": report["best_summary"]["threshold"],
                },
            )
        )

    out_mqh = tmp_path / "MLFilter.mqh"
    generate_ml_filter_mqh(bundles, out_mqh)
    text = out_mqh.read_text(encoding="utf-8")
    assert "#define IMSF_ML_FEATURE_COUNT 21" in text
    assert "class CMLFilter" in text
    assert "EvalMLModel_EURUSD" in text
    assert "EvalMLModel_DEFAULT" in text


def test_presets_match_ea_inputs() -> None:
    import re

    root = Path(__file__).resolve().parents[2]
    ea_src = (root / "MQL5" / "Experts" / "InstitutionalSMC_EA.mq5").read_text(encoding="utf-8")
    settings_src = (root / "MQL5" / "Include" / "SMC" / "Settings.mqh").read_text(encoding="utf-8")
    declared = set(
        re.findall(r"\binput\s+(?:[A-Za-z0-9_]+\s+)+([A-Za-z0-9_]+)\s*=", ea_src + "\n" + settings_src)
    )
    assert "InpUseMLFilter" in declared
    assert "InpRequireHTFPOI" in declared

    preset_files = sorted((root / "Presets").glob("*.set"))
    assert len(preset_files) >= 4
    for pfile in preset_files:
        for raw_line in pfile.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith(";"):
                continue
            assert "=" in line, f"Malformed preset line in {pfile.name}: {line}"
            key, val = line.split("=", 1)
            assert key.strip() in declared, f"Unknown EA input '{key}' in {pfile.name}"
            assert val.strip() != "", f"Empty value for '{key}' in {pfile.name}"


def test_realized_r_backtest_and_parity_cohort_priority(tmp_path):
    """Verify Realized_R accounting and parity cohort precedence in MQL5 exporter."""
    import numpy as np

    from Python.backtest.vector_backtester import BacktestConfig, run_vector_backtest
    from Python.models.export_mql5 import build_and_export_from_data
    from Python.smc_schema import generate_synthetic_smc_dataset

    df = generate_synthetic_smc_dataset(n_bars=3000, seed=11)
    rr_map = {1: 1.55, 0: -1.0}
    df["Realized_R"] = df["Target_Win_2R"].map(rr_map).astype(float)
    df.loc[df.index[:5], "Realized_R"] = 0.55

    cfg = BacktestConfig()
    valid = df[df["Setup_Direction"] != 0].reset_index(drop=True)
    res = run_vector_backtest(valid, np.ones(len(valid), dtype=bool), cfg)
    expected_exp = float((valid["Realized_R"] - cfg.cost_r).mean())
    assert res.expectancy_r == round(expected_exp, 4)
    assert res.wins == int((valid["Realized_R"] - cfg.cost_r > 0.0).sum())

    data_dir = tmp_path / "data"
    data_dir.mkdir()
    xau_v2 = generate_synthetic_smc_dataset(n_bars=2500, seed=1)
    xau_xaulim = generate_synthetic_smc_dataset(n_bars=3500, seed=2)
    xau_xaulim["Realized_R"] = np.where(xau_xaulim["Target_Win_2R"] == 1, 2.0, -1.0)
    xau_v2.to_csv(data_dir / "smc_v2_XAUUSD_M15.csv", index=False)
    xau_xaulim.to_csv(data_dir / "smc_v3_xaulim_XAUUSD_M15.csv", index=False)

    out_mqh = tmp_path / "MLFilter.mqh"
    rep = build_and_export_from_data(data_dir, out_mqh, train_ratio=0.70, file_prefix="auto")
    assert "XAUUSD" in rep
    assert rep["XAUUSD"]["max_tree_parity_diff"] < 1e-4
    assert out_mqh.exists()
