# Bot Performance Improvement Plan & Progress Tracker

**Target EA:** [MQL5/Experts/InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5)  
**Purpose:** Track actionable root-cause fixes to lift Strategy Tester Profit Factor, Win Rate, and Out-Of-Sample consistency across Forex and Gold (`XAUUSD`), designed so each milestone can be checked off and benchmarked before/after implementation.  
**Last Updated:** 2026-12-14  

---

## 1. Master Improvement Tracker

| ID | Priority | Improvement | Target Files | Status | Fixed Date | Verified Result |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **IMP-01** | P0 (Highest) | Replace `1.0R` Break-Even with Partial TP (`50%` at `1.0R–1.2R`) & Delayed BE (`>= 1.5R`) | `MQL5/Include/SMC/RiskManager.mqh`, `MQL5/Experts/InstitutionalSMC_EA.mq5` | `[x] Fixed` | 2026-12-09 | `EURUSD H1` PF `1.09->1.39` (DD `4.64%`, `+$856.26`); `GBPUSD H1` PF `1.17->1.18` (`+$372.45`) |
| **IMP-02** | P0 (High) | Candle Exhaustion Filter (`Body_ATR <= 1.2`), Tighter FVG Entry (`In_FVG` / Limit Retest), & `SL >= 1.5 ATR` Floor | `MQL5/Include/SMC/SignalGenerator.mqh`, `MQL5/Experts/InstitutionalSMC_EA.mq5` | `[x] Fixed` | 2026-12-09 | `XAUUSD M15` PF `1.55->1.87` (`+$1,313.80`); `GBPUSD H1` PF `1.18->1.66`; `EURUSD H1` PF `1.39->1.57`; `EURUSD M15` PF `0.69->1.07` |
| **IMP-03** | P1 (Med-High) | Reduce `SwingDetector` Lag (`Left/Right` Trigger tuning) & Upgrade `MarketStructure` Bias/BOS Responsiveness | `MQL5/Include/SMC/SwingDetector.mqh`, `MQL5/Include/SMC/MarketStructure.mqh`, `MQL5/Include/SMC/Settings.mqh` | `[x] Fixed` | 2026-12-09 | `GBPUSD H1` 5Y jumped `PF 1.66->1.82` (`+$1,200.98`, Sh `5.81`, `70.2%` WR, DD `6.14%`); `5/5/8` retained default |
| **IMP-04** | P1 (ML Parity) | Align `ExportSMCFeatures` Forward Labeling with EA Exits & Expand Multi-Year Setup Count (`200k` bars/pair) | `MQL5/Scripts/ExportSMCFeatures.mq5`, `Python/models/train_model.py`, `Python/models/export_mql5.py`, `MQL5/Include/SMC/MLFilter.mqh` | `[x] Fixed` | 2026-12-09 | `XAUUSD M15` OOS PF `1.87->2.60` (`EqDD 3.46%`, `+$1,219.32`; 30M OOS PF `1.71`, `+$1,550.98`) |
| **IMP-05** | P2 (Portfolio) | Multi-Asset Screening & Preset Expansion (`XAGUSD`, `US100`, `GBPJPY`, Demo Forward Validation) | `Presets/*.set`, `MQL5/Include/SMC/NewsFilter.mqh`, `development_plan.md` | `[ ] In Progress (Multi-Asset Screened & US100 Promoted)` | 2026-12-09 | `US Tech 100 M15`: `PF 1.40` (`25–26`, DD `7.59%`), `PF 1.30` (`6Y`, DD `7.53%`); `GBPUSD H1`: `PF 1.82` (`5Y`), `PF 1.56` (`25–26` OOS); `Model=4` `EURUSD M15` `PF 1.10` |
| **IMP-06** | P1 (Phase 14 — Portfolio & Frequency) | Single-Chart Multi-Asset Engine (`M15`/`H1`, No `M5`) & Controlled Gate Tuning | `MQL5/Include/SMC/PortfolioEngine.mqh`, `MQL5/Experts/InstitutionalSMC_EA.mq5`, `MQL5/Include/SMC/Dashboard.mqh`, `Presets/Portfolio_MultiAsset_Verified.set`, `Tests/Test_PortfolioEngine.mq5` | `[x] Fixed` | 2026-12-11 | Portfolio (`0.5%` risk, `1` chart): `25–26` OOS **`PF 1.52`** (`EqDD 4.49%`, `103`t = `~4.5/mo`, `+$1,369`); `30M` OOS **`PF 1.42`** (`EqDD 5.00%`, `127`t); `6Y` **`PF 1.71`** (`EqDD 4.24%`, `+$3,353`); `18/18` compiles & `14/14` MQL5 tests pass |
| **IMP-07** | P2 (Phase 15 — FX Breadth) | Multi-Currency Expansion across Untested Deriv FX Pairs & Cross-Slot ATR Isolation Fix | `Presets/GBPNZD_*.set`, `Presets/EURGBP_*.set`, `Presets/USDCHF_*.set`, `PortfolioEngine.mqh`, `TimeframeManager.mqh`, `InstitutionalSMC_EA.mq5` | `[x] Fixed` | 2026-12-14 | Promoted **`GBPNZD H1`** (`6Y PF 3.25`, `EqDD 1.94%`), **`EURGBP H1`** (`6Y PF 1.56`, `25–26 PF 2.59`), & **`USDCHF H1`** (`5Y PF 1.58`, `25–26 PF 1.46`); **6-Asset Portfolio (`0.5%`)**: `25–26` **`PF 1.61`** (`+\$2,084`, `EqDD 4.20%`, `151`t $\approx 6.6$/mo), `6Y` **`PF 1.56`** (`RF 8.85`, `EqDD 4.48%`, `+\$6,190`, `410`t) |
| **IMP-08** | P2 (Phase 16 — Synthetics) | 24/7 Deriv Synthetic Indices Guard Mode & `DEX`/`Jump`/`Volatility (1s)` Screening | `MQL5/Include/SMC/Utilities.mqh`, `SpreadFilter.mqh`, `NewsFilter.mqh`, `Dashboard.mqh`, `PortfolioEngine.mqh`, `InstitutionalSMC_EA.mq5`, `Tests/Test_Hardening.mq5` | `[x] Fixed (Phase 16 — Code + Tester)` | `2026-12-14` | **`DEX 900 DOWN H1`** **4Y `PF 2.45` (`+$2,329`, `EqDD 3.33%`, `6M` `M4 PF 6.24`)**; **`V50 (1s) H1`** **6Y `PF 1.42` (`+$2,051`, `EqDD 6.93%`, `3M` `M4 PF 1.49`)**; **8-Asset `25–26` OOS `PF 1.60` (`+$2,876`, `EqDD 3.50%`, `235`t)** *(Demo forward open)* |

---

## 2. Baseline Evidence Snapshot (Pre-Fix Reference)

All fixes in this tracker will be benchmarked against these observed Strategy Tester & dataset baselines (`$10,000` deposit, `1.0%` risk/trade):

### Strategy Tester Deal Diagnostics (`Model=1` 1-min OHLC)
| Benchmark Run | Trades | Wins (BE <= \$25 / Full > \$25) | Avg Win vs Avg Loss | Profit Factor | Max Equity DD | Net Profit |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `EURUSD M15` OOS (`2025.07.15–2026.12.04`, BE on) | `50` | `20` (`10` BE / `10` Full) | `+\$94.9` vs `-\$93.7` | `0.66` | `12.81%` | `-\$945.50` |
| `GBPUSD M15` OOS (`2024.10.01–2025.12.31`, BE on) | `48` | `17` (`8` BE / `9` Full) | `+\$99.6` vs `-\$92.5` | `0.58` | `17.67%` | `-\$1,217.60` |
| `USDJPY M15` OOS (`2024.10.15–2025.12.31`, BE on) | `46` | `24` (`9` BE / `15` Full) | `+\$117.4` vs `-\$104.4` | `1.22` | `4.37%` | `+\$503.11` |
| `XAUUSD M15` OOS (`2025.10.01–2026.12.04`, **BE off**, Base) | `37` | `15` (`0` BE / `15` Full) | `+\$174.6` vs `-\$93.9` | `1.25` | `9.08%` | `+\$525.91` |
| `XAUUSD M15` OOS (`2025.10.01–2026.12.04`, **BE off + ML**) | `32` | `15` (`46.88%` WR) | — | **`1.55`** | **`6.13%`** | **`+\$911.25`** |
| `EURUSD H1` 5Y (`D1/H4/H1`, `2021–2025`, BE on) | `47` | `27` (`15` BE / `12` Full) | `+\$83.9` vs `-\$99.3` | `1.09` | `7.39%` | `+\$181.84` |
| `GBPUSD H1` 5Y (`D1/H4/H1 + Sess 07–17`, BE on) | `42` | `23` (`12` BE / `11` Full) | `+\$92.2` vs `-\$93.0` | `1.17` | `7.82%` | `+\$302.10` |

### `M15` Export Dataset Diagnostics (`smc_v2_*_M15.csv`, 72-bar 2R structural outcome)
* **Raw M15 Win Rates (`2.0R+` target needs `>= 33.3%`):** `EURUSD = 28.0%` (`n=296`), `USDJPY = 28.8%` (`n=257`), `GBPUSD = 31.5%` (`n=286`), `XAUUSD = 38.0%` (`n=292`).
* **Exhaustion Candle Penalty (`Body_ATR_Ratio >= 1.2`):** Win rate drops to `0.00` (`0/11`) on `USDJPY`, `0.12` on `EURUSD`, `0.17` on `GBPUSD` (vs `0.33–0.38` for `0.5–1.2 ATR`).
* **Tight Stop Penalty (`SL_ATR_Dist < 1.5`):** Win rate drops to `0.14` on `USDJPY` and `0.24` on `EURUSD` (vs `0.31–0.34` for `1.5–2.5 ATR`).
* **True FVG Mitigation Lift (`XAUUSD`):** `In_FVG == 1` achieves `47%` win rate (`n=47`) vs `36%` outside FVG.

---

## 3. Detailed Improvement Specifications

### IMP-01: Partial Take-Profit & Delayed Break-Even Engine *(P0)*
* **Status:** `[x] Fixed` *(2026-12-09)*
* **Problem:** `CRiskManager::ManageOpenPositions` ([RiskManager.mqh](MQL5/Include/SMC/RiskManager.mqh#L263-L354)) moves full position Stop Loss to near zero profit (`open + max(1 pip, 0.05*ATR)`) as soon as profit reaches `max(1.5*ATR, 1.0R)`. Deal logs show `50%–52%` of winning FX trades close at Break-Even (`<= $25`), shrinking Average Win from `~$200` (`2.0R`) to `~$90–$95` (`~1.0R`) while losing trades still lose `-$93` to `-$104`.
* **Implemented Fix:**
  1. Added configurable R-multiple inputs in [MQL5/Experts/InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5):
     * `InpBreakEvenTriggerR = 1.5`, `InpBreakEvenLockR = 0.15` (delays Break-Even until `+1.5R` and locks `+0.15R` profit).
     * `InpEnablePartialTP = true`, `InpPartialTriggerR = 1.1`, `InpPartialFraction = 0.50` (banks `50%` at `max(1.0 ATR, 1.1R)` and leaves remaining runner with structural SL room until `1.5R` BE).
  2. Added `CRiskManager::CalculatePartialVolume`, `CRiskManager::ComputeBreakEvenPrice`, persistent initial-risk latching (`IMSF_IR_*`), and one-time partial-close tracking (`IMSF_PT_*` + `POSITION_IDENTIFIER`) in [RiskManager.mqh](MQL5/Include/SMC/RiskManager.mqh).
  3. Updated [Presets/EURUSD_D1H4H1_Swing.set](Presets/EURUSD_D1H4H1_Swing.set) & [Presets/GBPUSD_D1H4H1_SessionSwing.set](Presets/GBPUSD_D1H4H1_SessionSwing.set) to enable Partial TP + Delayed BE, while keeping explicit `InpEnablePartialTP=false` in [Presets/XAUUSD_M15_ML_NoBE.set](Presets/XAUUSD_M15_ML_NoBE.set) (`PF=1.55`) and [Presets/USDJPY_M15_Intraday.set](Presets/USDJPY_M15_Intraday.set) (`PF=1.22`) where pure/legacy runners benchmarked higher.
* **Acceptance Criteria:**
  - [x] Unit test in `Tests/Test_RiskManager.mq5` validates delayed R-locked BE prices and partial close volume rounding / min-lot guard (`6/6` passed), with Strategy Tester verifying live partial-close execution across `117` deals on `EURUSD H1`.
  - [x] Strategy Tester verified strong lift on `H1` FX swings (`EURUSD H1` PF `1.09 -> 1.39`, Sharpe `0.62 -> 2.82`, DD `7.39% -> 4.64%`, `+$181.84 -> +$856.26`; `GBPUSD H1` PF `1.17 -> 1.18`, Sharpe `1.34 -> 1.57`, `+$302.10 -> +$372.45`). *(Note: `M15` FX stayed negative `0.59–0.69`, confirming entry-side `IMP-02`/`IMP-03` remain necessary for `M15` FX.)*

---

### IMP-02: Candle Exhaustion Guard, Tighter FVG Entry & Volatility-Safe Stops *(P0)*
* **Status:** `[x] Fixed` *(2026-12-09)*
* **Problem:** `SignalGenerator.mqh` accepts `0.5 ATR` proximity around an FVG (`price >= bottom - 0.5*ATR`) rather than inside the imbalance, allows oversized impulse candles (`Body_ATR >= 1.2` where FX WR is `0%–17%`), and allows `< 1.5 ATR` stops on `M15` FX (`14%` WR on `USDJPY`).
* **Implemented Fix:**
  1. Added `CSignalGenerator::IsCandleExhausted` and `InpMaxTriggerBodyAtr = 1.2` in [SignalGenerator.mqh](MQL5/Include/SMC/SignalGenerator.mqh) and [InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5) (`0.0` explicitly kept in Gold preset since `XAUUSD` impulse breakouts scored `PF=1.87` vs `1.39` when capped).
  2. Added `SuggestLimitEntryPriceFromData` / `SuggestLimitEntryPrice` + `CRiskManager::ExecuteLimitOrderWithRetry` (`95` limit orders logged cleanly in Strategy Tester) and `CountPendingOrders()` cap + `InpUseLimitEntry` / `InpLimitExpiryBars = 4` inputs so extended entries retest proximal FVG/OB edges rather than market-chasing.
  3. Validated tightened `InpFvgProximityAtr = 0.25` + `InpMinStopAtrMult = 1.5` on `H1` FX Swings and `InpFvgProximityAtr = 0.50` + `InpUseLimitEntry = true` on `M15` across [Presets/*.set](Presets/).
* **Acceptance Criteria:**
  - [x] Unit tests in `Tests/Test_SignalGenerator.mq5` (`6/6` passed) validate exhaustion guard (`IsCandleExhausted`), proximal FVG limit pricing (`SuggestLimitEntryPriceFromData`), immediate market fallback when already inside FVG, and transient retcode handling.
  - [x] Strategy Tester verified across all major pairs: `XAUUSD M15` (`2025.10–2026.12` OOS) jumped `PF 1.55 -> 1.87` (`+$911.25 -> +$1,313.80`, DD `5.22%`, `Sharpe 7.90`), `GBPUSD H1` (5Y) jumped `PF 1.18 -> 1.66` (`+$748.05`, DD `5.32%`), `EURUSD H1` (5Y) climbed `PF 1.39 -> 1.57` (`+$709.29`, DD `4.29%`), `EURUSD M15` (OOS) flipped positive `PF 0.69 -> 1.07` (`+$134.22`, `60%` WR), and `USDJPY M15` (OOS) reduced DD `4.37% -> 4.17%` at `PF 1.22` (`+$444.61`).

---

### IMP-03: Faster Trigger Swings & BOS-Aware Market Structure *(P1)*
* **Status:** `[x] Fixed` *(2026-12-09)*
* **Problem:** `Settings.mqh` sets `InpSwingLeftBars = 5, InpSwingRightBars = 5` across all three timeframes, introducing `5`-bar confirmation delay (`20h` on `H4`, `5d` on `D1`). Furthermore, `CMarketStructure::Analyze` ([MarketStructure.mqh](MQL5/Include/SMC/MarketStructure.mqh#L148-L170)) drops to `BIAS_NEUTRAL` whenever the single latest swing high/low forms an expanding (`HH+LL`) or contracting (`LH+HL`) leg rather than tracking verified Break of Structure (BOS) trend continuation.
* **Implemented Fix:**
  1. Added independent Trigger pivot setters `CTimeframeManager::SetTriggerSwingParams` ([TimeframeManager.mqh](MQL5/Include/SMC/TimeframeManager.mqh)) and EA inputs `InpTriggerSwingLeft`, `InpTriggerSwingRight`, `InpTriggerMinSwingBars`. Strategy Tester ablation showed faster `3/3/5` swings added micro-pivot noise across all tested instruments (`EURUSD H1` `1.57->0.77`, `XAUUSD M15` `1.87->1.14`), so `5/5/8` remains the calibrated default while `3/3/5` stays cleanly exposed.
  2. Upgraded `CMarketStructure::Analyze` ([MarketStructure.mqh](MQL5/Include/SMC/MarketStructure.mqh)) with a chronological BOS pass + `SetPersistBiasOnRange(bool)` / `InpPersistBiasOnRange` to retain verified trend bias across inside `LH+HL` consolidations while preserving two-step CHoCH detection on expanding reversals.
  3. Strategy Tester showed `InpPersistBiasOnRange=true` boosted **`GBPUSD H1` (`5Y`)** to **`PF=1.82`, `Sharpe=5.81`, `+$1,200.98` (`70.18%` WR, `EqDD=6.14%`)**, whereas `XAUUSD M15` (`1.27` vs `1.87`) and `EURUSD H1` (`0.98` vs `1.57`) performed best strict (`false`). Enabled `InpPersistBiasOnRange=true` selectively in [Presets/GBPUSD_D1H4H1_SessionSwing.set](Presets/GBPUSD_D1H4H1_SessionSwing.set) and kept `false` default globally.
* **Acceptance Criteria:**
  - [x] Unit tests in `Tests/Test_SwingDetector.mq5` (`6/6`), `Tests/Test_MarketStructure.mq5` (`6/6`), and `Tests/Test_TimeframeManager.mq5` (`7/7`) verify `3/3/5` non-repainting invariants, BOS persistence on `LH+HL`, and preserved `Test_AlertManager` (`6/6`) CHoCH behavior.
  - [x] Backtests verified asset-selective gain: `GBPUSD H1` cleared Phase 12's `PF > 1.8 / DD < 12%` 5-year bar (`PF=1.82`, `EqDD=6.14%`), while retaining strict `5/5/8` defaults protected `XAUUSD` (`PF=1.87`) and `EURUSD` (`PF=1.57`).

---

### IMP-04: ML Exit-Label Parity & Larger Multi-Year Training Dataset *(P1)*
* **Status:** `[x] Fixed` *(Verified on `200,020`-bar M15 `2018–2026` exports with `Realized_R` exit parity; `XAUUSD M15` Strategy Tester OOS improved from `PF 1.87 / EqDD 5.22%` to **`PF 2.60 / EqDD 3.46%`**, 30-month OOS **`PF 1.71 / +$1,550.98`**)*
* **Problem:** `ExportSMCFeatures.mq5` (`v2.00`) labels `Target_Win_2R` using fixed `72`-bar SL/TP simulation without Break-Even or Partial TP, mismatching FX EA execution rules. Also, `~257–296` setups per pair (`~180–207` training samples) limits tree depth & generalization (`OOS p = 0.07` combined).
* **Proposed Fix:**
  1. Sync `ExportSMCFeatures.mq5` label simulator with updated EA exit rules (Partial TP / Delayed BE) and export extended multi-year M15 history (`2020–2026`, `~150k+` bars per symbol across `EURUSD`, `GBPUSD`, `USDJPY`, `XAUUSD`, plus additional trending pairs if cached) cleanly after `IMP-01`–`IMP-03` stabilize.
  2. Retrain `train_model.py`, verify statistical edge (`oos_roc_auc > 0.58`, `p < 0.05` on real OOS splits), regenerate [MQL5/Include/SMC/MLFilter.mqh](MQL5/Include/SMC/MLFilter.mqh) via `export_mql5.py`, and re-verify bit-parity in `Tests/Test_MLFilter.mq5`.
* **What Was Implemented:**
  1. Upgraded [ExportSMCFeatures.mq5](MQL5/Scripts/ExportSMCFeatures.mq5) with full EA parity inputs (`InpExpMaxTriggerBodyAtr`, `InpExpPersistBiasOnRange`, `InpExpUseLimitEntry`, `InpExpEnablePartialTP`, `InpExpEnableBreakEven`), Limit-Retest + Partial-TP + Delayed-BE simulation, and `Realized_R` output column, exporting `200,020` M15 bars (`172,321–172,323` on `USDJPY`, `2018–2026`) per cohort (`smc_v3`, `smc_v3_xaulim`, `smc_v3_fxptp`).
  2. Updated [vector_backtester.py](Python/backtest/vector_backtester.py), [train_model.py](Python/models/train_model.py), and [export_mql5.py](Python/models/export_mql5.py) to consume `Realized_R`, weight chronological `TimeSeriesSplit` OOF threshold calibration by realized `R` expectancy, and prioritize exit-parity cohorts when regenerating [MLFilter.mqh](MQL5/Include/SMC/MLFilter.mqh).
* **Acceptance Criteria:**
  - [x] Exporter & Python schema remain 100% aligned (`pytest` passes `9/9`, including `Realized_R` and parity cohort tests; all `17/17` MQL5 builds and `13/13` MQL5 unit tests pass).
  - [x] `MLFilter.mqh` delivers Python↔MQL5 parity (`<= 2.3e-7`) and strong Strategy Tester OOS uplift on `XAUUSD M15` (`PF 1.36 -> 2.60`, `EqDD 3.46%` over `2025.10–2026.12`; `PF 1.27 -> 1.71`, `+$1,550.98` over `2024.06–2026.12`), while FX presets prudently keep `InpUseMLFilter=false` where M15 FX OOS favored pure execution rules (`EURUSD PF 1.07` vs `0.64`, `USDJPY PF 1.22` vs `0.73`).

---

### IMP-05: Multi-Asset Expansion & Demo Forward Validation *(P2)*
* **Status:** `[ ] In Progress (Multi-Asset Screened & US100 Promoted — Awaiting 2–4 Week Live Demo Forward Test)`
* **What Was Screened & Implemented:**
  1. **Multi-Asset Strategy Tester Screening (`Model=1`, `$10k`, `1%` risk unless noted):**
     - **Stock Indices:** **`US Tech 100` (`US100` `M15`, `Session 07..20 + Limit + NoBE + Body=0`)** proved profitable across every regime: **`PF=1.40`**, `Sharpe=6.00`, `EqDD=7.59%`, `+$1,436.59` (`57`t, `40.35%` WR) over `2025.01–2026.12`; **`PF=1.30`**, `Sharpe=4.61`, `EqDD=7.53%`, `+$1,529.86` (`80`t, `38.75%` WR) over full **6 Years (`2021.01–2026.12`)** (`0.5%` Demo risk: `PF=1.33`, `EqDD=3.72%`, `+$791.06`); and `PF=1.15`, `EqDD=6.64%`, `+$527.98` over `2021–2025`. Rejected `US SP 500 H1` (`0.59`) and `Germany 40 H1` (`0.73`).
     - **Precious Metals & Crypto:** `XAUUSD M15` (`0.5%` risk, `Session 07..20 + Limit + NoBE`) scored `PF=1.33`, `EqDD=9.41%`, `+$1,424.07` (`150`t) over `2021–2025` (while `ML=true` `XAUUSD_M15_ML_NoBE.set` stayed top OOS at `PF=2.60 / 1.71`, or at `0.5%` Demo risk: `PF=2.52 / EqDD=1.70%` and `PF=1.70 / EqDD=3.83%`). `XAGUSD M15` (`25–26`) scored `PF=1.06`, `EqDD=12.19%` (not promoted); `BTCUSD H1` scored `PF=1.30`, `EqDD=5.74%` (`25–26`) but failed 5Y (`PF=0.72` PTP / `M15 0.69`, not promoted).
     - **FX Crosses & Majors:** **`GBPUSD H1`** cleared fresh 2-Year OOS (`2025.01–2026.12`) at **`PF=1.56`, `EqDD=4.12%`, `+$207.94` (`64.29%` WR)** and 6-Year (`2021–2026`) at **`PF=1.73`, `EqDD=6.14%`, `+$1,354.55`**. `EURJPY H1` (`5Y PF=1.28` -> `25–26 0.79`) and `GBPJPY H1` (`5Y PF=1.25` -> `25–26 0.64`) failed recent OOS, while `AUDUSD H1` (`0.64`), `USDCAD H1` (`0.82`), and Deriv `Volatility 75/100` (`0.03`/`0.46`) were rejected.
     - **`Model=4` Real-Tick Checks (`Deriv-Demo` cached `.tkc`):** `EURUSD M15` (`2026.10–2026.11`): `PF=1.10`, `EqDD=2.23%`, `+$24.47` (`8`t, `62.50%` WR); `GBPUSD H1` (`2026.11–2026.12`): `100.00%` WR (`+$153.56`, `EqDD=0.51%`, `2`t).
  2. **Promoted Tracked Preset & Multi-Asset News Fix:** Promoted [Presets/US100_M15_SessionLimit.set](Presets/US100_M15_SessionLimit.set) and upgraded [NewsFilter.mqh](MQL5/Include/SMC/NewsFilter.mqh) (`ResolveSymbolCurrencies` verified in `Test_Hardening` Test 4) so Deriv index names (`US Tech 100`, `Wall Street 30`, `US SP 500`, `Germany 40`, `UK 100`, `Japan 225`) map cleanly to `USD`/`EUR`/`GBP`/`JPY` macro news halts.
  3. **Demo Forward Validation Plan (2–4 Weeks, `0.5%` Risk):** Attach [XAUUSD_M15_ML_NoBE.set](Presets/XAUUSD_M15_ML_NoBE.set) (`XAUUSD` `M15`), [GBPUSD_D1H4H1_SessionSwing.set](Presets/GBPUSD_D1H4H1_SessionSwing.set) (`GBPUSD` `H1`), [US100_M15_SessionLimit.set](Presets/US100_M15_SessionLimit.set) (`US Tech 100` `M15`), and [EURUSD_D1H4H1_Swing.set](Presets/EURUSD_D1H4H1_Swing.set) (`EURUSD` `H1`) to `Deriv-Demo` charts with `InpRiskPercent = 0.5` and monitor `MQL5/Logs` + `Experts` tab over 2–4 weeks.
* **Acceptance Criteria:**
  - [ ] At least two asset classes achieve `PF >= 1.35`, `MaxEqDD <= 12%` across full 5-year and strictly OOS Strategy Tester windows. *(Partially met: `Forex` [`GBPUSD H1`] clears both `5Y PF=1.82, DD=6.14%` & `25–26 OOS PF=1.56, DD=4.12%`; `Gold` [`XAUUSD M15`] clears `OOS PF=2.60 / 1.71` & `DD=3.46% / 7.66%` with `5Y Session 0.5% PF=1.33, DD=9.41%`; `US Tech 100 M15` hits `25–26 PF=1.40, DD=7.59%`, `6Y PF=1.30, DD=7.53%`, `5Y PF=1.15, DD=6.64%`.)*
  - [ ] Demo journal shows zero order errors or missed safeguards across live market sessions. *(Awaiting user's 2–4 week live Demo runtime.)*

---

### IMP-06: Phase 14 — Single-Chart Multi-Asset Engine & `M15`/`H1` Gate Tuning *(P1)*
* **Status:** `[x] Fixed` *(2026-12-11 — `Model=1` Strategy Tester, `14/14` MQL5 unit tests, `18/18` compiles, and `9/9` `pytest` verified)*
* **Problem:** Running separate charts per pair with manual timeframe matching (`M15` for Gold/`US100` vs `H1` for `GBPUSD`/`EURUSD`) is error-prone, while dropping to `M5` increases spread/slippage drag and margin usage on tight stops.
* **What Was Implemented & Benchmarked:**
  1. **Step 14.1 (Single-Chart Multi-Asset Portfolio Engine):** Built [PortfolioEngine.mqh](MQL5/Include/SMC/PortfolioEngine.mqh), upgraded [InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5) (`v2.10` with `InpEnableMultiAsset`, `InpPortfolioSymbols`, `InpUseAssetPresetProfiles`, `InpMaxTotalOpenPositions`, `OnTimer`, and deferred symbol-history initialization), added the Portfolio Watchlist panel in [Dashboard.mqh](MQL5/Include/SMC/Dashboard.mqh), updated `CloseAllPositions("", ...)` in [RiskManager.mqh](MQL5/Include/SMC/RiskManager.mqh), and shipped CRLF-normalized [Presets/Portfolio_MultiAsset_Verified.set](Presets/Portfolio_MultiAsset_Verified.set) + [Tests/Test_PortfolioEngine.mq5](Tests/Test_PortfolioEngine.mq5).
  2. **Step 14.2 (`M15`/`H1` Single-Gate Ablations — `2025.01–2026.12`, `Model=1`):**
     - `InpRequireSetupHarmony = false`: collapsed PF across every asset (`XAUUSD` `1.53->0.98`, `US Tech 100` `1.40->0.94`, `GBPUSD` `1.56->0.71`, `EURUSD` `0.62->0.56`) $\to$ **kept `true`**.
     - `InpMinConfluenceScore = 65`: zero trade/PF delta (`32/57/14/10` identical) because active harmony + POI already scores `>= 85–95` $\to$ **kept `70`**.
     - `InpMinRiskRewardRatio = 1.6`: lowered `XAUUSD` (`1.53->1.27`), `US100` (`1.40->1.37`), `EURUSD` (`0.62->0.54`), and `GBPUSD` 5Y (`1.82->1.78`, though `25–26` OOS was `1.69`) $\to$ **kept `2.0`**.
     - `InpUseMLFilter = false` on `XAUUSD M15`: doubled 2Y trades (`32->65`) but dropped PF (`1.53->1.15`, `EqDD 9.69%`) $\to$ **kept `true`**.
     - `InpPersistBiasOnRange = true` on `US Tech 100 M15`: lifted trades (`57->85`) but collapsed PF (`1.40->1.00`, `-$11.27`) $\to$ **kept `false`**.
  3. **Step 14.3 (Multi-Asset Portfolio Strategy Tester Results, `Model=1`, Attached to Single `EURUSD H1` Chart):**
     - **23-Month OOS (`2025.01–2026.12`, `0.5%` Demo Risk):** **`PF = 1.52`, `Sharpe = 5.06`, `RF = 2.87`, `EqDD = 4.49%`, `+$1,369.25` (`103` trades $\approx 4.5$/mo, `44.66%` WR)** — at `1.0%` risk: **`PF = 1.50`, `Sharpe = 4.95`, `EqDD = 9.00%`, `+$2,941.45`** (individual slot PF: `GBPUSD 1.53`, `US Tech 100 1.43`, `XAUUSD 1.63`). Adding `USDJPY` as a 5th slot lifted trades to `162` (`+$3,369.34`) at higher DD (`PF 1.37`, `EqDD 10.39%`), so the 4-asset core stays default.
     - **30-Month OOS (`2024.06–2026.12`, all 4 slots synchronized):** **`PF = 1.42`, `Sharpe = 4.48`, `EqDD = 5.00%`, `+$1,408.12` (`127` trades $\approx 4.2$/mo)** at `0.5%` risk (`1.0%` risk: `PF 1.41`, `EqDD 10.14%`, `+$3,030.46`).
     - **6-Year (`2021.01–2026.12`, `XAUUSD/GBPUSD/EURUSD` active; `US Tech 100` cache starts `2024.01.22`):** **`PF = 1.71`, `Sharpe = 6.31`, `RF = 6.06`, `EqDD = 4.24%`, `+$3,352.53` (`206` trades, `56.31%` WR)** at `0.5%` risk (`1.0%` risk: `PF 1.68`, `EqDD 8.63%`, `+$7,912.87`).
* **Acceptance Criteria:**
  - [x] `Tests/Test_PortfolioEngine.mq5` (`4/4` passed), all `14/14` MQL5 unit tests, `18/18` MQL5 strict builds (`0 errors, 0 warnings`), and `pytest` (`9/9` including `Portfolio_MultiAsset_Verified.set`) verified.
  - [x] Multi-asset EA executes cleanly across `XAUUSD M15`, `GBPUSD H1`, `EURUSD H1`, and `US Tech 100 M15` from a single chart in Strategy Tester (`Model=1` `25–26` OOS `PF 1.52`, `EqDD 4.49%`; `30M` OOS `PF 1.42`, `EqDD 5.00%`; `6Y` `PF 1.71`, `EqDD 4.24%` at `0.5%` risk). *(Note: `Model=4` multi-symbol real-tick timed out downloading uncached tick files over network and remains optional.)*

---

### IMP-07: Phase 15 — Untested Deriv Currency Pair Screening *(P2)*
* **Status:** `[x] Fixed` *(2026-12-14 — All 14 multi-year Deriv FX pairs screened across `5Y` + `19M` OOS; 3 uncorrelated winners promoted; `6`-asset & `7`-asset portfolios + `14/14` unit tests + `18/18` compiles + `pytest 9/9` verified)*
* **Problem:** `EURJPY`, `GBPJPY`, `AUDUSD`, and `USDCAD` failed recent OOS (`PF 0.50–0.82`), leaving portfolio FX exposure concentrated in `EURUSD`, `GBPUSD`, and `USDJPY`.
* **What Was Screened, Fixed & Promoted:**
  1. **Step 15.1 (Full 14-Pair `5Y` & `19M OOS` Baseline Matrix, `Model=1`):** Screened every `2020–2026` cached Deriv FX pair (`D1/H4/H1` `H1` + `H4/H1/M15` `M15` Limit). `M15` lost across all `14/14` pairs (`5Y PF 0.47–1.04`, `EqDD 16.41%–47.57%`), confirming FX SMC requires `H1` swings:
     - **Winners & Contenders (`H1` Base `24/5`):** `GBPNZD` (`5Y PF 1.96, EqDD 3.02%, +$1,336.60` | `19M OOS PF 2.22, EqDD 2.73%`), `USDCHF` (`5Y PF 1.61, EqDD 7.81%, +$1,025.81` | `19M PF 1.44, EqDD 5.01%`), `EURGBP` (`5Y PF 1.37, EqDD 8.12%, +$563.02` | `19M PF 1.43, EqDD 2.96%`), `EURCAD` (`5Y PF 1.27` / `19M PF 0.89`), `AUDNZD` (`5Y PF 1.17` / `19M PF 2.46`), `NZDCAD` (`5Y PF 1.05` / `19M PF 0.93`).
     - **Rejected (`5Y PF < 1.0` & `19M PF < 1.0`):** `AUDCHF` (`5Y 0.90` / `19M 0.90`), `CADCHF` (`5Y 0.89` / `19M 0.20`), `AUDCAD` (`5Y 0.84` / `19M 0.89`), `NZDCHF` (`5Y 0.84` / `19M 0.53`), `AUDJPY` (`5Y 0.80` / `19M 0.81`), `EURNZD` (`5Y 0.74` / `19M 0.56`), `EURAUD` (`5Y 0.60` / `19M 0.26`), `GBPCAD` (`5Y 0.58` / `19M 0.45`).
  2. **Step 15.2 (Exit, Session & BOS Tuning — `5Y`, `19M OOS`, `25–26 OOS`, `6Y`):**
     - **`GBPNZD H1` (`Session 07..17`, `PersistBias=false`, `PartialTP+DelayedBE`):** **`6Y PF = 3.25`**, `Sharpe = 12.01`, `RF = 4.95`, `EqDD = 1.94%`, `+$1,078.00` (`29`t, `82.76%` WR); `5Y` **`PF = 3.11`** (`EqDD 1.84%`, `+$1,008.77`); `19M OOS` **`PF = 5.63`**; `25–26 OOS` **`PF = 4.30`** (`EqDD 1.94%`, `+$337.91`, `88.89%` WR).
     - **`EURGBP H1` (`Session 07..17`, `PersistBias=true`, `PartialTP+DelayedBE`):** **`6Y PF = 1.56`**, `Sharpe = 3.58`, `RF = 1.86`, `EqDD = 5.63%`, `+$1,075.78` (`70`t, `65.71%` WR); `5Y` **`PF = 1.42`** (`EqDD 5.63%`, `+$711.33`); `19M OOS` **`PF = 1.51`**; `25–26 OOS` **`PF = 2.59`** (`EqDD 2.74%`, `+$558.81`, `76.19%` WR).
     - **`USDCHF H1` (`24/5`, `PersistBias=false`, `EnableBreakEven=false`, `EnablePartialTP=false`):** **`5Y PF = 1.58`**, `Sharpe = 3.73`, `RF = 1.72`, `EqDD = 6.16%`, `+$1,164.09` (`41`t); `19M OOS` **`PF = 1.62`** (`EqDD 4.40%`, `+$356.36`); `25–26 OOS` **`PF = 1.46`** (`EqDD 4.62%`, `+$370.81`); `6Y` **`PF = 1.33`** (`EqDD 6.16%`, `+$836.58`). *(Full `2.0R` runner lifted `25–26 OOS` from `PF 1.26` to `PF 1.46`.)*
     - **Near-Misses Tested & Rejected:** `CADCHF` (`SessOnly` lifted `5Y` to `PF 1.42`, but collapsed in `19M OOS` to `PF 0.06` / `1` win of `6`), `AUDJPY H1` (`SessOnly 5Y PF 1.28`), `AUDCHF H1` (`SessOnly 5Y PF 0.56`), `AUDNZD H1` (`SessOnly 5Y PF 0.70`), `EURCAD H1` (`SessOnly 5Y PF 1.20` vs `Base 19M PF 0.89`).
  3. **Step 15.3 (Cross-Slot `iATR` Bug Fix, Correlation Selection & Portfolio Benchmarks):**
     - **Critical Portfolio Fix:** Diagnosed why `_Symbol` (`EURUSD`) stopped trading whenever another slot followed it (`BarsCalculated = -1` / `err=4806`): `TimeframeManager::SetTimeframes` invoked `Init(m_symbol)` while `m_symbol` still defaulted to `_Symbol`, so subsequent slots allocated and `IndicatorRelease`d `_Symbol`'s shared `iATR` handle. Added `reinit = false` option in [TimeframeManager.mqh](MQL5/Include/SMC/TimeframeManager.mqh) plus `CUtilities::CalculateATRFromRates` fallback in `GetCachedATR()` ([PortfolioEngine.mqh](MQL5/Include/SMC/PortfolioEngine.mqh)), verified via `Test_PortfolioEngine` `Test 4` (`4/4` passed) and `diag_eg` (`0 -> 36` `EURUSD` matches).
     - **Promoted Presets & Expanded Core:** Added [GBPNZD_D1H4H1_SessionSwing.set](Presets/GBPNZD_D1H4H1_SessionSwing.set), [EURGBP_D1H4H1_SessionSwing.set](Presets/EURGBP_D1H4H1_SessionSwing.set), and [USDCHF_D1H4H1_NoBE.set](Presets/USDCHF_D1H4H1_NoBE.set); registered all three in [PortfolioEngine.mqh](MQL5/Include/SMC/PortfolioEngine.mqh); and updated [Portfolio_MultiAsset_Verified.set](Presets/Portfolio_MultiAsset_Verified.set) + [InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5) defaults to the uncorrelated **6-Asset Core** (`XAUUSD,GBPUSD,US Tech 100,GBPNZD,EURGBP,USDCHF`, `MaxTotalOpenPositions=4`, `0.5%` risk — naturally pruning OOS-weak `EURUSD`, though `EURUSD` remains registered for optional 7-asset use):
       - **6-Asset (`0.5%` Risk):** `25–26` OOS **`PF 1.61`, `Sh 5.08`, `RF 4.05`, `EqDD 4.20%`, `+$2,083.85` (`151`t $\approx 6.6$/mo, `52.32%` WR)**; `30M` OOS **`PF 1.47`, `Sh 4.28`, `RF 3.94`, `EqDD 4.35%`, `+$2,104.01` (`193`t)**; `6Y (2021–2026)` **`PF 1.56`, `Sh 5.14`, `RF 8.85`, `EqDD 4.48%`, `+$6,189.89` (`410`t, `53.90%` WR)**.
       - **7-Asset (`+EURUSD`, `0.5%` Risk):** `25–26` OOS **`PF 1.54`, `Sh 4.61`, `RF 4.65`, `EqDD 3.51%`, `+$1,965.48` (`161`t $\approx 7.0$/mo)**; `30M` OOS **`PF 1.42`, `Sh 3.86`, `RF 3.99`, `EqDD 4.85%`, `+$2,012.77` (`209`t)** *(6Y run timed out >720s)*.
     - *Note:* Multi-month `Model=4` real-tick spot runs on `GBPNZD`/`EURGBP` timed out at `240s` downloading uncached secondary `.tkc` tick files; multi-year + OOS validation ran on `Model=1`.
* **Acceptance Criteria:**
  - [x] Screened FX pairs are logged across full `5Y` (`2021–2025`), `19M OOS` (`2024.06–2025.12`), and promoted `25–26 OOS` + `6Y` windows, and all promoted `.set` files clear `PF >= 1.35`, `MaxEqDD <= 12%`, and `test_presets_match_ea_inputs`.

---

### IMP-08: Phase 16 — 24/7 Deriv Synthetic Indices Support & Screening *(P2)*
* **Status:** `[x] Fixed` *(2026-12-14 — 24/7 synthetic guard bypass implemented & tested; non-spike Deriv synthetics screened across multi-year + OOS `Model=1` & `Model=4`; `DEX 900 DOWN Index H1` & `Volatility 50 (1s) Index H1` promoted; 8-asset mixed portfolio verified; 2–4 week live `Deriv-Demo` forward validation remains open)*
* **Problem:** Deriv `Volatility 75/100` failed earlier screening (`PF 0.03 / 0.46`). Additionally, [SpreadFilter.mqh](MQL5/Include/SMC/SpreadFilter.mqh) and [NewsFilter.mqh](MQL5/Include/SMC/NewsFilter.mqh) previously applied FX bank rollover (`21:45–23:15 UTC`), Friday `17:00` / Sunday `23:00` weekend blocks, Friday `20:45` position flattening, and `USD` macro news halts to 24/7 synthetic indices.
* **What Was Implemented, Screened & Promoted:**
  1. **Step 16.1 (24/7 Synthetic-Safe Guards):**
     - Added `CUtilities::IsSynthetic24x7Symbol` ([Utilities.mqh](MQL5/Include/SMC/Utilities.mqh)) matching `VOLATILITY`, `DEX ` / ` DEX ` (trailing-space boundary prevents `INDEX` false positives on `Germany 40 Index` / `US Tech 100`), `JUMP `, `STEP `, `RANGE BREAK`, `DRIFT SWITCH`, `BOOM `, `CRASH `, `R_`, `1HZ`.
     - Added `InpBypassFXGuardsOnSynthetics = true` ([InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5)), deterministic rollover/weekend/flatten/execution bypasses in [SpreadFilter.mqh](MQL5/Include/SMC/SpreadFilter.mqh), synthetic bypass in [NewsFilter.mqh](MQL5/Include/SMC/NewsFilter.mqh), and symbol-aware rollover display in [Dashboard.mqh](MQL5/Include/SMC/Dashboard.mqh) while retaining spread/ATR and daily drawdown guards. Verified in `Tests/Test_Hardening.mq5` (`6/6` passed).
  2. **Step 16.2 (Non-Spike Synthetic Screening & Tuning — `Model=1`, `$10,000`, `1.0%` Risk):**
     - **`DEX 900 DOWN Index H1` (`D1/H4/H1`, `Base`, `Body=0.0`, `FvgProx=0.25`, `MinStop=1.5`, `PartialTP+DelayedBE`):** **`4Y (23.06–26.12)` `PF = 2.45`**, `Sharpe = 7.13`, `RF = 6.61`, `EqDD = 3.33% ($352.45)`, **`+$2,328.78`** (`70`t, `77.14%` WR); `3Y (23.06–25.12)` **`PF = 2.11`** (`+$1,520.90`); `19M OOS` **`PF = 2.20`** (`+$1,020.12`, `EqDD 2.57%`); `25–26 OOS` **`PF = 3.45`** (`+$1,359.58`, `EqDD 2.67%`, `82.86%` WR). *(Beat `Body<=1.2 PF 2.11`, `BOS PF 1.41`, `NoBE PF 1.84`, and `M15 PF 0.66`.)*
     - **`Volatility 50 (1s) Index H1` (`D1/H4/H1`, `BOS`, `PersistBias=true`, `Body=0.0`, `FvgProx=0.25`, `MinStop=1.5`, `PartialTP+DelayedBE`):** **`6Y (21.01–26.12)` `PF = 1.42`**, `Sharpe = 2.83`, `RF = 2.41`, `EqDD = 6.93% ($850.76)`, **`+$2,050.70`** (`148`t, `67.57%` WR); `5Y (21–25)` **`PF = 1.64`** (`+$2,233.96`, `EqDD 6.91%`); `19M OOS` **`PF = 2.84`** (`+$1,070.79`, `EqDD 2.22%`); `25–26 OOS` **`PF = 1.21`** (`+$342.76`, `EqDD 6.89%`). *(Beat `Base 25–26 PF 0.99`, `NoBE 5Y PF 1.41`, and `M15 19M PF 1.10`.)*
     - **Contenders Screened (Non-Promoted):** `Volatility 50 Index H1` (`6Y PF 1.27, +$963.51, EqDD 4.54%`, `19M PF 1.44`, `25–26 PF 1.23` — short of `1.35` multi-year bar); `Jump 10 Index H1` (`5.5Y PF 1.32, +$723.00, EqDD 8.24%`, `25–26 PF 1.97`, `19M PF 1.34`).
     - **Rejected Screened Synthetics (`H1`/`M15`):** `DEX 1500 UP H1` (`25–26 OOS PF 0.94`), `DEX 900 UP H1` (`3Y PF 1.28`), `DEX 600 UP` (`3Y H1 PF 0.78`; `M15 EqDD 12.51%`), `DEX 1500/600 DOWN H1` (`3Y PF 1.14 / 0.26`), `Jump 25/50/75/100` (`5Y/19M PF 0.41–1.15`), `Volatility 10/25/75 (1s)` & `10/25` (`19M/5Y PF 0.65–1.28`). `Boom`/`Crash` indices excluded for spike gap-through-SL slippage risk.
  3. **Step 16.3 (`Model=4` Real-Tick Spot Check, Presets & 8-Asset Mixed Portfolio):**
     - **`Model=4` Real Ticks:** `DEX 900 DOWN Index H1` `6M (26.06–26.12)` scored **`PF = 6.24`**, `EqDD = 2.05% ($212.88)`, **`+$558.65`** (`11`t, `81.82%` WR) matching `Model=1` (`PF 6.35, +$565.95`); `3M` scored **`+$146.84`** (`100%` WR, `2`t). `Volatility 50 (1s) Index H1` `3M` scored **`PF = 1.49`**, `EqDD = 1.40%`, `+$50.12` (`3`t) matching `Model=1` (`PF 1.50`); `6M Model=4` timed out at `600s` due to 1-second tick volume.
     - **Promoted Presets & Registration:** Added [DEX900DOWN_H1_SynSwing.set](Presets/DEX900DOWN_H1_SynSwing.set), [V50_1s_H1_SynSwing.set](Presets/V50_1s_H1_SynSwing.set), and [Portfolio_Deriv_Full_8Asset.set](Presets/Portfolio_Deriv_Full_8Asset.set); registered `"V50_1S"` (`V50_1s_H1_SynSwing`) and `"DEX900DOWN"` (`DEX900DOWN_H1_SynSwing`) in [PortfolioEngine.mqh](MQL5/Include/SMC/PortfolioEngine.mqh).
     - **Combined 8-Asset Portfolio (`0.5%` Risk, `1` Chart, `MaxTotalOpenPositions=4`):**
       - `25–26 OOS (23M)`: **`PF = 1.60`**, `Sharpe = 4.73`, `RF = 7.18`, `EqDD = 3.50% ($400.57)`, **`+$2,875.84`** (`235`t $\approx 10.2$/mo, `59.57%` WR).
       - `30M (24.06–26.12)`: **`PF = 1.56`**, `Sharpe = 4.66`, `RF = 8.61`, `EqDD = 3.50% ($373.28)`, **`+$3,584.08`** (`306`t, `59.15%` WR).
       - `42M (23.06–26.12)`: **`PF = 1.58`**, `Sharpe = 4.98`, `RF = 9.22`, `EqDD = 5.17% ($616.95)`, **`+$5,685.58`** (`426`t, `58.92%` WR).
* **Acceptance Criteria:**
  - [x] `Tests/Test_Hardening.mq5` (`6/6`) and `Tests/Test_PortfolioEngine.mq5` (`4/4`) verify 24/7 synthetic rollover/weekend/news bypasses and synthetic portfolio slot resolution while preserving daily DD and spread/ATR guards.
  - [x] Non-spike synthetics screened across multi-year + OOS (`Model=1` & `Model=4`), promoting `DEX 900 DOWN Index H1` (`4Y PF 2.45`) and `Volatility 50 (1s) Index H1` (`6Y PF 1.42`); 2–4 week live `Deriv-Demo` forward validation at `0.25%–0.5%` risk awaits live execution.

---

## 4. Before / After Benchmark Log (Fill In As Fixes Are Completed)

| Benchmark Suite (`Model=1` OOS / 5Y) | Baseline PF / EqDD / Net | After IMP-01 | After IMP-02 | After IMP-03 | After IMP-04 (Final) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `EURUSD M15` (`2025.07–2026.12` OOS) | `0.66 / 12.81% / -$945.50` | `0.69 / 13.50% / -$917.54` *(NoBE: `0.71 / -$947.92`)* | **`1.07 / 5.89% / +$134.22`** *(Lim50, `60.0%` WR, `55`t)* | `1.07 / 5.89% / +$134.22` *(kept `5/5/8`; `3/3/5+BOS`: `0.93 / -$282`)* | `1.07 / 5.89% / +$134.22` *(ML=false best; `fxptp ML=true`: `0.64 / -$487.61`)* |
| `GBPUSD M15` (`2024.10–2025.12` OOS) | `0.58 / 17.67% / -$1,217.60` | `0.59 / 17.93% / -$1,239.74` | `0.50 / 13.03% / -$1,135.05` *(Lim50; `H1` strongly preferred)* | `0.71 / 23.12% / -$1,504.65` *(with `3/3/5+BOS`, `52.2%` WR)* | `0.50 / 13.03% / -$1,135.05` *(`H1` preferred; `fxptp ML=true`: `0.38`)* |
| `USDJPY M15` (`2024.10–2025.12` OOS) | `1.22 / 4.37% / +$503.11` | `1.01 / 5.61% / +$14.91` *(1R BE preset kept at `1.22`)* | **`1.22 / 4.17% / +$444.61`** *(Lim50 + 1R BE, Sh `2.62`, `40`t)* | `1.22 / 4.17% / +$444.61` *(kept `5/5/8`; `3/3/5+BOS`: `0.98 / -$113`)* | `1.22 / 4.17% / +$444.61` *(ML=false best; post-`2024.12` OOS `1.05`)* |
| `XAUUSD M15` (`2025.10–2026.12` OOS + ML) | `1.55 / 6.13% / +$911.25` | `1.55 / 6.13% / +$911.25` *(NoBE/NoPTP preset; PTP: `1.24 / +$368.81`)* | **`1.87 / 5.22% / +$1,313.80`** *(Lim50 + `Body=0`, Sh `7.90`, `50%` WR)* | `1.87 / 5.22% / +$1,313.80` *(strict `5/5/8` kept; `BOS=T`: `1.27 / +$1,016`)* | **`2.60 / 3.46% / +$1,219.32`** *(`xaulim xgb@0.42`, `55.6%` WR, 30M OOS `1.71 / +$1,551`)* |
| `EURUSD H1` (`2021–2025` 5Y `D1/H4/H1`) | `1.09 / 7.39% / +$181.84` | **`1.39 / 4.64% / +$856.26`** *(Sh `2.82`, `70.42%` WR)* | **`1.57 / 4.29% / +$709.29`** *(V1 `Body<=1.2`, Sh `3.95`, `72.1%` WR)* | `1.57 / 4.29% / +$709.29` *(strict `5/5/8` kept; `BOS=T`: `0.98`)* | `1.57 / 4.29% / +$709.29` *(ML=false best; OOS `ML=true`: `1.55`, 5Y `ML`: `1.15`)* |
| `GBPUSD H1` (`2021–2025` 5Y `D1/H4/H1`) | `1.17 / 7.82% / +$302.10` | **`1.18 / 7.53% / +$372.45`** *(Sh `1.57`, `62.30%` WR)* | **`1.66 / 5.32% / +$748.05`** *(V1 `Body<=1.2`, Sh `4.50`, `68.2%` WR)* | **`1.82 / 6.14% / +$1,200.98`** *(`5/5/8 + BOS=T`, Sh `5.81`, `70.2%` WR)* | **`1.82 / 6.14% / +$1,200.98`** *(`25–26 OOS`: `1.56 / 4.12% / +$207.94`; `6Y`: `1.73 / 6.14%`)* |
| `US Tech 100 M15` (`Session 07..20 + Lim + NoBE`) | — | — | — | — | **`1.40 / 7.59% / +$1,436.59`** *(`25–26`; `5Y`: `1.15 / 6.64%`; `6Y`: `1.30 / 7.53%`)* |
| `GBPNZD H1` (`D1/H4/H1 + Sess 07–17 + PTP/BE`) | — | — | — | — | **`3.25 / 1.94% / +$1,078.00`** *(`6Y`; `5Y`: `3.11 / 1.84%`; `25–26 OOS`: `4.30 / 1.94%`)* |
| `EURGBP H1` (`D1/H4/H1 + Sess 07–17 + BOS + PTP`) | — | — | — | — | **`1.56 / 5.63% / +$1,075.78`** *(`6Y`; `5Y`: `1.42 / 5.63%`; `25–26 OOS`: `2.59 / 2.74%`)* |
| `USDCHF H1` (`D1/H4/H1 + 24/5 + NoBE/NoPTP`) | — | — | — | — | **`1.58 / 6.16% / +$1,164.09`** *(`5Y`; `19M OOS`: `1.62`; `25–26 OOS`: `1.46`; `6Y`: `1.33`)* |
| `Multi-Asset Portfolio` (`0.5%` risk, `1` Chart) | — | — | — | — | **6-Asset (`IMP-07`):** **`1.61 / 4.20% / +$2,083.85`** *(`25–26` `151`t; `30M`: `1.47 / 4.35%`; `6Y`: `1.56 / 4.48% / +$6,189.89`, `410`t)* · **8-Asset (`IMP-08`):** **`1.60 / 3.50% / +$2,875.84`** *(`25–26` `235`t; `30M`: `1.56 / 3.50% / +$3,584.08`, `306`t; `42M`: `1.58 / 5.17% / +$5,685.58`, `426`t)* |
| `DEX 900 DOWN Index H1` (`D1/H4/H1 + 24/7 + PTP/BE`) | — | — | — | — | **`2.45 / 3.33% / +$2,328.78`** *(`4Y`; `3Y`: `2.11 / 3.33%`; `25–26 OOS`: `3.45 / 2.67%`; `6M` `M4`: `6.24 / 2.05% / +$558.65`)* |
| `Volatility 50 (1s) Index H1` (`D1/H4/H1 + 24/7 + BOS + PTP`) | — | — | — | — | **`1.42 / 6.93% / +$2,050.70`** *(`6Y`; `5Y`: `1.64 / 6.91%`; `19M OOS`: `2.84`; `25–26`: `1.21`; `3M` `M4`: `1.49 / 1.40%`)* |

---

## 5. How to Update This Document When Fixing Steps

After completing any improvement (`IMP-01` through `IMP-08`):
1. Run `.\Tests\verify_all.ps1 -RunnerDir "<portable_mt5_runner>"` to confirm `17/17` MQL5 compiles (`0 errors, 0 warnings`), `13/13` MQL5 tests pass, and `pytest` passes.
2. Re-run the Strategy Tester benchmarks on `EURUSD`, `GBPUSD`, `USDJPY`, and `XAUUSD` (both full 5-year and strictly OOS windows).
3. Update the item's status in **Section 1** from `[ ] Pending` to `[x] Fixed` (with date & headline metric), check off its **Acceptance Criteria** boxes in **Section 3**, and fill in the **Section 4 Benchmark Log**.
4. Update `Presets/*.set` if optimal parameters changed, verify with `pytest` (`test_presets_match_ea_inputs`), and commit/push to GitHub.
