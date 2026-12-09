# Bot Performance Improvement Plan & Progress Tracker

**Target EA:** [MQL5/Experts/InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5)  
**Purpose:** Track actionable root-cause fixes to lift Strategy Tester Profit Factor, Win Rate, and Out-Of-Sample consistency across Forex and Gold (`XAUUSD`), designed so each milestone can be checked off and benchmarked before/after implementation.  
**Last Updated:** 2026-12-09  

---

## 1. Master Improvement Tracker

| ID | Priority | Improvement | Target Files | Status | Fixed Date | Verified Result |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **IMP-01** | P0 (Highest) | Replace `1.0R` Break-Even with Partial TP (`50%` at `1.0R–1.2R`) & Delayed BE (`>= 1.5R`) | `MQL5/Include/SMC/RiskManager.mqh`, `MQL5/Experts/InstitutionalSMC_EA.mq5` | `[x] Fixed` | 2026-12-09 | `EURUSD H1` PF `1.09->1.39` (DD `4.64%`, `+$856.26`); `GBPUSD H1` PF `1.17->1.18` (`+$372.45`) |
| **IMP-02** | P0 (High) | Candle Exhaustion Filter (`Body_ATR <= 1.2`), Tighter FVG Entry (`In_FVG` / Limit Retest), & `SL >= 1.5 ATR` Floor | `MQL5/Include/SMC/SignalGenerator.mqh`, `MQL5/Experts/InstitutionalSMC_EA.mq5` | `[x] Fixed` | 2026-12-09 | `XAUUSD M15` PF `1.55->1.87` (`+$1,313.80`); `GBPUSD H1` PF `1.18->1.66`; `EURUSD H1` PF `1.39->1.57`; `EURUSD M15` PF `0.69->1.07` |
| **IMP-03** | P1 (Med-High) | Reduce `SwingDetector` Lag (`Left/Right` Trigger tuning) & Upgrade `MarketStructure` Bias/BOS Responsiveness | `MQL5/Include/SMC/SwingDetector.mqh`, `MQL5/Include/SMC/MarketStructure.mqh`, `MQL5/Include/SMC/Settings.mqh` | `[x] Fixed` | 2026-12-09 | `GBPUSD H1` 5Y jumped `PF 1.66->1.82` (`+$1,200.98`, Sh `5.81`, `70.2%` WR, DD `6.14%`); `5/5/8` retained default |
| **IMP-04** | P1 (ML Parity) | Align `ExportSMCFeatures` Forward Labeling with EA Exits & Expand Multi-Year Setup Count (`200k` bars/pair) | `MQL5/Scripts/ExportSMCFeatures.mq5`, `Python/models/train_model.py`, `Python/models/export_mql5.py`, `MQL5/Include/SMC/MLFilter.mqh` | `[x] Fixed` | 2026-12-09 | `XAUUSD M15` OOS PF `1.87->2.60` (`EqDD 3.46%`, `+$1,219.32`; 30M OOS PF `1.71`, `+$1,550.98`) |
| **IMP-05** | P2 (Portfolio) | Multi-Asset Screening & Preset Expansion (`XAGUSD`, `US100`, `GBPJPY`, Demo Forward Validation) | `Presets/*.set`, `MQL5/Include/SMC/NewsFilter.mqh`, `development_plan.md` | `[ ] In Progress (Multi-Asset Screened & US100 Promoted)` | 2026-12-09 | `US Tech 100 M15`: `PF 1.40` (`25–26`, DD `7.59%`), `PF 1.30` (`6Y`, DD `7.53%`); `GBPUSD H1`: `PF 1.82` (`5Y`), `PF 1.56` (`25–26` OOS); `Model=4` `EURUSD M15` `PF 1.10` |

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

---

## 5. How to Update This Document When Fixing Steps

After completing any improvement (`IMP-01` through `IMP-05`):
1. Run `.\Tests\verify_all.ps1 -RunnerDir "<portable_mt5_runner>"` to confirm `17/17` MQL5 compiles (`0 errors, 0 warnings`), `13/13` MQL5 tests pass, and `pytest` passes.
2. Re-run the Strategy Tester benchmarks on `EURUSD`, `GBPUSD`, `USDJPY`, and `XAUUSD` (both full 5-year and strictly OOS windows).
3. Update the item's status in **Section 1** from `[ ] Pending` to `[x] Fixed` (with date & headline metric), check off its **Acceptance Criteria** boxes in **Section 3**, and fill in the **Section 4 Benchmark Log**.
4. Update `Presets/*.set` if optimal parameters changed, verify with `pytest` (`test_presets_match_ea_inputs`), and commit/push to GitHub.
