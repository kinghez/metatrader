"""Vectorized & event-accurate backtesting engine for IMSF SMC setups."""

from __future__ import annotations

from dataclasses import dataclass, asdict
from typing import Any, Dict, Optional
import numpy as np
import pandas as pd


@dataclass(frozen=True)
class BacktestConfig:
    """Configuration for Python trade-filtering backtests."""

    initial_balance: float = 10_000.0
    risk_pct: float = 1.0
    reward_ratio: float = 2.0
    cost_r: float = 0.06  # Spread + slippage cost expressed in R-multiples
    prob_threshold: float = 0.50
    lookahead_bars: int = 24


@dataclass
class BacktestResult:
    """Performance summary produced by run_vector_backtest."""

    total_trades: int
    wins: int
    losses: int
    win_rate: float
    profit_factor: float
    expectancy_r: float
    net_return_pct: float
    final_equity: float
    max_drawdown_pct: float
    sharpe_ratio: float
    session_breakdown: Dict[str, Dict[str, float]]

    def to_dict(self) -> Dict[str, Any]:
        return asdict(self)


def compute_forward_outcomes(
    df: pd.DataFrame,
    lookahead_bars: int = 24,
    reward_ratio: float = 2.0,
) -> pd.Series:
    """Compute conservative 2R trade outcomes directly from OHLC + ATR columns."""
    required = {"Open", "High", "Low", "ATR", "Setup_Direction"}
    missing = required - set(df.columns)
    if missing:
        raise ValueError(f"Missing columns for outcome labeling: {sorted(missing)}")

    n = len(df)
    opens = df["Open"].to_numpy(dtype=float)
    highs = df["High"].to_numpy(dtype=float)
    lows = df["Low"].to_numpy(dtype=float)
    atrs = df["ATR"].to_numpy(dtype=float)
    dirs = df["Setup_Direction"].to_numpy(dtype=int)

    outcomes = np.zeros(n, dtype=int)
    for i in range(n - 1):
        d = dirs[i]
        if d == 0:
            continue
        entry = opens[i + 1]
        sl_dist = max(atrs[i] * 1.25, 1e-5)
        sl = entry - sl_dist if d == 1 else entry + sl_dist
        tp = entry + sl_dist * reward_ratio if d == 1 else entry - sl_dist * reward_ratio

        end_idx = min(n, i + 1 + lookahead_bars)
        for fwd in range(i + 1, end_idx):
            hit_sl = lows[fwd] <= sl if d == 1 else highs[fwd] >= sl
            hit_tp = highs[fwd] >= tp if d == 1 else lows[fwd] <= tp
            if hit_sl:
                outcomes[i] = 0
                break
            if hit_tp:
                outcomes[i] = 1
                break

    return pd.Series(outcomes, index=df.index, name="Target_Win_2R")


def run_vector_backtest(
    df: pd.DataFrame,
    win_probs: Optional[np.ndarray] = None,
    config: Optional[BacktestConfig] = None,
) -> BacktestResult:
    """Simulate compounding fixed-fractional trades over setup rows with optional ML filter."""
    cfg = config or BacktestConfig()

    if "Setup_Direction" not in df.columns:
        raise ValueError("DataFrame must contain 'Setup_Direction'.")

    outcomes = (
        df["Target_Win_2R"].astype(int)
        if "Target_Win_2R" in df.columns
        else compute_forward_outcomes(df, cfg.lookahead_bars, cfg.reward_ratio)
    )

    mask = df["Setup_Direction"].to_numpy(dtype=int) != 0
    if win_probs is not None:
        probs = np.asarray(win_probs, dtype=float)
        if len(probs) != len(df):
            raise ValueError("win_probs length must match DataFrame length.")
        mask = mask & (probs >= cfg.prob_threshold)

    selected_outcomes = outcomes.to_numpy(dtype=int)[mask]
    total_trades = int(len(selected_outcomes))

    if total_trades == 0:
        return BacktestResult(
            total_trades=0,
            wins=0,
            losses=0,
            win_rate=0.0,
            profit_factor=0.0,
            expectancy_r=0.0,
            net_return_pct=0.0,
            final_equity=cfg.initial_balance,
            max_drawdown_pct=0.0,
            sharpe_ratio=0.0,
            session_breakdown={},
        )

    if "Realized_R" in df.columns:
        r_raw = pd.to_numeric(df["Realized_R"], errors="coerce").fillna(0.0).to_numpy(dtype=float)[mask]
        r_returns = r_raw - cfg.cost_r
    else:
        if "Risk_Reward" in df.columns:
            rr_series = np.maximum(
                cfg.reward_ratio,
                pd.to_numeric(df["Risk_Reward"], errors="coerce").fillna(cfg.reward_ratio).to_numpy(dtype=float)[mask],
            )
        else:
            rr_series = np.full(total_trades, cfg.reward_ratio, dtype=float)

        r_returns = np.where(
            selected_outcomes == 1,
            rr_series - cfg.cost_r,
            -(1.0 + cfg.cost_r),
        )

    equity = cfg.initial_balance
    peak_equity = equity
    max_dd_pct = 0.0
    gross_profit = 0.0
    gross_loss = 0.0
    pct_returns = np.empty(total_trades, dtype=float)
    risk_frac = cfg.risk_pct / 100.0

    for idx, r_mult in enumerate(r_returns):
        pnl = equity * risk_frac * r_mult
        pct_returns[idx] = risk_frac * r_mult
        equity += pnl
        if pnl >= 0.0:
            gross_profit += pnl
        else:
            gross_loss += abs(pnl)

        if equity > peak_equity:
            peak_equity = equity
        dd_pct = ((peak_equity - equity) / peak_equity) * 100.0 if peak_equity > 0.0 else 0.0
        if dd_pct > max_dd_pct:
            max_dd_pct = dd_pct

    wins = int(np.sum(r_returns > 0.0)) if "Realized_R" in df.columns else int(np.sum(selected_outcomes == 1))
    losses = total_trades - wins
    win_rate = wins / total_trades
    profit_factor = (
        gross_profit / gross_loss if gross_loss > 0.0 else (99.99 if gross_profit > 0.0 else 0.0)
    )
    expectancy_r = float(np.mean(r_returns))
    net_return_pct = ((equity - cfg.initial_balance) / cfg.initial_balance) * 100.0

    std_ret = float(np.std(pct_returns, ddof=1)) if total_trades > 1 else 0.0
    sharpe = (float(np.mean(pct_returns)) / std_ret) * np.sqrt(252.0) if std_ret > 0.0 else 0.0

    session_breakdown: Dict[str, Dict[str, float]] = {}
    if "Session_Phase" in df.columns:
        selected_sessions = df.loc[mask, "Session_Phase"].to_numpy()
        for sess in pd.unique(selected_sessions):
            sess_mask = selected_sessions == sess
            sess_outcomes = selected_outcomes[sess_mask]
            session_breakdown[str(sess)] = {
                "trades": int(len(sess_outcomes)),
                "win_rate": round(float(np.mean(sess_outcomes)), 4),
            }

    return BacktestResult(
        total_trades=total_trades,
        wins=wins,
        losses=losses,
        win_rate=round(win_rate, 4),
        profit_factor=round(profit_factor, 4),
        expectancy_r=round(expectancy_r, 4),
        net_return_pct=round(net_return_pct, 2),
        final_equity=round(equity, 2),
        max_drawdown_pct=round(max_dd_pct, 2),
        sharpe_ratio=round(sharpe, 3),
        session_breakdown=session_breakdown,
    )


def compare_baseline_vs_ml(
    df: pd.DataFrame,
    win_probs: np.ndarray,
    config: Optional[BacktestConfig] = None,
) -> Dict[str, Any]:
    """Compare unfiltered SMC setups against ML probability-filtered execution."""
    cfg = config or BacktestConfig()
    baseline = run_vector_backtest(df, win_probs=None, config=cfg)
    ml_filtered = run_vector_backtest(df, win_probs=win_probs, config=cfg)
    return {
        "baseline": baseline.to_dict(),
        "ml_filtered": ml_filtered.to_dict(),
        "profit_factor_delta": round(ml_filtered.profit_factor - baseline.profit_factor, 4),
        "win_rate_delta": round(ml_filtered.win_rate - baseline.win_rate, 4),
        "drawdown_reduction_pct": round(baseline.max_drawdown_pct - ml_filtered.max_drawdown_pct, 2),
    }
