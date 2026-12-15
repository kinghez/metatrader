# Institutional Market Structure Framework (IMSF)

[![Version](https://img.shields.io/badge/version-0.1.0-blue.svg)](development_plan.md)
[![Platform](https://img.shields.io/badge/platform-MetaTrader%205%20%7C%20Python-orange.svg)](https://www.metatrader5.com)
[![Architecture](https://img.shields.io/badge/architecture-Headless%20OOP-green.svg)](development_plan.md)

IMSF (**Institutional Market Structure Framework**) is an enterprise-grade algorithmic trading framework for MetaTrader 5 (MQL5) and Python. It is designed to model institutional order flow and Smart Money Concepts (SMC) with mathematical rigor, zero repainting, and high-performance headless execution.

---

## 🏛️ System Architecture

The framework is decoupled into three primary tiers:

1. **Headless Core (`MQL5/Include/SMC/`):** Pure calculation and state management. Houses non-repainting pivot detection, structure tracking, dynamic supply/demand zones, and multi-timeframe synchronization. Completely free of graphical dependencies.
2. **Visual Overlay (`MQL5/Indicators/`):** Renders dynamic market structure, order blocks, fair value gaps, and liquidity levels on MT5 charts using `ObjectManager.mqh`.
3. **Autonomous Execution (`MQL5/Experts/`):** Automated Expert Advisors utilizing a 3-tier multi-timeframe strategy with institutional risk management, economic calendar news blackouts, and overnight rollover spread guards.
4. **Research & ML Layer (`Python/`):** Feature extraction and predictive machine learning models (LightGBM/XGBoost) for trade setup filtering and quantitative validation.

---

## 📁 Repository Layout

```text
metatrader/
│
├── development_plan.md       # Master engineering roadmap & progress tracker
├── bot_improvement.md         # Performance diagnosis & step-by-step fix tracker
├── working_bot_principle.md   # Deep-dive EA decision & ML filter specification
├── README.md                  # Project overview & documentation
├── .gitignore                 # Excludes binaries (*.ex5) and cache
│
├── MQL5/
│   ├── Indicators/            # Chart visualization indicators
│   │   └── InstitutionalSMC.mq5
│   ├── Experts/               # Automated Expert Advisors
│   │   ├── SMC_Prototype_EA.mq5
│   │   └── InstitutionalSMC_EA.mq5
│   ├── Include/SMC/           # Core headless framework modules
│   │   ├── Types.mqh          # Data structures & enums
│   │   ├── Settings.mqh       # Config parameters
│   │   ├── Utilities.mqh      # Math & helper functions
│   │   ├── MarketData.mqh     # State repository
│   │   ├── SwingDetector.mqh  # Non-repainting pivot engine
│   │   ├── MarketStructure.mqh# HH/HL/LH/LL classification
│   │   ├── ZoneEngine.mqh     # S/R zone clustering & scoring
│   │   ├── OrderBlockEngine.mqh
│   │   ├── FVGEngine.mqh
│   │   ├── LiquidityEngine.mqh
│   │   ├── TimeframeManager.mqh
│   │   ├── PortfolioEngine.mqh  # Single-chart multi-asset engine
│   │   ├── RiskManager.mqh
│   │   ├── NewsFilter.mqh
│   │   ├── SpreadFilter.mqh
│   │   ├── SignalGenerator.mqh
│   │   ├── MLFilter.mqh           # Native GBDT (LightGBM/XGBoost) filter
│   │   ├── Dashboard.mqh
│   │   └── ObjectManager.mqh  # Isolated drawing engine
│   └── Scripts/               # Utility scripts & feature exporters
│
├── Presets/                   # Verified per-asset EA .set profiles
├── Python/                    # ML & quantitative backtesting suite
│   ├── data/
│   ├── models/                # train_model.py & export_mql5.py
│   └── backtest/
│
└── Tests/                     # Unit test scripts & verify_all.ps1 runner
```

---

## ⚙️ Verified Asset Presets (`Presets/`)

Strategy Tester and OOS evaluations show that Gold (`XAUUSD`) and FX pairs respond differently to tight break-even stops and higher-timeframe swing filtering. Ready-to-load `.set` profiles live in `Presets/`:

| Preset File | Target Chart | Key Behavior | Verified Result |
| :--- | :--- | :--- | :--- |
| `Portfolio_Deriv_Full_8Asset.set` | **Any 1 Chart** | Single-chart 8-asset FX + Metals + Indices + 24/7 Synthetics (`Portfolio_MultiAsset_Verified` + `Volatility 50 (1s) Index` + `DEX 900 DOWN Index`, `0.5%` risk, `MaxTotalOpen=4`) | `25–26` OOS: `PF=1.60`, `Sharpe=4.73`, `RF=7.18`, `EqDD=3.50%`, `+$2,875.84` (`235`t); `30M`: `PF=1.56`, `EqDD=3.50%`, `+$3,584.08` (`306`t); `42M`: `PF=1.58`, `RF=9.22`, `EqDD=5.17%`, `+$5,685.58` (`426`t) |
| `Portfolio_MultiAsset_Verified.set` | **Any 1 Chart** | Single-chart multi-asset engine (`XAUUSD`, `GBPUSD`, `US Tech 100`, `GBPNZD`, `EURGBP`, `USDCHF`, `0.5%` risk, `MaxTotalOpen=4`) | `25–26` OOS: `PF=1.61`, `Sharpe=5.08`, `EqDD=4.20%`, `+$2,083.85` (`151`t); `30M`: `PF=1.47`, `EqDD=4.35%` (`193`t); `6Y`: `PF=1.56`, `RF=8.85`, `EqDD=4.48%`, `+$6,189.89` (`410`t) |
| `DEX900DOWN_H1_SynSwing.set` | `DEX 900 DOWN Index` `H1` | `D1/H4/H1`, `24/7 Synthetic Bypass=true`, `FvgProx=0.25`, `MinStop=1.5`, `Body=0`, `PartialTP+BE` | `4Y` (`23.06–26.12`): `PF=2.45`, `Sharpe=7.13`, `RF=6.61`, `EqDD=3.33%`, `+$2,328.78` (`70`t); `25–26` OOS `PF=3.45`, `EqDD=2.67%`; `6M` `M4`: `PF=6.24` (`+$558.65`) |
| `V50_1s_H1_SynSwing.set` | `Volatility 50 (1s) Index` `H1` | `D1/H4/H1`, `24/7 Synthetic Bypass=true`, `PersistBiasOnRange=true`, `FvgProx=0.25`, `MinStop=1.5`, `Body=0`, `PartialTP+BE` | `6Y` (`21.01–26.12`): `PF=1.42`, `Sharpe=2.83`, `EqDD=6.93%`, `+$2,050.70` (`148`t); `5Y` `PF=1.64`; `19M` OOS `PF=2.84`; `25–26` `PF=1.21`; `3M` `M4`: `PF=1.49` |
| `GBPNZD_D1H4H1_SessionSwing.set` | `GBPNZD` `H1` | `D1/H4/H1`, `Session 07..17`, `FvgProx=0.25`, `MinStop=1.5`, `Body<=1.2`, `PartialTP+BE` | `6Y PF=3.25`, `Sharpe=12.01`, `EqDD=1.94%`, `+$1,078.00`; `5Y PF=3.11`; `25–26` OOS `PF=4.30` |
| `EURGBP_D1H4H1_SessionSwing.set` | `EURGBP` `H1` | `D1/H4/H1`, `Session 07..17`, `PersistBiasOnRange=true`, `FvgProx=0.25`, `MinStop=1.5`, `Body<=1.2`, `PartialTP+BE` | `6Y PF=1.56`, `Sharpe=3.58`, `EqDD=5.63%`, `+$1,075.78`; `5Y PF=1.42`; `25–26` OOS `PF=2.59`, `EqDD=2.74%` |
| `USDCHF_D1H4H1_NoBE.set` | `USDCHF` `H1` | `D1/H4/H1`, `24/5`, `FvgProx=0.25`, `MinStop=1.5`, `Body<=1.2`, `NoBE/NoPTP` (Full `2.0R`) | `5Y PF=1.58`, `Sharpe=3.73`, `EqDD=6.16%`, `+$1,164.09`; `19M PF=1.62`; `25–26` OOS `PF=1.46`; `6Y PF=1.33` |
| `XAUUSD_M15_ML_NoBE.set` | `XAUUSD` `M15` | `H4/H1/M15`, `RequireHTFPOI=true`, `LimitEntry=true`, `Body=0`, `NoBE/NoPTP`, `UseMLFilter=true` | OOS `PF=2.60`, `Sharpe=6.52`, `EqDD=3.46%`, `+$1,219.32` (`2025.10–2026.12`; 30M OOS `PF=1.71`, `+$1,550.98`) |
| `GBPUSD_D1H4H1_SessionSwing.set` | `GBPUSD` `H1` | `D1/H4/H1`, `Session 07..17`, `PersistBiasOnRange=true`, `FvgProx=0.25`, `MinStop=1.5`, `Body<=1.2`, `PartialTP+BE` | 5Y `PF=1.82`, `EqDD=6.14%`, `+$1,200.98`; `25–26` OOS `PF=1.56`, `EqDD=4.12%` |
| `US100_M15_SessionLimit.set` | `US Tech 100` `M15` | `H4/H1/M15`, `Session 07..20`, `LimitEntry=true`, `Body=0`, `NoBE/NoPTP`, `ML=false` | `25–26` `PF=1.40`, `Sharpe=6.00`, `EqDD=7.59%`, `+$1,436.59` (`6Y PF=1.30`, `EqDD=7.53%`) |
| `EURUSD_D1H4H1_Swing.set` | `EURUSD` `H1` | `D1/H4/H1`, `FvgProx=0.25`, `MinStop=1.5`, `Body<=1.2`, `PartialTP=50%@1.1R`, `BE=1.5R` | 5Y `PF=1.57`, `Sharpe=3.95`, `EqDD=4.29%`, `+$709.29` (`2021–2025`) |
| `USDJPY_M15_Intraday.set` | `USDJPY` `M15` | `H4/H1/M15`, `LimitEntry=true`, `MinStop=1.5`, `Body<=1.2`, `BE=1.0R`, `ML=false` | OOS `PF=1.22`, `Sharpe=2.62`, `EqDD=4.17%`, `+$444.61` (`2024.10–2025.12`) |
| `EURUSD_M15_LimitIntraday.set` | `EURUSD` `M15` | `H4/H1/M15`, `LimitEntry=true`, `MinStop=1.5`, `Body<=1.2`, `PartialTP+BE` | OOS `PF=1.07`, `EqDD=5.89%`, `+$134.22`; `Model=4` Real Ticks `PF=1.10`, `EqDD=2.23%` |

### Live Demo Forward Validation (`0.5%` Risk Checklist)
* **Recommended (Single Chart):** Attach `InstitutionalSMC_EA` to **any single chart** (e.g., `XAUUSD M15` or `EURUSD H1`) and load `Portfolio_Deriv_Full_8Asset.set` (8-asset 24/7 FX + Metals + Indices + Synthetics) or `Portfolio_MultiAsset_Verified.set` (6-asset FX + Metals + Indices core) at `InpRiskPercent = 0.5`. *(Or load the individual `.set` files onto separate `M15`/`H1` charts at `0.5%` risk.)*
* Keep `InpUseNewsFilter = true`, `InpUseGmtRollover = true`, `InpFlattenBeforeWeekend = true`, and `InpBypassFXGuardsOnSynthetics = true` enabled, ensure top toolbar **`Algo Trading`** is **ON** (blue hat icon on chart), and review `MQL5/Logs` and `Experts` tabs weekly across 2–4 weeks before live deployment.

---

## 🧪 Verification & ML Export

* **Compile + Python Suite:** `.\Tests\verify_all.ps1 -CompileOnly`
* **Full Isolated Suite (Compiles 18 targets, executes all 14 MQL5 test scripts, runs `pytest`):** `.\Tests\verify_all.ps1 -RunnerDir "<portable_mt5_runner>"`
* **Python Research Tests:** `./Python/.venv/bin/python -m pytest -v`
* **Regenerate MQL5 ML Trees:** `./Python/.venv/bin/python -m Python.models.export_mql5`

---

## 🚀 Development Roadmap

Development is tracked through structured phases in [development_plan.md](development_plan.md):

* **Phase 0:** Project Setup & Architectural Baseline (`v0.1.0`)
* **Phase 1:** Foundation Layer & Core Data Structures (`v0.2.0`)
* **Phase 2:** Non-Repainting Swing Detection Engine (`v0.3.0`)
* **Phase 3:** Market Structure Classification (`v0.4.0`)
* **Phase 4:** Headless Verification & Chart Visualization (`v0.5.0`)
* **Phase 5:** Early Execution Prototype EA (`v0.6.0`)
* **Phase 6:** Dynamic Supply & Demand Zones (`v0.7.0`)
* **Phase 7:** Smart Money Concepts Core (OB, FVG, Sweeps) (`v0.8.0`)
* **Phase 8:** Multi-Timeframe Synchronization (`v0.9.0`)
* **Phase 9:** Production Hardening & Overnight Risk Guards (`v1.0.0`)
* **Phase 10:** On-Chart Institutional Dashboard (`v1.1.0`)
* **Phase 11:** Multi-Channel Alert Subsystem (`v1.2.0`)
* **Phase 12:** Flagship Autonomous EA (`v2.0.0`)
* **Phase 13:** Python Integration & ML Trade Filter (`v3.0.0`)
* **Phase 14:** Single-Chart Multi-Asset Engine & `M15`/`H1` Gate Tuning (`v3.1.0`)
* **Phase 15:** Multi-Currency Expansion across Untested Deriv FX Pairs (`v3.2.0`)
* **Phase 16:** 24/7 Deriv Synthetic Indices Support & Screening (`v3.3.0`, code & Tester verified; Demo forward pending)

---

## 🛠️ Engineering Standards

1. **Compilation:** Strict compilation (`#property strict`) with zero errors and zero warnings.
2. **Non-Repainting:** Swings are confirmed strictly upon candle close ($N$ left, $M$ right bars) + ATR noise filtration.
3. **Headless Speed:** Calculation classes must never call graphical functions (`ObjectCreate`, etc.) to preserve backtest speed.
4. **Memory Safety:** All dynamic pointers must be properly released on deinitialization (`delete`, `ArrayFree`).

