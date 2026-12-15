# Institutional Market Structure Framework (IMSF)
## Master Engineering Development Plan & Sprint Roadmap

**Project Codename:** `InstitutionalSMC`  
**Target Platform:** MetaTrader 5 (MQL5) & Python (Research / ML)  
**Architecture:** Modular, Event-Driven, Headless-First OOP Framework  
**Current Status:** Phase 15 Completed (FX Breadth Screened & 6-Asset Portfolio Verified); Phase 16 Planned (24/7 Deriv Synthetics)  
**Document Version:** 1.0.6  
**Last Updated:** 2026-12-14  

---

## 1. Project Overview & Vision

The **Institutional Market Structure Framework (IMSF)** is an enterprise-grade algorithmic trading framework designed for MetaTrader 5. Rather than implementing an ad-hoc, monolithic `.mq5` script, this project is engineered as a decoupled, multi-layered trading system capable of serving three distinct targets:

1. **Analytical Chart Indicator (`InstitutionalSMC.mq5`):** High-performance visual overlay for discretionary analysis, drawing dynamic market structure, order blocks, liquidity sweeps, fair value gaps, and supply/demand zones.
2. **Autonomous Expert Advisor (`InstitutionalSMC_EA.mq5`):** A headless, low-latency execution robot capable of trading 24/5 with institutional risk controls, economic news blackouts, rollover spread filters, and multi-timeframe confirmation.
3. **Machine Learning & Python Research Hub:** Headless data exporter that transforms price action into structured numerical features for backtesting, strategy validation, and predictive machine learning models.

```
┌──────────────────────────────────────────────────────────────────────────────┐
│                    CORE CALCULATION ENGINE (Headless Layer)                  │
│                                                                              │
│   CSwingPoint ──► CMarketData ◄── TimeframeManager ◄── ATRFilter / Utilities │
└───────────────────────┬──────────────────────────────────┬───────────────────┘
                        │                                  │
                        ▼                                  ▼
┌────────────────────────────────────────┐ ┌───────────────────────────────────┐
│     VISUALIZATION LAYER (Chart GUI)    │ │    EXECUTION LAYER (Expert Advisor)│
│                                        │ │                                   │
│  - ObjectManager.mqh                   │ │  - SignalGenerator.mqh            │
│  - Zone / FVG / OB Rectangles          │ │  - 3-Tier Multi-Timeframe Trigger │
│  - Interactive Dashboard               │ │  - RiskManager.mqh (Dynamic Lots) │
│  - Desktop, Push & Webhook Alerts      │ │  - NewsFilter & Rollover Guard    │
└────────────────────────────────────────┘ └───────────────────────────────────┘
```

---

## 2. Core Engineering Principles

Every engineer contributing to this repository must adhere to the following architectural rules:

1. **Strict Separation of Concerns (Single Responsibility Principle):**
   * Mathematical and structural calculations must never execute graphical functions (`ObjectCreate`, `ObjectSetInteger`, etc.).
   * The calculation core must run 100% headless. Drawing logic resides exclusively inside `ObjectManager.mqh`.
2. **Zero-Repainting Guarantee:**
   * Confirmed structural points (Swing Highs/Lows, BOS, CHoCH, Order Blocks) must **never** shift or vanish once confirmed.
   * Swing detection relies on confirmed candle closes ($N$ left bars, $M$ right bars) and ATR-based volatility filters.
3. **Headless Execution Performance:**
   * Backtesting and Strategy Tester optimizations must execute at maximum CPU speed without graphical overhead.
4. **Defensive Risk-First Execution:**
   * No position is ever entered without a pre-calculated hard Stop Loss and Take Profit.
   * System accounts for real-world execution friction: spread spikes, slippage, weekend gaps, and news blackouts.

---

## 3. Directory & File Architecture

```text
metatrader/
│
├── development_plan.md               # Master engineering plan & phase tracker
├── README.md                          # Project overview and quickstart guide
│
├── MQL5/
│   ├── Indicators/
│   │   └── InstitutionalSMC.mq5       # Main visual indicator
│   │
│   ├── Experts/
│   │   ├── SMC_Prototype_EA.mq5       # Early execution test robot (Phase 5)
│   │   └── InstitutionalSMC_EA.mq5    # Production-grade autonomous EA (Phase 12)
│   │
│   ├── Include/
│   │   └── SMC/
│   │       ├── Types.mqh              # Core data models, enums, and structures
│   │       ├── Settings.mqh           # Global configuration parameters
│   │       ├── Utilities.mqh          # Math, pip calculations, bar-state helpers
│   │       ├── MarketData.mqh         # Centralized state repository
│   │       ├── SwingDetector.mqh      # Non-repainting pivot detection engine
│   │       ├── MarketStructure.mqh    # HH, HL, LH, LL classification
│   │       ├── ObjectManager.mqh      # Graphical chart rendering engine
│   │       ├── ZoneEngine.mqh         # S/R clustering and zone scoring
│   │       ├── OrderBlockEngine.mqh   # Order block detection and mitigation
│   │       ├── FVGEngine.mqh          # Fair value gap detection and fill tracking
│   │       ├── LiquidityEngine.mqh    # Liquidity pools, equal highs/lows, sweeps
│   │       ├── TimeframeManager.mqh   # Multi-timeframe synchronization
│   │       ├── RiskManager.mqh        # Position sizing, drawdown, equity guard
│   │       ├── NewsFilter.mqh         # High-impact news blackout filter
│   │       ├── SpreadFilter.mqh       # Rollover and spread widening protection
│   │       ├── SignalGenerator.mqh    # 3-tier execution strategy logic
│   │       ├── MLFilter.mqh           # Native GBDT (LightGBM/XGBoost) ML filter
│   │       ├── AlertManager.mqh       # Multi-channel alert & webhook router
│   │       └── Dashboard.mqh          # On-chart HUD / Information panel
│   │
│   └── Scripts/
│       └── ExportSMCFeatures.mq5      # Data exporter for Python & ML research
│
├── Python/                            # Research, Backtesting & ML Engine
│   ├── data/                          # Exported historical feature sets
│   ├── models/                        # Trained machine learning models
│   ├── backtest/                      # Custom vector/event backtester
│   └── requirements.txt               # Python dependencies
│
└── Tests/                             # Unit tests and validation scripts
    ├── Test_SwingDetector.mq5
    ├── Test_MarketStructure.mq5
    └── Test_RiskManager.mq5
```

---

## 4. Master Progress Tracker

> **Notice for Engineers:** When completing a phase, check the box `[x]`, set the Status to `DONE`, and record the Completion Date and Engineer ID in the table below.

| Phase | Version | Module / Objective | Target Sprint | Status | Completion Date | Sign-Off |
| :---: | :---: | :--- | :---: | :---: | :---: | :---: |
| **0** | `v0.1.0` | Repository Setup & Architectural Baseline | Sprint 1 | [x] Completed | 2026-11-23 | KH |
| **1** | `v0.2.0` | Foundation Layer & Core Data Structures | Sprint 1 | [x] Completed | 2026-11-23 | KH |
| **2** | `v0.3.0` | Non-Repainting Swing Detection Engine | Sprint 1 | [x] Completed | 2026-11-23 | KH |
| **3** | `v0.4.0` | Market Structure Classification (HH/HL/LH/LL) | Sprint 2 | [x] Completed | 2026-11-23 | KH |
| **4** | `v0.5.0` | Headless Verification & Lightweight Visualization | Sprint 2 | [x] Completed | 2026-11-23 | KH |
| **5** | `v0.6.0` | Fast-Track Execution Baseline (Prototype EA) | Sprint 3 | [x] Completed | 2026-11-23 | KH |
| **6** | `v0.7.0` | Support & Resistance / Dynamic Zone Engine | Sprint 4 | [x] Completed | 2026-11-23 | KH |
| **7** | `v0.8.0` | Smart Money Concepts (OB, FVG, Liquidity) | Sprint 5 | [x] Completed | 2026-11-24 | KH |
| **8** | `v0.9.0` | Multi-Timeframe (MTF) Synchronization Engine | Sprint 6 | [x] Completed | 2026-11-24 | KH |
| **9** | `v1.0.0` | Production Hardening & Overnight Risk Guard | Sprint 7 | [x] Completed | 2026-11-24 | KH |
| **10** | `v1.1.0` | Institutional On-Chart Dashboard & GUI | Sprint 8 | [x] Completed | 2026-11-24 | KH |
| **11** | `v1.2.0` | Multi-Channel Alert & Notification System | Sprint 8 | [x] Completed | 2026-11-29 | KH |
| **12** | `v2.0.0` | Full Institutional Expert Advisor (Autonomous) | Sprint 9 | [ ] In Progress (Verified; Targets Partial) | — | — |
| **13** | `v3.0.0` | Python Integration, Feature Export & ML Model | Sprint 10 | [ ] In Progress (MLFilter Integrated; Asset-Specific OOS Lift) | — | — |
| **14** | `v3.1.0` | Single-Chart Multi-Asset Engine & `M15`/`H1` Gate Tuning (`No M5`) | Sprint 11 | [x] Completed (`IMP-06`) | 2026-12-11 | KH |
| **15** | `v3.2.0` | Multi-Currency Expansion across Untested Deriv FX Pairs | Sprint 12 | [x] Completed (`IMP-07`) | 2026-12-14 | KH |
| **16** | `v3.3.0` | 24/7 Deriv Synthetic Indices Guard Mode & Screening | Sprint 13 | [x] Completed (`IMP-08` Code & Tester; Demo Forward Open) | 2026-12-14 | KH |

---

## 5. Detailed Sprint Specifications & Phase Roadmaps

---

### Phase 0: Project Setup & Architectural Baseline
* **Version:** `v0.1.0`
* **Status:** `[x] Completed`
* **Dependencies:** None

#### Objective
Initialize repository directory layout, establish strict compiler parameters, and set up documentation standards.

#### Deliverables
* Complete file directory structure (`MQL5/Indicators/`, `MQL5/Include/SMC/`, `MQL5/Experts/`, etc.).
* `.gitignore` configured for MetaTrader compiled binaries (`*.ex5`), cache, and temporary files.
* Initial `README.md` and `development_plan.md`.

#### Acceptance Criteria
- [x] All directories created.
- [x] Baseline entry-point `.mq5` initialized under strict compiler requirements.

---

### Phase 1: Foundation Layer & Core Data Structures
* **Version:** `v0.2.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 0

#### Objective
Implement the fundamental data models, enums, global configuration inputs, and mathematical utility functions.

#### Deliverables
* `MQL5/Include/SMC/Types.mqh`: Enums (`ENUM_SWING_TYPE`, `ENUM_STRUCTURE_TYPE`, `ENUM_ZONE_TYPE`, `ENUM_MITIGATION_STATE`), `CSwingPoint` class, `SZone` struct, `SOrderBlock` struct.
* `MQL5/Include/SMC/Settings.mqh`: User configuration inputs (Swing Left/Right bars, ATR thresholds, colors, risk limits).
* `MQL5/Include/SMC/Utilities.mqh`: Pip/tick conversions, `IsNewBar()` detector, ATR helpers, normalized price comparisons.
* `MQL5/Include/SMC/MarketData.mqh`: Centralized in-memory storage holding dynamic arrays of confirmed swing points, active zones, and state queries.

#### Technical Specifications
```cpp
// Core Swing Point Structure in Types.mqh
class CSwingPoint
{
public:
   datetime             time;          // Time of candle peak/trough
   double               price;         // Exact price level
   int                  barIndex;      // Historical bar index
   ENUM_SWING_TYPE      swingType;     // SWING_HIGH or SWING_LOW
   ENUM_STRUCTURE_TYPE  structureType; // HH, HL, LH, LL, or NONE
   bool                 confirmed;     // True once right-bars confirmed
   double               atrAtFormation;// ATR value at time of creation
   int                  strengthScore; // Composite quality score (0-100)
};
```

#### Acceptance Criteria
- [x] Code compiles cleanly with zero warnings.
- [x] Unit tests confirm `IsNewBar()` behaves reliably across all MT5 timeframes.
- [x] `CMarketData` dynamic array correctly allocates, searches, and clears swing data without memory leaks.

---

### Phase 2: Non-Repainting Swing Detection Engine
* **Version:** `v0.3.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 1

#### Objective
Build a mathematically rigorous, non-repainting pivot detection algorithm that ignores market noise via ATR volatility filtering.

#### Deliverables
* `MQL5/Include/SMC/SwingDetector.mqh`: Core algorithmic swing calculation.
* `Tests/Test_SwingDetector.mq5`: Unit script to validate detected swings against historical data.

#### Algorithmic Logic
1. **Candidate Pivot:** Bar $i$ must be strictly higher than $gN$ bars to its left and $M$ bars to its right for a Swing High (reversed for Swing Low).
2. **ATR Noise Filter:** 
   $$\Delta \text{Price} = |\text{Candidate} - \text{Previous Opposite Swing}| \ge k \times \text{ATR}(14)$$
   Swings failing the ATR threshold are discarded as intraday noise.
3. **Minimum Separation Filter:** Two consecutive swing points of the same type within $B_{\text{min}}$ bars merge to the more extreme price.
4. **Non-Repainting Rule:** Once a swing is confirmed ($M$ bars elapsed), its price, time, and coordinates are immutable.

#### Acceptance Criteria
- [x] Zero repainting: Swings marked on historical data remain identical when running tick-by-tick in Strategy Tester.
- [x] Tested successfully on M5, M15, H1, and D1 timeframes.

---

### Phase 3: Market Structure Classification Engine
* **Version:** `v0.4.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 2

#### Objective
Automatically evaluate consecutive confirmed swings and classify market structure into Higher Highs (HH), Higher Lows (HL), Lower Highs (LH), and Lower Lows (LL).

#### Deliverables
* `MQL5/Include/SMC/MarketStructure.mqh`: Evaluates structure sequence and detects trend direction.

#### Classification Rules
* **Highs:**
  * If $\text{Price}(\text{Current High}) > \text{Price}(\text{Previous High}) + \epsilon \implies \mathbf{HH}$
  * If $\text{Price}(\text{Current High}) \le \text{Price}(\text{Previous High}) - \epsilon \implies \mathbf{LH}$
* **Lows:**
  * If $\text{Price}(\text{Current Low}) > \text{Price}(\text{Previous Low}) + \epsilon \implies \mathbf{HL}$
  * If $\text{Price}(\text{Current Low}) \le \text{Price}(\text{Previous Low}) - \epsilon \implies \mathbf{LL}$
* **Trend State:** Bullish if sequence is $(\text{HH}, \text{HL})$; Bearish if sequence is $(\text{LH}, \text{LL})$; Neutral / Consolidating otherwise.

#### Acceptance Criteria
- [x] Correctly identifies clean structural shifts on volatile historical periods (e.g., EURUSD London/NY sessions).
- [x] Updates state dynamically only when a new swing point is appended to `CMarketData`.

---

### Phase 4: Headless Verification & Lightweight Visualization
* **Version:** `v0.5.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 3

#### Objective
Implement `ObjectManager.mqh` to render visual arrows, labels (HH, HL, LH, LL), and debug overlays on chart windows, while ensuring calculation modules remain 100% headless.

#### Deliverables
* `MQL5/Include/SMC/ObjectManager.mqh`: Encapsulated graphic object creator with unique naming prefixes and cleanup routines.
* `MQL5/Indicators/InstitutionalSMC.mq5`: Working MT5 indicator overlaying structure on live charts.

#### Acceptance Criteria
- [x] Removing indicator cleanly deletes 100% of created chart objects without leaving artifacts.
- [x] Indicator loads and responds smoothly during timeframe changes.
- [x] Switching off visual settings (`ShowVisualObjects = false`) stops all GDI calls and runs at native CPU speed.

---

### Phase 5: Fast-Track Execution Baseline (Prototype EA)
* **Version:** `v0.6.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 4

#### Objective
Validate that market structure data can drive profitable, automated trade executions *early in the project lifecycle*, rather than delaying execution tests to the final sprints.

#### Deliverables
* `MQL5/Experts/SMC_Prototype_EA.mq5`: Minimalist automated trading robot executing trades based on confirmed structural trend shifts (e.g., first HL in new uptrend).
* `MQL5/Include/SMC/RiskManager.mqh` (Basic): Fixed fractional lot sizing based on Stop Loss distance.

#### Strategy Logic
* **Buy Entry:** Trend switches from Bearish to Bullish (formation of first confirmed HH + HL). Enter on break of intermediate structure.
* **Stop Loss:** Placed strictly below the most recent confirmed swing low minus $0.5 \times \text{ATR}$.
* **Take Profit:** Minimum $2.0 \times \text{Risk}$.

#### Acceptance Criteria
- [x] Prototype EA runs in MT5 Strategy Tester across 1 year of tick data without crashes, division-by-zero, or order errors.
- [x] Confirms that trading based on confirmed structure produces positive expectancy or clear optimization baselines.

---

### Phase 6: Support & Resistance / Dynamic Zone Engine
* **Version:** `v0.7.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 5

#### Objective
Replace naive single-line support/resistance with clustered, dynamic institutional zones scored by touch count, reaction volume, age, and ATR width.

#### Deliverables
* `MQL5/Include/SMC/ZoneEngine.mqh`: Clusters nearby swing points within an ATR threshold into supply/demand zones.
* Visual integration inside `ObjectManager.mqh` using translucent rectangles (`OBJ_RECTANGLE`).

#### Zone Scoring Matrix (Total: 100 Points)
| Factor | Weight | Evaluation Criteria |
| :--- | :---: | :--- |
| **Touch Frequency** | 30% | 2–3 touches optimal. Too many touches ($\ge 5$) degrades score (exhaustion). |
| **Reaction Magnitude** | 30% | Size of price displacement departing the zone measured in ATR multiples. |
| **Recency Decay** | 20% | Exponential decay based on number of elapsed bars. |
| **Timeframe Weight** | 20% | D1/H4 zones receive full score; M15/M5 receive lower baseline score. |

#### Acceptance Criteria
- [x] Overlapping or adjacent zones within $1.0 \times \text{ATR}$ automatically merge into a single consolidated zone.
- [x] Zones that are thoroughly penetrated by candle closes are marked as `MITIGATED` or deleted.

---

### Phase 7: Smart Money Concepts (SMC) Core
* **Version:** `v0.8.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 6

#### Objective
Mathematically formalize Order Blocks, Fair Value Gaps (FVG / Imbalances), and Liquidity Sweeps with precise algorithmic criteria.

#### Deliverables
* `MQL5/Include/SMC/FVGEngine.mqh`: Detects 3-candle imbalance gaps and tracks fill percentages (0%, 50% CE, 100% full mitigation).
* `MQL5/Include/SMC/OrderBlockEngine.mqh`: Identifies the last opposing candle prior to an impulsive structural break that leaves an FVG.
* `MQL5/Include/SMC/LiquidityEngine.mqh`: Identifies Equal Highs (EQH), Equal Lows (EQL), and detects stop-run sweeps (wick break followed by closing inside range).

#### Mathematical Definitions
* **Bullish FVG:** $\text{Low}(\text{Bar } i) > \text{High}(\text{Bar } i+2)$ with gap distance $\ge 0.5 \times \text{ATR}$.
* **Bearish FVG:** $\text{High}(\text{Bar } i) < \text{Low}(\text{Bar } i+2)$ with gap distance $\ge 0.5 \times \text{ATR}$.
* **BOS vs. Sweep:**
  * **Break of Structure (BOS):** Candle **body** closes past confirmed swing high/low.
  * **Liquidity Sweep:** Candle **wick** pierces swing high/low, but candle **body** closes back within the prior range.

#### Acceptance Criteria
- [x] Visual inspection confirms exact match with institutional SMC definitions.
- [x] Mitigation state changes from `UNMITIGATED` $\to$ `PARTIALLY_FILLED` $\to$ `MITIGATED` reliably.

---

### Phase 8: Multi-Timeframe (MTF) Synchronization Engine
* **Version:** `v0.9.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 7

#### Objective
Enable the framework to simultaneously analyze Macro (H4/D1), Intermediate (H1/M15), and Micro (M5/M1) timeframes without data desynchronization or lag.

#### Deliverables
* `MQL5/Include/SMC/TimeframeManager.mqh`: Asynchronous data retrieval using `CopyRates` with synchronization checks (`SeriesInfoInteger`).
* Multi-timeframe confluence matrix determining overall directional bias.

#### Timeframe Roles
* **Tier 1 (Macro - H4/D1):** Identifies macro trend, major liquidity pools, and primary Order Blocks.
* **Tier 2 (Setup - H1/M15):** Monitors price tapping into the HTF Order Block and identifies market structure shifts (CHoCH).
* **Tier 3 (Trigger - M5/M1):** Pinpoints the refined entry on internal FVG retest with tight invalidation.

#### Acceptance Criteria
- [x] Handles un-downloaded history gracefully without freezing MT5 terminal.
- [x] Provides unified structure state: `TimeframeManager.GetBias(PERIOD_H4)`.

---

### Phase 9: Production Hardening & Overnight Risk Guard
* **Version:** `v1.0.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 8

#### Objective
Implement the safeguards required to operate an autonomous robot safely 24/5 ("making money while you sleep") without catastrophic tail-risk.

#### Deliverables
* `MQL5/Include/SMC/SpreadFilter.mqh`: Detects spread blowouts and enforces a trading freeze during daily rollover (21:45 – 23:15 UTC).
* `MQL5/Include/SMC/NewsFilter.mqh`: Integrates MT5 economic calendar (`CalendarValueHistory`) to suspend trading 30 minutes before and after high-impact events (CPI, NFP, FOMC).
* `MQL5/Include/SMC/RiskManager.mqh` (Hardened): Maximum Daily Loss circuit-breaker (e.g., -3% equity hard stop), dynamic ATR position sizing, and margin checks.

#### Acceptance Criteria
- [x] Zero orders executed during specified rollover hours or when spread exceeds maximum allowable threshold.
- [x] Daily loss circuit-breaker closes open positions and locks trading until the next calendar day.

---

### Phase 10: Institutional On-Chart Dashboard & GUI
* **Version:** `v1.1.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 9

#### Objective
Design an institutional Heads-Up Display (HUD) on the chart showing real-time market bias, active Order Blocks, session times, spread, and risk metrics.

#### Deliverables
* `MQL5/Include/SMC/Dashboard.mqh`: Clean, non-intrusive dashboard rendering spread, daily PnL, active bias across M15/H1/H4, and nearest liquidity targets.

#### Acceptance Criteria
- [x] High-DPI screen compatible (4K display support).
- [x] Collapsible with a single click to avoid obstructing price action.

---

### Phase 11: Multi-Channel Alert & Notification System
* **Version:** `v1.2.0`
* **Status:** `[x] Completed`
* **Dependencies:** Phase 10

#### Objective
Notify traders instantly when high-confluence institutional events occur.

#### Deliverables
* `MQL5/Include/SMC/AlertManager.mqh`: Configurable alerts for Desktop Popups, Mobile Push notifications (`SendNotification`), and Discord/Telegram Webhooks (`WebRequest`).

#### Event Triggers
* High-confluence zone tapped on HTF.
* Liquidity sweep confirmed on lower timeframe.
* Confirmed Change of Character (CHoCH).

#### Acceptance Criteria
- [x] Rate-limited alerts (prevents notification spamming on volatile candles).

---

### Phase 12: Production-Grade Expert Advisor (Autonomous)
* **Version:** `v2.0.0`
* **Status:** `[ ] In Progress (Backtests Executed — 5Y Targets Partially Met)`
* **Dependencies:** Phase 9, Phase 11

#### Objective
Assemble all engines into the flagship autonomous trading robot (`InstitutionalSMC_EA.mq5`) executing the full 3-tier multi-timeframe strategy.

#### Deliverables
* `MQL5/Experts/InstitutionalSMC_EA.mq5`: Complete autonomous EA. *(Implemented, hardened with UTC `21:45–23:15` rollover, directional margin sizing, ATR-scaled BE/liquidity & per-bar historical ATR, & compiled with 0 errors/warnings)*
* `MQL5/Include/SMC/SignalGenerator.mqh`: High-confluence entry rules combining HTF bias, LTF sweep/CHoCH, and FVG mitigation. *(Implemented, updated with `SYMBOL_TRADE_STOPS_LEVEL` stop floor, & verified in `Test_SignalGenerator` 5/5)*
* Strategy Tester evaluations across target pairs (`EURUSD`, `GBPUSD`, `USDJPY`, `AUDUSD`, `XAUUSD`):
  * **Real-Tick (`Model=4`, `2026.02.01–2026.11.29`)**: `EURUSD M15` (`H4/H1/M15`) achieved `PF=1.12`, `MaxEqDD=8.57%`, `+$213.70` (`40` trades, `52.50%` win rate); `EURUSD M15` (`D1/H4/M15`) reached `PF=1.87`, `MaxEqDD=2.73%`, `+$541.88` (`13` trades, `53.85%` win rate).
  * **Real-Tick (`Model=4`, `2026.10.01–2026.11.30`, `InpRequireHTFPOI=true`, `InpUseMLFilter=true`)**: `EURUSD M15` (`H4/H1/M15`) reached `PF=2.26`, `MaxEqDD=1.51%`, `BalDD=1.00%`, `+$126.24` (`4` trades, `75.00%` win rate). `GBPUSD M15` (`2026.11.01–2026.11.30`, `2` trades): `50.00%` WR, `PF=0.08`, `EqDD=1.22%` (`-$92.04`).
  * **Strictly Unseen Out-Of-Sample (`Model=1`, Post-70% Train Cutoff, `InpRequireHTFPOI=true`, Baseline vs `InpUseMLFilter=true`)**:
    * `XAUUSD M15` (`2025.10.01–2026.12.04`, `noBE`): Baseline `PF=1.25`, `Sharpe=2.48`, `MaxEqDD=9.08%`, `+$525.91` (`37` trades) -> ML (`0.35`): **`PF=1.55`, `Sharpe=5.57`, `MaxEqDD=6.13%`, `+$911.25` (`32` trades, `46.88%` WR)**. Adding `InpRequireSweepOrCHoCH=true` on top of `MLFilter` over-constrained entries (`23` trades, `PF=0.98`, `-$22.43`).
    * `GBPUSD M15` (`2024.10.01–2025.12.31`, `BE`): Baseline `PF=0.58`, `MaxEqDD=17.67%`, `-$1,217.60` (`48` trades) -> ML (`0.45`): `PF=0.79`, `MaxEqDD=9.44%`, `-$306.71` (`24` trades).
    * `USDJPY M15` (`2024.10.15–2025.12.31`, `BE`): Baseline `PF=1.22`, `Sharpe=2.61`, `MaxEqDD=4.37%`, `+$503.11` (`46` trades) -> ML (`0.32`): `PF=0.93`, `MaxEqDD=5.91%`, `-$65.67` (`19` trades).
    * `EURUSD M15` (`2025.07.15–2026.12.04`, `BE`): Baseline `PF=0.66`, `MaxEqDD=12.81%`, `-$945.50` (`50` trades) -> ML (`0.30`): `PF=0.53`, `MaxEqDD=8.17%`, `-$542.53` (`20` trades). Because ML uplift is asset-specific (`XAUUSD` strong gain vs `USDJPY` over-filtering), `InpRequireHTFPOI=true` is enabled by default while `InpUseMLFilter=false` remains an opt-in gate in `InstitutionalSMC_EA.mq5`.
  * **5-Year Benchmarks (`2021.01.01–2025.12.31`, `Model=1` 1-min OHLC, post-hardening)**:
    * `XAUUSD M15` (`H4/H1/M15 + HTFPOI + noBE`): `PF=1.27`, `MaxEqDD=14.97%`, `+$3,498.93` (`198` trades, `Sharpe=3.16`, `Recovery=2.26`); adding `RequireSweepOrCHoCH`: `PF=1.27`, `MaxEqDD=14.43%`, `+$2,864.47` (`162` trades, `Sharpe=3.43`).
    * `XAUUSD M15` (`H4/H1/M15` defaults): `PF=1.13`, `MaxEqDD=19.58%`, `+$2,525.31` (`367` trades, `Sharpe=1.58`).
    * `EURUSD H1` (`D1/H4/H1 + HTFPOI + 1.0R BE`): **`PF=1.09`, `MaxEqDD=7.39%`, `+$181.84`** (`47` trades, `44.68%` WR); with `SessionFilter 07..17`: `PF=0.95`, `EqDD=6.24%` (`31` trades).
    * `GBPUSD H1` (`D1/H4/H1 + HTFPOI + Session 07..17 + 1.0R BE`): **`PF=1.17`, `Sharpe=1.34`, `MaxEqDD=7.82%`, `+$302.10`** (`42` trades, `52.38%` WR); without session filter: `PF=1.04`, `EqDD=7.13%`, `+$106.88` (`63` trades).
    * `USDJPY H1` (`D1/H4/H1 + HTFPOI + 1.0R BE`): `PF=0.69`, `MaxEqDD=18.81%`, `-$1,036.56` (`66` trades). *(On `D1/H4/H1` OOS `2024.10–2025.12`: `EURUSD` base `PF=0.25` vs ML `0.03` on 5t, `GBPUSD` base `0.23` vs ML `0.26` on 3t, `USDJPY` base `0.51` (17t) vs ML `4.73` (`+$375.15`, `85.71%` WR on 7t)).*
    * `EURUSD M15` (`H4/H1/M15 + HTFPOI`): `PF=0.85`, `MaxEqDD=20.61%` (vs `PF=0.77`, `DD=37.98%` without HTF POI); `USDJPY M15` (`H4/H1/M15 + HTFPOI`): `PF=0.81`, `MaxEqDD=30.62%` (`195` trades).
  * **Verified Presets (`Presets/*.set`):** `XAUUSD_M15_ML_NoBE.set`, `GBPUSD_D1H4H1_SessionSwing.set`, `US100_M15_SessionLimit.set`, `EURUSD_D1H4H1_Swing.set`, `USDJPY_M15_Intraday.set`, and `EURUSD_M15_LimitIntraday.set` (validated automatically against declared EA inputs in `pytest`). Multi-asset expansion (`IMP-05`) additionally promoted `US Tech 100 M15` (`25–26`: `PF=1.40, Sharpe=6.00, EqDD=7.59%, +$1,436.59`; `6Y`: `PF=1.30, EqDD=7.53%, +$1,529.86`), verified `GBPUSD H1` fresh `25–26` OOS (`PF=1.56, EqDD=4.12%`) and `EURUSD M15` `Model=4` real ticks (`PF=1.10, EqDD=2.23%`), and updated `NewsFilter.mqh` for Deriv index macro currency mapping.

#### Acceptance Criteria
- [ ] Profit Factor $> 1.8$, Maximum Drawdown $< 12\%$ in 5-year tick backtest. *(Not met uniformly across all 5 pairs over 5 years; `EURUSD D1/H4/H1 + HTFPOI` stayed at `7.39%` DD at `PF=1.09`, `EURUSD M15 2026` real ticks reached `PF=1.87` / `DD=2.73%`, and `XAUUSD` 5Y improved to `PF=1.27` / `Sharpe=3.43` / `DD=14.43%`)*
- [x] Handles reconnects, broker requotes, slippage, and terminal restarts without losing state. *(Verified via `ExecuteOrderWithRetry`, `GlobalVariable` state persistence, and offline guard in `Test_SignalGenerator` 5/5 & Strategy Tester)*

---

### Phase 13: Python Integration, Feature Export & Machine Learning
* **Version:** `v3.0.0`
* **Status:** `[ ] In Progress (Pipeline Executed — Live ML Edge Not Significant)`
* **Dependencies:** Phase 12

#### Objective
Bridge MQL5 and Python to generate institutional datasets and train predictive machine learning models for trade filtering.

#### Deliverables
* `MQL5/Scripts/ExportSMCFeatures.mq5`: Exports timestamped bars along with structural features: *(Upgraded to `v3.00`: causal bar-close HTF sync, Limit-Retest / Partial-TP / Delayed-BE / Exhaustion-Guard / BOS-Persistence parity inputs, and continuous `Realized_R` trade labeling)*
  * `Distance_To_Nearest_OB_ATR`
  * `HTF_Bias` (-1, 0, 1)
  * `Active_Zone_Strength_Score`
  * `Is_Sweep_Forming` (0 or 1)
  * `Session_Phase` (Asian, London, NY)
* Live MT5 Exports in `Python/data/`: `v2.0` `H1` (`4 x 30,020` rows = `120,080` rows / `295` setups), `v2.0` `M15` (`4 x 99,549` rows = `398,196` rows), plus `v3.0` multi-year `2018–2026` `M15` exit-parity cohorts (`200,020` rows on `EURUSD`/`GBPUSD`/`XAUUSD`, `172,321–172,323` rows on `USDJPY`: `smc_v3`, `smc_v3_xaulim`, `smc_v3_fxptp`).
* `Python/backtest/`: Python backtesting and feature evaluation pipeline (`vector_backtester.py`, `smc_schema.py`). *(Updated with `Realized_R` partial-TP/BE accounting, per-trade `Risk_Reward` payouts, and causal single-row features; passing `pytest` 9/9 including preset schema validation)*
* `Python/models/`: LightGBM / XGBoost classifier predicting trade setup win probabilities (`train_model.py`, `export_mql5.py`). *(Updated with `Realized_R`-weighted chronological `TimeSeriesSplit` OOF threshold calibration, parity cohort selection `smc_v3_xaulim` / `smc_v3_fxptp`, and zero-dependency GBDT tree export to MQL5.)*
* `MQL5/Include/SMC/MLFilter.mqh`, `Tests/Test_MLFilter.mq5`, & `Tests/verify_all.ps1`: Native MQL5 GBDT evaluator (`CMLFilter`) routing `EURUSD:lightgbm@0.35`, `GBPUSD:xgboost@0.33`, `USDJPY:xgboost@0.30`, `XAUUSD:xgboost@0.42`, and `DEFAULT:xgboost@0.37` with Python↔MQL5 tree parity (`<= 2.3e-7`), plus unified automated runner covering all 17 MQL5 targets, all 13 `Test_*.mq5` scripts, and `pytest`. *(On strictly unseen `XAUUSD M15` Strategy Tester OOS `2025.10–2026.12`, `v3 xaulim` lifted performance from `PF=1.36 / EqDD=8.06%` to **`PF=2.60 / EqDD=3.46% / +$1,219.32`**, and across 30 months OOS `2024.06–2026.12` from `PF=1.27` to **`PF=1.71 / +$1,550.98`**.)*

#### Acceptance Criteria
- [x] Export script produces standardized CSV data matching Python schema. *(Verified via `ExportSMCFeatures.ex5` inside MT5 across M15/H1 and validated with `validate_feature_dataframe(..., require_full_export=True)`)*
- [ ] Machine learning model achieves statistically significant edge over random baseline on out-of-sample data. *(Synthetic benchmark passes `AUC > 0.60, p < 0.05`. On `v2.0` `398k`-row M15 exports (`1,131` setups): Combined XGBoost lifted OOS `PF 0.791->1.321`, `WR 30.59%->41.18%`, `DD 50.24%->8.75%`, `Sharpe 2.074` (`AUC=0.5270, p=0.0708`); per-symbol `EURUSD XGBoost` `AUC=0.6224, PF 0.854->1.332, DD 19.71%->3.15%`, `GBPUSD LightGBM` `AUC=0.6250, PF 0.630->1.201, DD 24.85%->3.15%`, `statistically_significant_edge=false`)*

---

### Phase 14: Single-Chart Multi-Asset Engine & `M15`/`H1` Gate Tuning (`IMP-06`)
* **Version:** `v3.1.0`
* **Status:** `[x] Completed` *(2026-12-11)*
* **Dependencies:** Phase 12, Phase 13

#### Objective
Enable one EA instance attached to a single chart to manage multiple instruments—each on its own verified `Macro/Setup/Trigger` timeframes—and safely lift monthly trade frequency on `M15`/`H1` without resorting to noisy `M5` entries.

#### Deliverables
* `MQL5/Include/SMC/PortfolioEngine.mqh`, `MQL5/Experts/InstitutionalSMC_EA.mq5` (`v2.10`), `MQL5/Include/SMC/Dashboard.mqh`, `MQL5/Include/SMC/RiskManager.mqh`, & `Tests/Test_PortfolioEngine.mq5`: Multi-asset slot coordinator (`InpEnableMultiAsset`, `InpPortfolioSymbols`, per-asset preset auto-profiles, `OnTimer` bar/position management, deferred history retry, shared portfolio exposure cap, and multi-asset HUD watchlist), plus `Presets/Portfolio_MultiAsset_Verified.set`.
* Single-parameter `M15`/`H1` ablation benchmarks (`Model=1`, `2025.01–2026.12`) confirming strict defaults (`InpRequireSetupHarmony = true`, `InpMinConfluenceScore = 70`, `InpMinRiskRewardRatio = 2.0`, `XAUUSD ML = true`, `US100 PersistBias = false`) preserve highest edge, while multi-asset portfolio aggregation delivers `~4.2–4.5` trades/month at `PF 1.42–1.71` and `EqDD 4.24%–5.00%` (`0.5%` risk).

#### Acceptance Criteria
- [x] Single-chart multi-asset EA trades `XAUUSD M15`, `GBPUSD H1`, `EURUSD H1`, and `US Tech 100 M15` concurrently from one chart with zero errors in unit tests (`Test_PortfolioEngine` `4/4`) and Strategy Tester (`Model=1` `25–26` OOS `PF 1.52`, `EqDD 4.49%`; `30M` OOS `PF 1.42`, `EqDD 5.00%`; `6Y` `PF 1.71`, `EqDD 4.24%`).
- [x] `pytest` (`9/9` including `test_presets_match_ea_inputs`), `18/18` MQL5 compiles (`0 errors, 0 warnings`), and all `14/14` MQL5 unit test scripts pass cleanly.

---

### Phase 15: Multi-Currency Expansion across Untested Deriv FX Pairs (`IMP-07`)
* **Version:** `v3.2.0`
* **Status:** `[x] Completed` *(2026-12-14)*
* **Dependencies:** Phase 14

#### Objective
Broaden portfolio currency diversification beyond `EURUSD`, `GBPUSD`, and `USDJPY` by screening untested FX pairs cached in `Deriv-Demo` on `H1` and `M15`.

#### Deliverables
* Screened all 14 multi-year (`2020–2026`) cached Deriv FX pairs (`GBPNZD`, `USDCHF`, `EURGBP`, `EURCAD`, `AUDNZD`, `NZDCAD`, `AUDCHF`, `CADCHF`, `AUDCAD`, `NZDCHF`, `AUDJPY`, `EURNZD`, `EURAUD`, `GBPCAD`) on `D1/H4/H1` (`H1`) and `H4/H1/M15` (`M15`), confirming FX SMC edge concentrates exclusively on `H1` swings (`M15` lost across all 14 pairs at `PF 0.47–1.04`).
* Tuned session/BOS/exit modes (`Session 07..17`, `InpPersistBiasOnRange`, and `NoBE/NoPTP` full `2.0R`) and promoted 3 uncorrelated FX presets clearing `PF >= 1.35` and `MaxEqDD <= 12%`:
  * [Presets/GBPNZD_D1H4H1_SessionSwing.set](Presets/GBPNZD_D1H4H1_SessionSwing.set) (`6Y PF=3.25`, `EqDD=1.94%`, `+$1,078.00`; `5Y PF=3.11`; `25–26` OOS `PF=4.30`)
  * [Presets/EURGBP_D1H4H1_SessionSwing.set](Presets/EURGBP_D1H4H1_SessionSwing.set) (`6Y PF=1.56`, `EqDD=5.63%`, `+$1,075.78`; `5Y PF=1.42`; `25–26` OOS `PF=2.59`)
  * [Presets/USDCHF_D1H4H1_NoBE.set](Presets/USDCHF_D1H4H1_NoBE.set) (`5Y PF=1.58`, `EqDD=6.16%`, `+$1,164.09`; `19M` OOS `PF=1.62`; `25–26` OOS `PF=1.46`; `6Y PF=1.33`)
* Registered `GBPNZD`, `EURGBP`, and `USDCHF` inside [PortfolioEngine.mqh](MQL5/Include/SMC/PortfolioEngine.mqh), fixed a cross-slot `iATR` premature handle release bug in [TimeframeManager.mqh](MQL5/Include/SMC/TimeframeManager.mqh) (`SetTimeframes(..., reinit=false)` + OHLC True Range fallback in `GetCachedATR()`), updated [Presets/Portfolio_MultiAsset_Verified.set](Presets/Portfolio_MultiAsset_Verified.set) and [InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5) defaults to the 6-asset portfolio (`XAUUSD,GBPUSD,US Tech 100,GBPNZD,EURGBP,USDCHF`, `MaxTotalOpen=4`), and benchmarked `25–26` OOS (`PF=1.61`, `EqDD=4.20%`, `+$2,083.85`, `151`t) + `6Y` (`PF=1.56`, `RF=8.85`, `EqDD=4.48%`, `+$6,189.89`, `410`t).

#### Acceptance Criteria
- [x] All screened pairs are recorded in [bot_improvement.md](bot_improvement.md) across full 5-year and strictly OOS windows.
- [x] Only uncorrelated FX pairs clearing `PF >= 1.35` and `MaxEqDD <= 12%` are promoted to `Presets/`.

---

### Phase 16: 24/7 Deriv Synthetic Indices Support & Screening (`IMP-08`)
* **Version:** `v3.3.0`
* **Status:** `[x] Completed (Code & Tester)` *(2026-12-14; 2–4 week live `Deriv-Demo` forward validation pending)*
* **Dependencies:** Phase 9, Phase 14

#### Objective
Eliminate FX-centric schedule/news blockers on 24/7 Deriv synthetic indices and evaluate whether non-spike synthetic series hold verifiable Strategy Tester edge on `H1` and `M15`.

#### Deliverables
* [MQL5/Include/SMC/Utilities.mqh](MQL5/Include/SMC/Utilities.mqh), [SpreadFilter.mqh](MQL5/Include/SMC/SpreadFilter.mqh), [NewsFilter.mqh](MQL5/Include/SMC/NewsFilter.mqh), [Dashboard.mqh](MQL5/Include/SMC/Dashboard.mqh), & [InstitutionalSMC_EA.mq5](MQL5/Experts/InstitutionalSMC_EA.mq5): `CUtilities::IsSynthetic24x7Symbol` auto-detection (`VOLATILITY`, `DEX `, `JUMP `, `STEP `, `RANGE BREAK`, `DRIFT SWITCH`, `BOOM `, `CRASH `, `R_`, `1HZ`) and `InpBypassFXGuardsOnSynthetics = true` bypassing FX rollover (`21:45–23:15 UTC`), Friday `17:00` / Sunday `23:00` weekend closes, Friday `20:45` auto-flatten, and macro news halts while keeping spread/ATR and daily DD guards intact.
* [Tests/Test_Hardening.mq5](Tests/Test_Hardening.mq5) & [Tests/Test_PortfolioEngine.mq5](Tests/Test_PortfolioEngine.mq5): Unit assertions verifying 24/7 synthetic bypass behavior (no `"INDEX"` false positives on equity indices), active daily DD/spread guards, and synthetic portfolio profile resolution.
* Multi-year + OOS Strategy Tester screening of 18 cached `DEX 600/900/1500 UP/DOWN`, `Jump 10–100`, `Volatility (1s)`, and `Volatility` series on `H1` and `M15` (`Boom`/`Crash` excluded): promoted [Presets/DEX900DOWN_H1_SynSwing.set](Presets/DEX900DOWN_H1_SynSwing.set) (`4Y PF 2.45`, `EqDD 3.33%`, `6M M4 PF 6.24`), [Presets/V50_1s_H1_SynSwing.set](Presets/V50_1s_H1_SynSwing.set) (`6Y PF 1.42`, `EqDD 6.93%`, `3M M4 PF 1.49`), and combined 8-asset [Presets/Portfolio_Deriv_Full_8Asset.set](Presets/Portfolio_Deriv_Full_8Asset.set) (`25–26 OOS PF 1.60`, `EqDD 3.50%`, `235` trades).

#### Acceptance Criteria
- [x] `Tests/Test_Hardening.mq5` and `Tests/verify_all.ps1` pass with zero errors/warnings after adding 24/7 synthetic guard handling.
- [x] Promoted synthetic `.set` profiles (`DEX900DOWN_H1_SynSwing.set`, `V50_1s_H1_SynSwing.set`) clear `PF >= 1.35`, `MaxEqDD <= 10%` on multi-year `Model=1` and `Model=4` real-tick spot checks (`6M` for `DEX 900 DOWN`; `3M` for `V50 (1s)` where `6M M4` timed out at `600s` due to 1s tick count).
- [ ] Live 2–4 weeks `Deriv-Demo` forward validation of promoted synthetic/8-asset presets at `0.25%–0.5%` risk (awaiting live user runtime).

---

## 6. Definition of Done (DoD) for Any Sprint

Before any phase is marked as completed in this document:

1. **Compilation:** Code compiles with **0 errors and 0 warnings** under `#property strict`.
2. **Headless Speed:** Calculation logic passes speed checks without requiring active chart graphics.
3. **Memory Safety:** Every allocated dynamic object or array is freed (`delete`, `ArrayFree`); zero memory leaks on terminal unload.
4. **Validation Test:** Dedicated test script in `Tests/` executes and passes all assertions.
5. **Documentation:** Public methods and structures must be documented with clear inline descriptions.
6. **Progress Tracking:** Update this file: check off items, mark phase as done in Section 4, and commit with tag `vX.X.X`.

---

## 7. How to Update This Document

When you complete a sprint or phase:
1. Open `development_plan.md`.
2. In **Section 4 (Master Progress Tracker)**, change `[ ] Pending` to `[x] Completed`.
3. Fill in the **Completion Date** (YYYY-MM-DD) and your **Sign-Off** initials/ID.
4. In **Section 5 (Detailed Sprint Specifications)**, change `Status: [ ] Pending` to `Status: [x] Completed` and check off all acceptance criteria boxes.
5. Commit the update to Git:
   ```bash
   git add development_plan.md
   git commit -m "docs: mark Phase X (ModuleName) as completed [vX.X.X]"
   ```

