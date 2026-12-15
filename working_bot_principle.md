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
    WKND -->|No| MNG["Manage Partial TP, Delayed BE & Trailing"]
    POS -->|No| BAR{"New Trigger Candle\nClosed & MTF Ready?"}
    MNG --> BAR
    BAR -->|No| SYNC["Skip / Async Sync Retry"]
    BAR -->|Yes| ALERTS["Render Visuals & Emit MTF Structure Alerts"]
    ALERTS --> SAFE{"Safety Guards Pass?\n(DD, Spread, Rollover, News, Algo On, Cap)"}
    SAFE -->|No| SKIP1["Ignore Bar (Silent Return)"]
    SAFE -->|Yes| SMC["CSignalGenerator::EvaluateBestSetup()\n(6 Sequential MTF SMC Gates)"]
    SMC -->|No Setup| SKIP2["Ignore Bar"]
    SMC -->|Setup Found| ML{"InpUseMLFilter\nEnabled?"}
    ML -->|No| SIZE["Limit Retest Check & CalculateLotSize()"]
    ML -->|Yes| SCORE{"CMLFilter::EvaluateSetup()\nprob >= threshold?"}
    SCORE -->|No| SKIP3["Ignore Weak Setup"]
    SCORE -->|Yes| SIZE
    SIZE --> EXEC["Execute Market or Limit Order\nPersist Signal & Bar State"]
```

### A. Continuous Tick-Level Trade Protection (`OnTick`)
Whenever at least one position for `_Symbol` matching `InpMagicNumber` is open:
1. **Weekend Gap Protection (`InpFlattenBeforeWeekend = true`):** If it is Friday at or after `20:45` (evaluated in UTC when `InpUseGmtRollover = true`), `CRiskManager::CloseAllPositions` liquidates open positions to avoid weekend gap risk.
2. **Partial Take-Profit Scaling (`InpEnablePartialTP = true` by default):**
   - Computes initial risk (`initialRisk = |openPrice - initialSL|`, latched per position via `IMSF_IR_*` GlobalVariables) and closes `InpPartialFraction` (`50%`) once favorable movement reaches `max(1.0 * atr, InpPartialTriggerR * initialRisk)` (`1.1R` default), leaving the remaining runner open.
3. **Delayed R-Locked Break-Even (`InpEnableBreakEven = true` by default):**
   - Once profit reaches `max(InpBreakEvenAtrMult * atr, InpBreakEvenTriggerR * initialRisk)` (`1.5R` default), Stop Loss moves to `openPrice +/- max(1.0 pip, 0.05 * atr, InpBreakEvenLockR * initialRisk)` (`+0.15R` profit lock).
   - *Asset Note:* Partial TP and Delayed BE are enabled for FX swing/intraday presets (`EURUSD`, `GBPUSD`), while `Presets/XAUUSD_M15_ML_NoBE.set` and `Presets/US100_M15_SessionLimit.set` set `InpEnableBreakEven = false` and `InpEnablePartialTP = false` so momentum runners reach full `2.0R+` targets without premature BE shakeouts.
4. **ATR Trailing Stop (`InpEnableTrailingStop = false` by default):**
   - Arms only after profit exceeds `max(1.5 * trailingMult * atr, 0.70 * tpDist)`, then trails price at `InpTrailingStopAtrMult * atr` while respecting broker `SYMBOL_TRADE_STOPS_LEVEL`.

### B. Pre-Trade Production Safeguards (When the Bot Refuses to Trade)
Notice that chart visuals and `CAlertManager` structure alerts (`[IMSF CHOCH]`, `[IMSF HTF_ZONE_TAP]`, `[IMSF LTF_SWEEP]`) execute on closed bars **before** the trade safeguards below. If any safeguard fails, the EA **ignores the bar silently** without placing an order:

| Guard Module | Default Rule | When It Refuses to Trade |
| :--- | :--- | :--- |
| **Daily Drawdown Breaker** (`CRiskManager`) | `InpMaxDailyDrawdownPct = 3.0%` | Live equity drops `>= 3.0%` below day-start balance (`IMSF_RM_*` `GlobalVariables`); closes symbol positions and locks entries until next day. |
| **Spread & Volatility Cap** (`CSpreadFilter`) | `InpMaxSpreadPips = 3.0` or `spread <= 0.25 * ATR` | Spread exceeds fixed pip cap **and** exceeds `25%` of Trigger ATR (`InpMaxSpreadAtrRatio`), protecting Gold (`XAUUSD`) and indices while still rejecting wide illiquid spikes. |
| **Rollover & Weekend Cutoff** (`CSpreadFilter`) | `21:45–23:15 UTC`, Fri `>= 17:00 UTC`, Sun `< 23:00 UTC` | Inside daily FX bank rollover (`InpUseGmtRollover = true`), Sunday thin open, or late Friday afternoon (`InpFridayCloseHour = 17`). Automatically **bypassed** on 24/7 Deriv synthetic symbols when `InpBypassFXGuardsOnSynthetics = true`. |
| **Economic Calendar News** (`CNewsFilter`) | `InpUseNewsFilter = true`, `±30 min` | High-impact events affecting symbol currencies (`XAU`/`XAG`/`US30`/`US500`/`US100`/`US Tech 100`/`Wall Street 30` -> `USD`, `Germany 40` -> `EUR`, `UK 100` -> `GBP`, `Japan 225` -> `JPY`). Automatically **bypassed** on 24/7 Deriv synthetics (`InpBypassFXGuardsOnSynthetics = true`). |
| **Algo Trading Permission** (MT5 Terminal) | `TERMINAL_TRADE_ALLOWED` & `MQL_TRADE_ALLOWED` | Top toolbar **Algo Trading** is OFF or **Allow Algo Trading** is unchecked in EA properties (alerts still fire, orders are silently skipped). |
| **Session & Position Cap** | `InpMaxOpenPositions = 1` + optional `InpUseSessionFilter` | Open + pending orders `>= InpMaxOpenPositions`, duplicate signal/bar (`IMSF_LASTSIG_*`), or outside `InpSessionStartHour`–`InpSessionEndHour` when enabled. |

---

## 2. How It Decides to OPEN vs. IGNORE a Setup

On each closed candle, `CTimeframeManager` synchronizes up to `250` closed bars across three independent `CMarketData` pipelines (**Tier 1 Macro** -> **Tier 2 Setup** -> **Tier 3 Trigger**), running:
1. `CSwingDetector` (confirmed pivots + ATR noise filter — strictly non-repainting; `5/5/8` default across tiers)
2. `CMarketStructure` (`HH`, `HL`, `LH`, `LL`, BOS, `CHoCH`, directional bias, plus optional `InpPersistBiasOnRange` across inside `LH+HL` consolidations)
3. `CZoneEngine` (clustered Supply/Demand zones with strength scoring)
4. `COrderBlockEngine` (institutional order blocks and closed-bar mitigation state)
5. `CFVGEngine` (Fair Value Gaps and fill/mitigation tracking)
6. `CLiquidityEngine` (unswept Equal Highs/Lows `EQH`/`EQL` and recent liquidity sweeps)

Once safety guards pass, [SignalGenerator.mqh](MQL5/Include/SMC/SignalGenerator.mqh) (`EvaluateBestSetup` / `EvaluateSetupFromData`) scores Buy (`ask`) and Sell (`bid`) candidates across **Tier 1 Macro**, **Tier 2 Setup**, and **Tier 3 Trigger**. A position is opened **only if ALL 6 sequential gates pass**:

* **Gate 1 — Higher-Timeframe Trend Alignment:**
  * `Macro` trend bias must match trade direction (`BULLISH` for Buy, `BEARISH` for Sell).
  * With `InpRequireSetupHarmony = true` (default), `Setup` bias must **also** strictly match `Macro` (if `Setup` is neutral or opposite, the signal is **ignored**).
* **Gate 2 — Institutional Point of Interest (`InpRequireHTFPOI = true`):**
  * Price must be inside or within `1.5 ATR` of an unmitigated aligned `Macro` Supply/Demand Zone or Order Block (or `1.0 ATR` on `Setup`).
* **Gate 3 — Lower-Timeframe Catalyst:**
  * Requires a confirmed latest Trigger swing plus at least one of:
    * An aligned **Liquidity Sweep** (`1–4` bars prior), **or**
    * A structural **`CHoCH` reversal**, **or**
    * A pullback swing (**`HL`** in an uptrend / **`LH`** in a downtrend — it explicitly **ignores** chasing `HH`/`LL` extremes).
  * *(Setting `InpRequireSweepOrCHoCH = true` disables plain pullbacks and allows only sweeps or `CHoCH`.)*
* **Gate 4 — FVG / OB Entry & Candle Filter:**
  * Price must be inside or within `InpFvgProximityAtr * ATR` (`0.25` on `H1` FX swings, `0.50` default) of an active unmitigated aligned Fair Value Gap or Order Block (`InpRequireFVGMitigation = true`).
  * The closed Trigger candle must close in the trade direction (`InpRequireCandleConfirm = true`: bullish close for Buy, bearish close for Sell) and must not be an exhausted impulse spike (`|close - open| / ATR <= InpMaxTriggerBodyAtr`, e.g., `1.2` on FX; `0.0` disabled on `XAUUSD` / `US100`).
* **Gate 5 — Confluence Score $\ge 70$ (`InpMinConfluenceScore = 70`):**
  * [TimeframeManager.mqh](MQL5/Include/SMC/TimeframeManager.mqh#L232-L282) builds the base score (`40` + up to `50` for 3-tier trend harmony, or `-25` on Macro/Setup conflict + `10` for active sweep + `10` for Macro Zone/OB tap, clamped `[0, 100]`), and [SignalGenerator.mqh](MQL5/Include/SMC/SignalGenerator.mqh#L373-L383) adds setup bonuses (`+10` HTF POI, `+10` FVG/OB mitigation, `+5` Trigger sweep/CHoCH, capped `[0, 100]`). Setups scoring `< 70` are **ignored**.
* **Gate 6 — Structural SL, Liquidity TP & Risk Sizing:**
  * **SL** is placed behind the protective Trigger swing (or sweep wick) + `InpSlAtrBuffer * ATR` (`0.5 ATR` buffer), and **ignored** if tighter than `InpMinStopAtrMult` (`1.2–1.5 ATR`) or wider than `5.0 ATR` (or broker `SYMBOL_TRADE_STOPS_LEVEL`).
  * **TP** targets an opposing unswept Liquidity Pool (`EQH` for Buy, `EQL` for Sell) within `[minRR, minRR + 1.5R]`, or defaults to `InpMinRiskRewardRatio` (`2.0R`). Normalized `RR` must be `>= minRR - 0.05`.
  * **Duplicate Lock:** Same `signalTime` or bar (`g_lastTradedSignalTime`, `g_lastTradedBarTime`) cannot be traded twice.
  * **Dynamic Lot Sizing (`CRiskManager::CalculateLotSize`):** Computes `riskAmount = AccountBalance * (InpRiskPercent / 100)` and `lots = riskAmount / ((|entry - sl| / tickSize) * tickValue)`, floored to `SYMBOL_VOLUME_STEP` and scaled down if margin exceeds `85%` of free margin.
* **Optional Gate 7 — Native ML Filter ([MLFilter.mqh](MQL5/Include/SMC/MLFilter.mqh)):**
  * If `InpUseMLFilter = true` (enabled on `XAUUSD`), 120 embedded decision trees score 21 features and **ignore** setups below threshold (`0.42` on Gold).
* **Execution Mode (`Market` vs. `Limit Retest`):**
  * Enters **at market**, or if `InpUseLimitEntry = true` (used on `XAUUSD M15`, `US100 M15`, `USDJPY M15`, `EURUSD M15`) and price is already slightly past the FVG/OB, places a **Limit order** at the proximal FVG/OB edge expiring after `InpLimitExpiryBars` (`4` Trigger bars).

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
  - Strictly unseen OOS Strategy Tester benchmarks proved the native `v3` XGBoost filter delivers strong gains on **Gold (`XAUUSD M15`, Limit + `NoBE`)**, lifting Strategy Tester OOS Profit Factor from `1.87 -> 2.60` (`EqDD 3.46%`, `+$1,219.32` over `2025.10–2026.12`) and 30-month OOS from `1.27 -> 1.71` (`+$1,550.98`, `EqDD 7.66%`).
  - Conversely, on FX pairs (`EURUSD M15`, `USDJPY M15`, `GBPUSD M15`) and `US Tech 100 M15`, pure execution rules outperformed ML filtering in Strategy Tester OOS (`EURUSD M15 PF 1.07` vs `0.64`; `USDJPY M15 PF 1.22` vs `0.73`).
  - Therefore, [Presets/](Presets/) ships asset-tuned `.set` profiles: use [Portfolio_Deriv_Full_8Asset.set](Presets/Portfolio_Deriv_Full_8Asset.set) for single-chart 8-asset FX + Metals + Indices + 24/7 Synthetics (`XAUUSD`, `GBPUSD`, `US Tech 100`, `GBPNZD`, `EURGBP`, `USDCHF`, `Volatility 50 (1s) Index`, `DEX 900 DOWN Index`), [Portfolio_MultiAsset_Verified.set](Presets/Portfolio_MultiAsset_Verified.set) for the 6-asset FX + Metals + Indices core, [XAUUSD_M15_ML_NoBE.set](Presets/XAUUSD_M15_ML_NoBE.set) (`UseMLFilter=true`, `EnableBreakEven=false`) for Gold `M15`, [GBPUSD_D1H4H1_SessionSwing.set](Presets/GBPUSD_D1H4H1_SessionSwing.set) / [EURGBP_D1H4H1_SessionSwing.set](Presets/EURGBP_D1H4H1_SessionSwing.set) / [GBPNZD_D1H4H1_SessionSwing.set](Presets/GBPNZD_D1H4H1_SessionSwing.set) / [USDCHF_D1H4H1_NoBE.set](Presets/USDCHF_D1H4H1_NoBE.set) / [EURUSD_D1H4H1_Swing.set](Presets/EURUSD_D1H4H1_Swing.set) for `H1` FX swing trading, [DEX900DOWN_H1_SynSwing.set](Presets/DEX900DOWN_H1_SynSwing.set) / [V50_1s_H1_SynSwing.set](Presets/V50_1s_H1_SynSwing.set) for 24/7 `H1` Deriv synthetic swings, [US100_M15_SessionLimit.set](Presets/US100_M15_SessionLimit.set) for `US Tech 100 M15`, and [USDJPY_M15_Intraday.set](Presets/USDJPY_M15_Intraday.set) / [EURUSD_M15_LimitIntraday.set](Presets/EURUSD_M15_LimitIntraday.set) for intraday FX.
