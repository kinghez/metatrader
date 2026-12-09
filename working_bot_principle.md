# Working Principle & Decision Architecture (`InstitutionalSMC_EA`)

This document explains how **InstitutionalSMC_EA** ([MQL5/Experts/InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5)) analyzes the market, filters risk, scores Smart Money Concepts (SMC) setups across three timeframes, optionally applies a native Machine Learning probability gate, and executes/manages orders inside MetaTrader 5.

---

## 1. High-Level Operating Loop (Tick Protection + Closed-Bar Entries)

The Expert Advisor strictly separates **continuous open-trade protection** (running on every price tick) from **new trade evaluation** (running strictly once per closed Trigger candle to eliminate intra-bar repainting and duplicate entries):

```mermaid
flowchart TD
    T["OnTick() Triggered"] --> CONN{"Connected or\nin Strategy Tester?"}
    CONN -->|No| WAIT["Return Safely"]
    CONN -->|Yes| POS{"Open Positions > 0\nand ATR > 0?"}
    POS -->|Yes| WKND{"Friday >= 20:45 UTC\nand Flatten Enabled?"}
    WKND -->|Yes| CLOSE["Close All Symbol Positions"]
    WKND -->|No| MNG["Manage Break-Even & Trailing Stop"]
    POS -->|No| BAR{"New Trigger Candle\nClosed & MTF Ready?"}
    MNG --> BAR
    BAR -->|No| SYNC["Skip / Async Sync Retry"]
    BAR -->|Yes| SAFE{"Safety Guards Pass?\n(DD, Spread, Rollover, News, Cap)"}
    SAFE -->|No| SKIP1["Abort New Entry"]
    SAFE -->|Yes| SMC["CSignalGenerator::EvaluateBestSetup()\n(6 Sequential MTF SMC Gates)"]
    SMC -->|No Setup| SKIP2["No Trade"]
    SMC -->|Setup Found| ML{"InpUseMLFilter\nEnabled?"}
    ML -->|No| SIZE["CRiskManager::CalculateLotSize()"]
    ML -->|Yes| SCORE{"CMLFilter::EvaluateSetup()\nprob >= threshold?"}
    SCORE -->|No| SKIP3["Reject Weak Setup"]
    SCORE -->|Yes| SIZE
    SIZE --> EXEC["ExecuteOrderWithRetry()\nPersist Signal & Bar State"]
```

### A. Continuous Tick-Level Trade Protection (`OnTick`)
Whenever at least one position for `_Symbol` matching `InpMagicNumber` is open:
1. **Weekend Gap Protection (`InpFlattenBeforeWeekend = true`):** If it is Friday at or after `20:45` (evaluated in UTC when `InpUseGmtRollover = true`), `CRiskManager::CloseAllPositions` liquidates open positions to avoid weekend gap risk.
2. **Dynamic R-Safe Break-Even (`InpEnableBreakEven`):**
   - Computes profit distance against initial stop distance (`initialRisk = |openPrice - initialSL|`) and ATR floor (`InpBreakEvenAtrMult * atr`, default `1.5 ATR`).
   - Once favorable movement reaches `max(breakEvenAtrMult * atr, initialRisk)`, Stop Loss moves to `openPrice +/- max(1.0 pip, 0.05 * atr)`.
   - *Asset Note:* Break-even is enabled for FX presets (`EURUSD`, `GBPUSD`, `USDJPY`) and disabled (`false`) in `Presets/XAUUSD_M15_ML_NoBE.set` because tight `1.0R` break-even stops prematurely shook out Gold runners targeting `2.0R+`.
3. **ATR Trailing Stop (`InpEnableTrailingStop = false` by default):**
   - Arms only after profit exceeds `max(1.5 * trailingMult * atr, 0.70 * tpDist)`, then trails price at `InpTrailingStopAtrMult * atr` while respecting broker `SYMBOL_TRADE_STOPS_LEVEL`.

### B. Pre-Trade Production Safeguards (Closed-Bar Gatekeepers)
Before evaluating any entry signal on a newly closed bar, all five safeguards must pass cleanly:

| Guard Module | Default Rule | Purpose & Persistence |
| :--- | :--- | :--- |
| **Daily Drawdown Breaker** (`CRiskManager`) | `InpMaxDailyDrawdownPct = 3.0%` | Compares live account equity against day-start balance (`IMSF_RM_*` MT5 `GlobalVariables`). Once breached, closes symbol trades and locks trading until next day (survives restarts). |
| **Spread & Volatility Cap** (`CSpreadFilter`) | `InpMaxSpreadPips = 3.0` or `spread <= 0.25 * ATR` | Permits entry if spread is within fixed pip limit **or** within `25%` of current Trigger ATR (`InpMaxSpreadAtrRatio`), allowing Gold (`XAUUSD`) to operate cleanly without tripping FX pip caps. |
| **Rollover & Weekend Cutoff** (`CSpreadFilter`) | `21:45–23:15 UTC` & Fri `>= 17:00 UTC` | Blocks entries during daily bank rollover illiquidity (`InpUseGmtRollover = true`), Sunday thin open (`< 23:00 UTC`), and late Friday afternoon (`InpFridayCloseHour = 17`). |
| **Economic Calendar News** (`CNewsFilter`) | `InpUseNewsFilter = true`, `±30 min` | Queries MT5 native `CalendarValueHistory` for `HIGH`-impact events affecting base/quote currencies (automatically mapping `XAU`/`XAG`/`US30`/`US500`/`NAS100`/`US Tech 100`/`Wall Street 30` -> `USD`, `Germany 40` -> `EUR`, `UK 100` -> `GBP`, `Japan 225` -> `JPY`). |
| **Session & Position Cap** | `InpMaxOpenPositions = 1` + optional `InpUseSessionFilter` | Caps concurrent symbol exposure and enforces duplicate-entry locks (`IMSF_LASTSIG_*` & `IMSF_LASTBAR_*` persisted across terminal restarts). Optionally restricts entries to `InpSessionStartHour`–`InpSessionEndHour` (e.g., `07:00–17:00` for `GBPUSD` swing). |

---

## 2. How Market Decisions Are Made (3-Tier SMC Engine)

On each closed candle, `CTimeframeManager` synchronizes up to `250` closed bars across three independent `CMarketData` pipelines (**Tier 1 Macro** -> **Tier 2 Setup** -> **Tier 3 Trigger**), running:
1. `CSwingDetector` (confirmed pivots + ATR noise filter — strictly non-repainting)
2. `CMarketStructure` (`HH`, `HL`, `LH`, `LL`, BOS, `CHoCH`, and directional bias)
3. `CZoneEngine` (clustered Supply/Demand zones with strength scoring)
4. `COrderBlockEngine` (institutional order blocks and closed-bar mitigation state)
5. `CFVGEngine` (Fair Value Gaps and fill/mitigation tracking)
6. `CLiquidityEngine` (unswept Equal Highs/Lows `EQH`/`EQL` and recent liquidity sweeps)

Then `CSignalGenerator::EvaluateSetupFromData` enforces **6 sequential entry gates** for Buy (`ask`) and Sell (`bid`) candidates:

1. **Gate 1 — Macro & Setup Trend Alignment:**
   - `Tier 1 (Macro)` structural bias must match the trade direction (`BIAS_BULLISH` for Buy, `BIAS_BEARISH` for Sell).
   - With `InpRequireSetupHarmony = true` (default), `Tier 2 (Setup)` bias must also strictly match `Macro`.
2. **Gate 2 — Higher-Timeframe Point of Interest (`InpRequireHTFPOI = true` default):**
   - Current price must be inside or reacting near an unmitigated aligned Supply/Demand Zone or Order Block on `Macro` (`<= 1.5 * triggerATR`) or `Setup` (`<= 1.0 * triggerATR`).
3. **Gate 3 — Lower-Timeframe Trigger Event:**
   - Requires a confirmed latest trigger swing and at least one lower-timeframe catalyst:
     - **Liquidity Sweep** aligned with direction (`1–4` bars prior), **or**
     - **Structural `CHoCH`** in target direction, **or**
     - **Aligned Pullback Structure** (`STRUCTURE_HL` in bullish trigger trend, `STRUCTURE_LH` in bearish trigger trend — explicitly blocking chasing breakout `HH`/`LL` extremes).
   - *(Setting `InpRequireSweepOrCHoCH = true` disables plain pullbacks and allows only sweeps or `CHoCH`.)*
4. **Gate 4 — FVG / Order Block Mitigation & Candle Momentum:**
   - Price must be inside or within `InpFvgProximityAtr * triggerATR` (`0.5 ATR` default) of an active unmitigated aligned FVG or Order Block (`InpRequireFVGMitigation = true`).
   - Additionally, `EvaluateBestSetup` enforces `InpRequireCandleConfirm = true`: the just-closed Trigger bar must close bullish (`close > open`) for Buy setups or bearish (`close < open`) for Sell setups.
5. **Gate 5 — Composite Confluence Score (`InpMinConfluenceScore = 70`):**
   - `CTimeframeManager` builds a base score (`40` + up to `50` for 3-tier trend harmony, or `-25` on Macro/Setup conflict + `10` for active sweep + `10` for Macro Zone/OB tap, clamped `[0, 100]`).
   - `CSignalGenerator` adds setup-specific confirmation points (`+10` HTF POI, `+10` FVG/OB mitigation, `+5` Trigger sweep/CHoCH, capped `[0, 100]`). Setups scoring `< 70` are discarded.
6. **Gate 6 — Structural Stop Loss, Liquidity Take Profit & Position Sizing:**
   - **Stop Loss (`SL`):** Anchored beyond the latest Trigger swing low (Buy) or swing high (Sell)—extended to `triggerSweep.extremeWickPrice` if a sweep occurred—plus `InpSlAtrBuffer * triggerATR` (`0.5 ATR`). Must sit between `1.2 ATR` (`InpMinStopAtrMult`), `5.0 ATR`, and broker `SYMBOL_TRADE_STOPS_LEVEL`.
   - **Take Profit (`TP`):** Searches unswept opposing Liquidity Pools (`EQH` for Buy, `EQL` for Sell) on Trigger or Macro tiers within `[minTP, minTP + 1.5R]`. If found, TP targets that institutional liquidity pool; otherwise falls back to `InpMinRiskRewardRatio` (`2.0R`). Normalized `RR` must be `>= minRR - 0.05`.
   - **Dynamic Lot Sizing (`CRiskManager::CalculateLotSize`):** Computes `riskAmount = AccountBalance * (InpRiskPercent / 100)` and `lots = riskAmount / ((|entry - sl| / tickSize) * tickValue)`, floored to `SYMBOL_VOLUME_STEP` and automatically scaled down if margin required exceeds `85%` of free margin.

---

## 3. How the ML Trade Filter Works (`MLFilter.mqh`)

The ML filter acts as a **probabilistic quality gate** trained offline on historical SMC setups and embedded natively inside MetaTrader 5—requiring **zero external Python processes, ONNX runtimes, or DLLs** during live execution.

### A. Training & Direct MQL5 Compilation (`Python/`)
1. **Causal Feature Export (`MQL5/Scripts/ExportSMCFeatures.mq5`):**
   - Scans up to `200,020` historical `M15` bars per symbol (`2018–2026`; `172,321–172,323` on `USDJPY`) using strictly causal bar-close HTF sync and exact `CSignalGenerator::EvaluateSetupFromData` + `CRiskManager` exit-parity rules (Limit Retest, Partial TP, Delayed Break-Even).
   - Each candidate trade setup (`Setup_Direction != 0`) records continuous `Realized_R` outcomes over up to `96` forward bars alongside binary `Target_Win_2R`.
2. **Chronological Walk-Forward Training (`Python/models/train_model.py`):**
   - Setups are sorted chronologically (`Epoch`), keeping **zero future leakage**: the model trains on the **first 70%** of setups (`split_idx`), leaving the final **30%** completely unseen out-of-sample (OOS).
   - Trains regularized depth-3 **LightGBM** (`num_leaves=7, min_child_samples=25, lr=0.03, reg_alpha=1.0, reg_lambda=2.0`) and **XGBoost** (`max_depth=3, min_child_weight=10, lr=0.03`) models on exit-parity cohorts (`smc_v3_xaulim` for `XAUUSD`, `smc_v3_fxptp` for FX pairs).
   - Calibrates probability thresholds using internal `TimeSeriesSplit` out-of-fold (OOF) predictions on the training split only, maximizing `mean(Realized_R - cost) * sqrt(count)`.
   - Selects whichever architecture achieves higher OOS ROC-AUC per symbol.
3. **Zero-Dependency Tree Export (`Python/models/export_mql5.py`):**
   - Extracts LightGBM trees via `booster_.dump_model()` (evaluating `double <= thresh`) and XGBoost trees via `save_raw(raw_format="json")` (converting bracketed `base_score` to log-odds `base_margin` and evaluating `float32 < float32` identically to XGBoost internals).
   - Emits static const node arrays into [MQL5/Include/SMC/MLFilter.mqh](MQL5/Include/SMC/MLFilter.mqh), verified in `Tests/Test_MLFilter.mq5` to match Python `predict_proba()` within `< 1e-5` (max tree parity diff `<= 2.3e-7` across all exported models: `EURUSD` LightGBM and `GBPUSD` XGBoost).

#### Embedded Symbol Routing & Thresholds (`MLFilter.mqh`)
| Symbol Match | Exported Model | Calibrated Threshold | Training Cutoff (OOS Starts After) |
| :--- | :--- | :--- | :--- |
| `EURUSD` | `LightGBM` (120 trees, 1116 nodes) | `0.3500` | `2024-08-21` |
| `GBPUSD` | `XGBoost` (120 trees, 754 nodes) | `0.3300` | `2024-06-24` |
| `USDJPY` | `XGBoost` (120 trees, 408 nodes) | `0.3000` | `2024-11-22` |
| `XAUUSD` | `XGBoost` (120 trees, 968 nodes) | `0.4200` | `2024-05-21` |
| Fallback (`DEFAULT`) | `XGBoost` (Combined 4 pairs, 1402 nodes) | `0.3700` | `2024-07-26` |

### B. The 21 Features Extracted Live (`BuildFeatureVector` & `smc_schema.py`)
Whenever `InpUseMLFilter = true` and `CSignalGenerator` approves a setup, `CMLFilter::BuildFeatureVector` computes 21 numerical features from the closed Trigger bar (`bar 1`) and active MTF snapshots:

| Group | Index & Feature Name | Meaning |
| :--- | :--- | :--- |
| **Zones & Structure** | `0: Distance_To_Nearest_OB_ATR` | Distance from close to nearest unmitigated Trigger OB midpoint (`[0, 20]` ATR) |
| | `1: HTF_Bias` | Tier 1 Macro trend bias (`-1`, `0`, `1`) |
| | `2: Trigger_Bias` | Tier 3 Trigger trend bias (`-1`, `0`, `1`) |
| | `3: Active_Zone_Strength_Score` | Highest strength score among unmitigated Trigger zones within `+/- 1.0 ATR` |
| | `16: Has_HTF_POI` | `1` if price is near a Macro/Setup zone or OB, else `0` |
| **Liquidity & FVG** | `4: Is_Sweep_Forming` | `1` if an active Trigger liquidity sweep formed on closed bar `1` |
| | `5: In_FVG` | `1` if close lies inside an unmitigated Trigger Fair Value Gap |
| | `6: Distance_To_Nearest_FVG_ATR` | Distance to nearest unmitigated Trigger FVG midpoint (`[0, 20]` ATR) |
| | `17: Has_CHoCH` | `1` if Trigger `CMarketStructure` currently has a confirmed `CHoCH` |
| **Candle Geometry** | `7: Body_ATR_Ratio` | `|close - open| / atr` |
| | `8: Upper_Wick_Ratio` | `(high - max(open, close)) / range` |
| | `9: Lower_Wick_Ratio` | `(min(open, close) - low) / range` |
| | `19: Range_ATR` | `(high - low) / atr`, clipped `[0, 10]` |
| | `20: Close_Pos` | Candle close position `(close - low) / range` in `[0, 1]` |
| **Setup Geometry** | `11: Setup_Direction` | `+1` (Buy) or `-1` (Sell) |
| | `12: HTF_Setup_Aligned` | `1` when `HTF_Bias != 0 && HTF_Bias == Setup_Direction` |
| | `13: Setup_Score` | Final composite confluence score (`0–100`) |
| | `14: Risk_Reward` | Exact normalized `RR` of the candidate trade |
| | `15: SL_ATR_Dist` | Distance `|entryPrice - stopLoss| / atr` |
| **Time Context** | `10: Session_Code` | UTC session: `1` London (`08–12`), `2` NY (`13–21`), `0` Asian (`22–07`) |
| | `18: Hour_UTC` | Bar open hour in UTC (`0–23`) |

### C. Runtime Gate & Asset-Specific Preset Strategy
- `PredictFromFeatures` traverses all 120 trees, sums leaf log-odds margins, applies sigmoid $p = \frac{1}{1 + e^{-\text{margin}}}$, and compares $p$ against `GetEffectiveThreshold(symbol)` (or `InpMLMinProbability` if `> 0`).
- **Pass (`p >= threshold`):** Order proceeds to sizing & execution (`[IMSF EA EXECUTED] ... | ML=p/threshold`).
- **Reject (`p < threshold`):** Trade is filtered out without placing an order.
- **Why `InpUseMLFilter` defaults to `false` globally (`Presets/`):**
  - Strictly unseen OOS Strategy Tester benchmarks proved the filter delivers strong gains on **Gold (`XAUUSD M15`, `BE=false`)**, raising Profit Factor from `1.25 -> 1.55`, Sharpe `2.48 -> 5.57`, and cutting Equity DD `9.08% -> 6.13%` (`+$911.25` vs `+$525.91`).
  - Conversely, on `USDJPY M15` (`BE=true`), ML over-pruned winning trades (`PF 1.22 -> 0.93`).
  - Therefore, [Presets/](Presets/) ships asset-tuned `.set` profiles: use [XAUUSD_M15_ML_NoBE.set](Presets/XAUUSD_M15_ML_NoBE.set) (`UseMLFilter=true`, `EnableBreakEven=false`) for Gold `M15`, [GBPUSD_D1H4H1_SessionSwing.set](Presets/GBPUSD_D1H4H1_SessionSwing.set) / [EURUSD_D1H4H1_Swing.set](Presets/EURUSD_D1H4H1_Swing.set) for `H1` FX swing trading, and [USDJPY_M15_Intraday.set](Presets/USDJPY_M15_Intraday.set) for intraday `USDJPY`.
