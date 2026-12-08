"""Canonical feature schema, preprocessing, and dataset utilities for IMSF."""

from __future__ import annotations

from typing import Tuple
import numpy as np
import pandas as pd

PHASE13_SPEC_COLUMNS = [
    "Distance_To_Nearest_OB_ATR",
    "HTF_Bias",
    "Active_Zone_Strength_Score",
    "Is_Sweep_Forming",
    "Session_Phase",
]

SESSION_MAPPING = {
    "Asian": 0,
    "London": 1,
    "NY": 2,
}

NUMERIC_MODEL_FEATURES = [
    "Distance_To_Nearest_OB_ATR",
    "HTF_Bias",
    "Trigger_Bias",
    "Active_Zone_Strength_Score",
    "Is_Sweep_Forming",
    "In_FVG",
    "Distance_To_Nearest_FVG_ATR",
    "Body_ATR_Ratio",
    "Upper_Wick_Ratio",
    "Lower_Wick_Ratio",
    "Session_Code",
    "Setup_Direction",
    "HTF_Setup_Aligned",
    "Setup_Score",
    "Risk_Reward",
    "SL_ATR_Dist",
    "Has_HTF_POI",
    "Has_CHoCH",
    "Hour_UTC",
    "Range_ATR",
    "Close_Pos",
]

REQUIRED_EXPORT_COLUMNS = [
    "Timestamp",
    "Epoch",
    "Open",
    "High",
    "Low",
    "Close",
    "Tick_Volume",
    "ATR",
    "Distance_To_Nearest_OB_ATR",
    "HTF_Bias",
    "Trigger_Bias",
    "Active_Zone_Strength_Score",
    "Is_Sweep_Forming",
    "In_FVG",
    "Distance_To_Nearest_FVG_ATR",
    "Body_ATR_Ratio",
    "Upper_Wick_Ratio",
    "Lower_Wick_Ratio",
    "Session_Phase",
    "Setup_Direction",
    "Target_Win_2R",
]

TARGET_COLUMN = "Target_Win_2R"


def validate_feature_dataframe(df: pd.DataFrame, require_full_export: bool = False) -> None:
    """Validate that a DataFrame satisfies the Phase 13 SMC CSV schema."""
    required = REQUIRED_EXPORT_COLUMNS if require_full_export else PHASE13_SPEC_COLUMNS
    missing = [col for col in required if col not in df.columns]
    if missing:
        raise ValueError(f"Missing required SMC feature columns: {missing}")
    if len(df) == 0:
        raise ValueError("Feature DataFrame is empty.")


def preprocess_features(df: pd.DataFrame) -> Tuple[pd.DataFrame, pd.Series | None]:
    """Clean, encode, and derive model feature matrix X and optional target y."""
    validate_feature_dataframe(df, require_full_export=False)
    work = df.copy()

    if "Epoch" in work.columns:
        work = work.sort_values("Epoch").reset_index(drop=True)

    # Ensure extended columns exist gracefully when validating minimal or legacy CSVs
    defaults = {
        "Trigger_Bias": 0,
        "In_FVG": 0,
        "Distance_To_Nearest_FVG_ATR": 5.0,
        "Body_ATR_Ratio": 0.5,
        "Upper_Wick_Ratio": 0.2,
        "Lower_Wick_Ratio": 0.2,
        "Setup_Direction": 1,
        "Setup_Score": 70,
        "Risk_Reward": 2.0,
        "SL_ATR_Dist": 1.5,
        "Has_HTF_POI": 0,
        "Has_CHoCH": 0,
    }
    for col, val in defaults.items():
        if col not in work.columns:
            work[col] = val

    work["Session_Code"] = work["Session_Phase"].map(SESSION_MAPPING).fillna(0).astype(int)
    work["Distance_To_Nearest_OB_ATR"] = work["Distance_To_Nearest_OB_ATR"].clip(0.0, 20.0)
    work["Distance_To_Nearest_FVG_ATR"] = work["Distance_To_Nearest_FVG_ATR"].clip(0.0, 20.0)
    work["HTF_Setup_Aligned"] = (
        (work["HTF_Bias"] != 0) & (work["HTF_Bias"] == work["Setup_Direction"])
    ).astype(int)

    if "Epoch" in work.columns:
        work["Hour_UTC"] = pd.to_datetime(work["Epoch"], unit="s", utc=True).dt.hour.astype(float)
    else:
        work["Hour_UTC"] = 12.0

    if {"High", "Low", "Close", "ATR"}.issubset(work.columns):
        bar_range = (work["High"] - work["Low"]).astype(float)
        atr_safe = work["ATR"].replace(0.0, np.nan).astype(float)
        work["Range_ATR"] = (bar_range / atr_safe).fillna(1.0).clip(0.0, 10.0)
        work["Close_Pos"] = (
            ((work["Close"] - work["Low"]) / bar_range.replace(0.0, np.nan))
            .fillna(0.5)
            .clip(0.0, 1.0)
        )
    else:
        work["Range_ATR"] = 1.0
        work["Close_Pos"] = 0.5

    x = work[NUMERIC_MODEL_FEATURES].astype(float)
    y = work[TARGET_COLUMN].astype(int) if TARGET_COLUMN in work.columns else None
    return x, y


def generate_synthetic_smc_dataset(n_bars: int = 3000, seed: int = 42) -> pd.DataFrame:
    """Generate a realistic causal SMC feature dataset matching ExportSMCFeatures.mq5 schema.

    Encodes realistic institutional regime dynamics: setups aligned with HTF bias near an
    active high-strength zone/OB with a liquidity sweep during London/NY sessions exhibit
    higher 2R continuation probabilities, while counter-trend or low-quality off-session
    setups suffer elevated stop-outs.
    """
    rng = np.random.default_rng(seed)
    start_epoch = 1704067200  # 2024-01-01 00:00 UTC
    epochs = start_epoch + np.arange(n_bars) * 900  # M15 bars
    timestamps = pd.to_datetime(epochs, unit="s", utc=True).strftime("%Y.%m.%d %H:%M")
    hours = pd.to_datetime(epochs, unit="s", utc=True).hour.to_numpy()

    session_phase = np.where(
        (hours >= 8) & (hours < 13),
        "London",
        np.where((hours >= 13) & (hours <= 21), "NY", "Asian"),
    )

    htf_bias = np.zeros(n_bars, dtype=int)
    regime = 1
    for i in range(n_bars):
        if i % 180 == 0:
            regime = int(rng.choice([-1, 0, 1], p=[0.4, 0.2, 0.4]))
        htf_bias[i] = regime

    trig_bias = np.where(
        rng.random(n_bars) < 0.72,
        htf_bias,
        rng.choice([-1, 0, 1], size=n_bars),
    )

    dist_ob_atr = np.round(np.clip(rng.exponential(scale=1.6, size=n_bars), 0.02, 12.0), 4)
    dist_fvg_atr = np.round(np.clip(rng.exponential(scale=1.4, size=n_bars), 0.02, 12.0), 4)
    in_fvg = (dist_fvg_atr <= 0.45).astype(int)

    zone_score = np.where(
        rng.random(n_bars) < 0.55,
        rng.integers(55, 96, size=n_bars),
        rng.integers(0, 45, size=n_bars),
    )
    is_sweep = (rng.random(n_bars) < 0.28).astype(int)
    body_ratio = np.round(np.clip(rng.gamma(2.0, 0.45, size=n_bars), 0.05, 3.0), 4)
    upper_wick = np.round(rng.uniform(0.02, 0.55, size=n_bars), 4)
    lower_wick = np.round(rng.uniform(0.02, 0.55, size=n_bars), 4)

    # Candidate trade setups (both strong and noisy setups so ML filter has real work to do)
    setup_dir = np.where(
        htf_bias != 0,
        np.where(rng.random(n_bars) < 0.85, htf_bias, -htf_bias),
        np.where(trig_bias != 0, trig_bias, 0),
    )

    # Underlying institutional win probability (2R target => ~33.3% random breakeven)
    logit = (
        -1.35
        + 0.95 * ((htf_bias != 0) & (htf_bias == setup_dir)).astype(float)
        + 0.80 * (dist_ob_atr < 0.85).astype(float)
        + 0.70 * (zone_score >= 65).astype(float)
        + 0.75 * is_sweep.astype(float)
        + 0.50 * in_fvg.astype(float)
        + 0.35 * np.isin(session_phase, ["London", "NY"]).astype(float)
        - 0.45 * (dist_ob_atr > 3.5).astype(float)
    )
    win_prob = 1.0 / (1.0 + np.exp(-logit))
    target_win = np.where(
        setup_dir != 0,
        (rng.random(n_bars) < win_prob).astype(int),
        0,
    )

    # Coherent OHLCV series
    atr = np.full(n_bars, 0.0012)
    closes = 1.0850 + np.cumsum(rng.normal(0.0, 0.0007, size=n_bars))
    opens = np.roll(closes, 1)
    opens[0] = closes[0]
    highs = np.maximum(opens, closes) + rng.uniform(0.0002, 0.0010, size=n_bars)
    lows = np.minimum(opens, closes) - rng.uniform(0.0002, 0.0010, size=n_bars)
    volumes = rng.integers(150, 2200, size=n_bars)

    return pd.DataFrame(
        {
            "Timestamp": timestamps,
            "Epoch": epochs,
            "Open": np.round(opens, 5),
            "High": np.round(highs, 5),
            "Low": np.round(lows, 5),
            "Close": np.round(closes, 5),
            "Tick_Volume": volumes,
            "ATR": atr,
            "Distance_To_Nearest_OB_ATR": dist_ob_atr,
            "HTF_Bias": htf_bias,
            "Trigger_Bias": trig_bias,
            "Active_Zone_Strength_Score": zone_score,
            "Is_Sweep_Forming": is_sweep,
            "In_FVG": in_fvg,
            "Distance_To_Nearest_FVG_ATR": dist_fvg_atr,
            "Body_ATR_Ratio": body_ratio,
            "Upper_Wick_Ratio": upper_wick,
            "Lower_Wick_Ratio": lower_wick,
            "Session_Phase": session_phase,
            "Setup_Direction": setup_dir,
            "Target_Win_2R": target_win,
        }
    )
