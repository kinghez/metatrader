//+------------------------------------------------------------------+
//|                                          InstitutionalSMC_EA.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "2.10"
#property description "Institutional Market Structure Framework (IMSF) - Autonomous Single & Multi-Asset EA"
#property strict

#include <Trade\Trade.mqh>

//--- Include Complete Framework Suite
#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/TimeframeManager.mqh>
#include <SMC/SignalGenerator.mqh>
#include <SMC/PortfolioEngine.mqh>
#include <SMC/MLFilter.mqh>
#include <SMC/RiskManager.mqh>
#include <SMC/SpreadFilter.mqh>
#include <SMC/NewsFilter.mqh>
#include <SMC/AlertManager.mqh>
#include <SMC/ObjectManager.mqh>
#include <SMC/Dashboard.mqh>

//--- Flagship EA Execution & Strategy Inputs
input group "=== 6. Flagship EA Strategy & Execution ==="
input ulong           InpMagicNumber         = 200201;          // EA Magic Number
input string          InpTradeComment        = "IMSF_EA_v2";    // Order Comment
input bool            InpEnableVisuals       = true;            // Render Visuals on Live/Visual Charts
input ENUM_TIMEFRAMES InpMacroTimeframe      = PERIOD_H4;       // Tier 1: Macro Timeframe
input ENUM_TIMEFRAMES InpSetupTimeframe      = PERIOD_H1;       // Tier 2: Setup Timeframe
input ENUM_TIMEFRAMES InpTriggerTimeframe    = PERIOD_CURRENT;  // Tier 3: Trigger Timeframe
input int             InpTriggerSwingLeft    = 5;               // Tier 3 Trigger Swing Left Bars
input int             InpTriggerSwingRight   = 5;               // Tier 3 Trigger Swing Right Bars
input int             InpTriggerMinSwingBars = 8;               // Minimum Bars Between Trigger Swings
input bool            InpPersistBiasOnRange  = false;           // Keep Trend Bias on Inside LH+HL Pullbacks
input int             InpMinConfluenceScore  = 70;              // Minimum Setup Confluence Score (0-100)
input bool            InpRequireHTFPOI       = true;            // Require Macro/Setup Zone or OB Context
input bool            InpRequireSetupHarmony = true;            // Require Tier 2 Setup aligned with Macro bias
input bool            InpRequireFVGMitigation= true;            // Require Active FVG or Trigger OB Mitigation
input bool            InpRequireSweepOrCHoCH = false;           // Require Liquidity Sweep or CHoCH (no plain pullbacks)
input bool            InpRequireCandleConfirm= true;            // Require Closed Trigger Bar Momentum Confirmation
input double          InpMaxTriggerBodyAtr   = 1.2;             // Max Trigger Candle Body ATR (<=0 disables exhaustion guard)
input bool            InpUseLimitEntry       = false;           // Place Limit Retest at FVG/OB Edge When Price Extended
input int             InpLimitExpiryBars     = 4;               // Pending Limit Order Expiry (Trigger Bars)
input bool            InpUseMLFilter         = false;           // Enable Native GBDT ML Trade Filter
input double          InpMLMinProbability    = 0.0;             // ML Probability Threshold (<=0 uses calibrated default)
input double          InpFvgProximityAtr     = 0.5;             // FVG / OB Proximity Tolerance (ATR)
input double          InpMinStopAtrMult      = 1.2;             // Minimum Structural Stop Distance (ATR Multiple)
input double          InpSlAtrBuffer         = 0.5;             // Stop Loss Structural ATR Buffer
input int             InpMaxOpenPositions    = 1;               // Max Concurrent Positions (Per Symbol)
input int             InpMaxSlippagePoints   = 15;              // Max Allowed Order Slippage (Points)
input int             InpMaxOrderRetries     = 3;               // Execution Retries on Requote/Timeout

input group "=== 7. Production Hardening & Trade Management ==="
input bool            InpUseNewsFilter       = true;            // Suspend Trading Around High-Impact News
input int             InpNewsPauseMinutes    = 30;              // News Blackout Buffer (Minutes Before/After)
input bool            InpUseGmtRollover      = true;            // Enforce Daily Rollover Window in UTC
input int             InpRolloverUtcStartHour= 21;              // UTC Rollover Start Hour (when UseGmtRollover)
input int             InpRolloverStartMin    = 45;              // Rollover Start Minute
input int             InpRolloverUtcEndHour  = 23;              // UTC Rollover End Hour (when UseGmtRollover)
input int             InpRolloverEndMin      = 15;              // Rollover End Minute
input double          InpMaxSpreadAtrRatio   = 0.25;            // Adaptive Max Spread vs ATR (supports Gold/Synthetics)
input bool            InpFlattenBeforeWeekend     = true;            // Close Open Trades Before Weekend Gap (Fri 20:45)
input int             InpFridayCloseHour          = 17;              // Friday No-New-Entry Hour (UTC)
input bool            InpBypassFXGuardsOnSynthetics = true;          // Bypass FX Rollover/Weekend/News on 24/7 Synthetics
input bool            InpUseSessionFilter         = false;           // Restrict Entries to Active Session Hours
input int             InpSessionStartHour    = 7;               // Session Window Start Hour
input int             InpSessionEndHour      = 17;              // Session Window End Hour (Exclusive)
input bool            InpEnableBreakEven     = true;            // Move Stop Loss to Break-Even
input double          InpBreakEvenAtrMult    = 1.5;             // Break-Even Trigger (ATR Floor)
input double          InpBreakEvenTriggerR   = 1.5;             // Break-Even Trigger (R-Multiple)
input double          InpBreakEvenLockR      = 0.15;            // Break-Even Profit Lock (R-Multiple)
input bool            InpEnablePartialTP     = true;            // Enable Partial Take-Profit Scaling
input double          InpPartialTriggerR     = 1.1;             // Partial Close Trigger (R-Multiple)
input double          InpPartialFraction     = 0.50;            // Fraction Closed at Partial TP (0.1-0.9)
input bool            InpEnableTrailingStop  = false;           // Enable ATR Trailing Stop (after >= 1.5R)
input double          InpTrailingStopAtrMult = 1.5;             // Trailing Stop Buffer (ATR Multiple)

input group "=== 8. Single-Chart Multi-Asset Portfolio ==="
input bool            InpEnableMultiAsset       = false;                                            // Enable Single-Chart Multi-Asset Portfolio
input string          InpPortfolioSymbols       = "XAUUSD,GBPUSD,US Tech 100,GBPNZD,EURGBP,USDCHF"; // Portfolio Symbols (optional :M15 / :H1)
input bool            InpUseAssetPresetProfiles = true;                                             // Auto-Apply Verified Per-Asset TF & Exit Profiles
input int             InpMaxTotalOpenPositions  = 4;                                                // Max Portfolio Open Trades (<=0 unlimited)

//--- Global Engine Instances
CTrade            g_trade;
CMLFilter         g_mlFilter;
CRiskManager      g_riskManager;
CSpreadFilter     g_spreadFilter;
CNewsFilter       g_newsFilter;
CAlertManager     g_alertManager;
CObjectManager    g_objectManager;
CDashboard        g_dashboard;

//--- Slot Workers & Runtime State
CPortfolioSlot*   g_slots[];
int               g_primaryVisualSlotIdx = -1;
bool              g_visualsActive        = false;

void ReleaseAllSlots()
{
   int n = ArraySize(g_slots);
   for(int i = 0; i < n; i++)
   {
      if(CheckPointer(g_slots[i]) == POINTER_DYNAMIC)
         delete g_slots[i];
      g_slots[i] = NULL;
   }
   ArrayResize(g_slots, 0);
   g_primaryVisualSlotIdx = -1;
}

int CountOpenPositions(const string symbol = "")
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      string posSym = PositionGetSymbol(i);
      if((symbol == "" || posSym == symbol) && PositionGetInteger(POSITION_MAGIC) == (long)InpMagicNumber)
         count++;
   }
   return count;
}

int CountPendingOrders(const string symbol = "")
{
   int count = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket > 0 &&
         (symbol == "" || OrderGetString(ORDER_SYMBOL) == symbol) &&
         OrderGetInteger(ORDER_MAGIC) == (long)InpMagicNumber)
      {
         count++;
      }
   }
   return count;
}

bool SlotPairExists(const string sym, const ENUM_TIMEFRAMES trigTF)
{
   int n = ArraySize(g_slots);
   for(int i = 0; i < n; i++)
   {
      if(g_slots[i] != NULL &&
         g_slots[i].config.symbol == sym &&
         g_slots[i].config.triggerTF == trigTF)
      {
         return true;
      }
   }
   return false;
}

void BuildGlobalSlotConfig(SPortfolioSlotConfig &cfg)
{
   cfg = SPortfolioSlotConfig();
   cfg.macroTF              = InpMacroTimeframe;
   cfg.setupTF              = InpSetupTimeframe;
   cfg.triggerTF            = InpTriggerTimeframe;
   cfg.triggerSwingLeft     = InpTriggerSwingLeft;
   cfg.triggerSwingRight    = InpTriggerSwingRight;
   cfg.triggerMinSwingBars  = InpTriggerMinSwingBars;
   cfg.persistBiasOnRange   = InpPersistBiasOnRange;
   cfg.minConfluenceScore   = InpMinConfluenceScore;
   cfg.requireHTFPOI        = InpRequireHTFPOI;
   cfg.requireSetupHarmony  = InpRequireSetupHarmony;
   cfg.requireFVGMitigation = InpRequireFVGMitigation;
   cfg.requireSweepOrCHoCH  = InpRequireSweepOrCHoCH;
   cfg.requireCandleConfirm = InpRequireCandleConfirm;
   cfg.maxTriggerBodyAtr    = InpMaxTriggerBodyAtr;
   cfg.useLimitEntry        = InpUseLimitEntry;
   cfg.limitExpiryBars      = InpLimitExpiryBars;
   cfg.useMLFilter          = InpUseMLFilter;
   cfg.mlMinProbability     = InpMLMinProbability;
   cfg.fvgProximityAtr      = InpFvgProximityAtr;
   cfg.minStopAtrMult       = InpMinStopAtrMult;
   cfg.slAtrBuffer          = InpSlAtrBuffer;
   cfg.useSessionFilter     = InpUseSessionFilter;
   cfg.sessionStartHour     = InpSessionStartHour;
   cfg.sessionEndHour       = InpSessionEndHour;
   cfg.enableBreakEven      = InpEnableBreakEven;
   cfg.breakEvenAtrMult     = InpBreakEvenAtrMult;
   cfg.breakEvenTriggerR    = InpBreakEvenTriggerR;
   cfg.breakEvenLockR       = InpBreakEvenLockR;
   cfg.enablePartialTP      = InpEnablePartialTP;
   cfg.partialTriggerR      = InpPartialTriggerR;
   cfg.partialFraction      = InpPartialFraction;
   cfg.enableTrailingStop   = InpEnableTrailingStop;
   cfg.trailingStopAtrMult  = InpTrailingStopAtrMult;
   cfg.riskPercent          = InpRiskPercent;
   cfg.minRiskReward        = InpMinRiskRewardRatio;
}

void RenderSlotVisuals(const int slotIdx)
{
   if(!g_visualsActive)
      return;

   if(slotIdx >= 0 && slotIdx < ArraySize(g_slots) && g_slots[slotIdx] != NULL && slotIdx == g_primaryVisualSlotIdx)
   {
      CPortfolioSlot* pSlot = g_slots[slotIdx];
      CMarketData* triggerData = pSlot.mtf.GetTriggerData();
      if(triggerData != NULL)
      {
         g_objectManager.ClearAnalysisObjects();
         g_objectManager.RenderAllZones(*triggerData);
         g_objectManager.RenderAllOrderBlocks(*triggerData);
         g_objectManager.RenderAllFVGs(*triggerData);
         g_objectManager.RenderAllLiquidityPools(*triggerData);
         g_objectManager.RenderAllSweeps(*triggerData);
         g_objectManager.RenderAllSwings(*triggerData);

         if(InpShowDashboard)
         {
            g_dashboard.UpdateFromEngines(pSlot.config.symbol, pSlot.config.triggerTF, pSlot.mtf, *triggerData,
                                          &g_riskManager, &g_spreadFilter, &g_newsFilter,
                                          CountOpenPositions(pSlot.config.symbol));
         }
         else
         {
            g_objectManager.DrawTrendBiasHUD(pSlot.mtf.GetConfluenceBias(),
                                             pSlot.mtf.GetConfluenceSummary(),
                                             triggerData.TotalSwings(),
                                             triggerData.TotalZones(),
                                             triggerData.TotalOrderBlocks(),
                                             triggerData.TotalFVGs());
         }
      }
   }

   if(InpEnableMultiAsset && InpShowDashboard)
   {
      int n = ArraySize(g_slots);
      if(n > 0)
      {
         string          syms[];
         ENUM_TIMEFRAMES tfs[];
         ENUM_TREND_BIAS biases[];
         int             scores[];
         int             openPos[];
         bool            ready[];
         bool            mlOn[];

         ArrayResize(syms,    n);
         ArrayResize(tfs,     n);
         ArrayResize(biases,  n);
         ArrayResize(scores,  n);
         ArrayResize(openPos, n);
         ArrayResize(ready,   n);
         ArrayResize(mlOn,    n);

         for(int i = 0; i < n; i++)
         {
            CPortfolioSlot* s = g_slots[i];
            syms[i]    = s.config.symbol;
            tfs[i]     = s.config.triggerTF;
            biases[i]  = s.mtf.GetConfluenceBias();
            scores[i]  = s.mtf.GetConfluenceScore();
            openPos[i] = CountOpenPositions(s.config.symbol);
            ready[i]   = s.initialSyncReady;
            mlOn[i]    = s.config.useMLFilter;
         }

         bool hasMainDash = (g_primaryVisualSlotIdx >= 0);
         g_dashboard.UpdatePortfolioWatchlist(syms, tfs, biases, scores, openPos, ready, mlOn,
                                              CountOpenPositions(""), InpMaxTotalOpenPositions, hasMainDash);
      }
   }
}

void ProcessPortfolioCycle(const bool fromTimer)
{
   bool isTester = (MQLInfoInteger(MQL_TESTER) != 0);
   if(!isTester && TerminalInfoInteger(TERMINAL_CONNECTED) == 0)
      return; // Wait safely during temporary connection drops

   int slotCount = ArraySize(g_slots);
   for(int i = 0; i < slotCount; i++)
   {
      CPortfolioSlot* slot = g_slots[i];
      if(slot == NULL)
         continue;
      if(!slot.EnsureInitialized())
         continue;

      double atr = slot.GetCachedATR();

      // 1. Continuous Open-Trade Protection (Partial TP, Delayed BE, Trailing & Weekend Flatten)
      if(CountOpenPositions(slot.config.symbol) > 0 && atr > 0.0)
      {
         if(InpFlattenBeforeWeekend && g_spreadFilter.IsWeekendFlattenWindow(slot.config.symbol))
         {
            g_riskManager.CloseAllPositions(slot.config.symbol, InpMagicNumber, g_trade);
            continue;
         }
         if(slot.config.enableBreakEven || slot.config.enableTrailingStop || slot.config.enablePartialTP)
         {
            g_riskManager.ManageOpenPositions(slot.config.symbol, InpMagicNumber, g_trade, atr,
                                              slot.config.breakEvenAtrMult, slot.config.trailingStopAtrMult,
                                              slot.config.enableBreakEven, slot.config.enableTrailingStop,
                                              slot.config.breakEvenTriggerR, slot.config.breakEvenLockR,
                                              slot.config.enablePartialTP, slot.config.partialTriggerR,
                                              slot.config.partialFraction);
         }
      }

      // 2. Bar-Close & Async Catch-Up Synchronization Gate
      bool isNewBar = CUtilities::IsNewBar(slot.config.symbol, slot.config.triggerTF, slot.lastBarTime);
      bool shouldCatchUpSync = false;

      if(!slot.initialSyncReady && !isNewBar)
      {
         if(isTester)
         {
            if(slot.mtf.GetTriggerData().TotalSwings() >= 2)
               slot.initialSyncReady = true;
         }
         else
         {
            ulong nowMs = GetTickCount64();
            if((nowMs - slot.lastSyncRetryMs) >= 1000)
            {
               if(slot.mtf.IsReady())
               {
                  shouldCatchUpSync = true;
               }
               else if(slot.syncRetryCount < 30)
               {
                  slot.mtf.RequestHistorySync();
                  shouldCatchUpSync = true;
               }
            }
         }
      }

      if(!isNewBar && !shouldCatchUpSync)
         continue;

      if(!isTester)
         slot.lastSyncRetryMs = GetTickCount64();
      if(!slot.initialSyncReady)
         slot.syncRetryCount++;

      // 3. Synchronize 3-Tier MTF Pipeline (250 bars balances full SMC context with tester throughput)
      slot.mtf.SyncAllTiers(250);
      if(slot.mtf.IsReady() || (isTester && slot.mtf.GetTriggerData().TotalSwings() >= 2))
         slot.initialSyncReady = true;

      CMarketData* triggerData = slot.mtf.GetTriggerData();
      if(triggerData == NULL)
         continue;

      // 4. Update Visuals & Multi-Channel Alerts
      if(i == g_primaryVisualSlotIdx || InpEnableMultiAsset)
         RenderSlotVisuals(i);

      if(!slot.alertsPrimed)
      {
         if(slot.initialSyncReady)
         {
            g_alertManager.EvaluateMTFEvents(slot.config.symbol, slot.mtf, true);
            slot.alertsPrimed = true;
         }
      }
      else if(isNewBar)
      {
         g_alertManager.EvaluateMTFEvents(slot.config.symbol, slot.mtf, false);
      }

      // Execute new trade evaluations strictly on confirmed closed bar when MTF is synchronized
      if(!isNewBar || !slot.initialSyncReady)
         continue;

      // Refresh ATR in case bar just closed on first valid ATR bar
      if(atr <= 0.0)
         atr = slot.GetCachedATR();

      // 5. Production Hardening Safeguards (Portfolio Daily Loss Circuit Breaker)
      if(!g_riskManager.IsTradingPermitted(slot.config.symbol, InpMaxSpreadPips, InpMaxDailyDrawdownPct))
      {
         g_riskManager.CloseAllPositions("", InpMagicNumber, g_trade);
         return;
      }

      // Spread, Rollover & Friday Close Protection
      if(!g_spreadFilter.IsExecutionSafe(slot.config.symbol, atr, InpMaxSpreadAtrRatio))
         continue;

      // Per-Slot Active Trading Session Filter
      if(slot.config.useSessionFilter)
      {
         MqlDateTime dtNow;
         TimeToStruct(InpUseGmtRollover ? TimeGMT() : TimeCurrent(), dtNow);
         bool inSession = (slot.config.sessionStartHour < slot.config.sessionEndHour)
                          ? (dtNow.hour >= slot.config.sessionStartHour && dtNow.hour < slot.config.sessionEndHour)
                          : (dtNow.hour >= slot.config.sessionStartHour || dtNow.hour < slot.config.sessionEndHour);
         if(!inSession)
            continue;
      }

      // Economic Calendar Blackout Guard
      if(g_newsFilter.IsNewsBlackoutActive(slot.config.symbol))
         continue;

      // Terminal & EA Trading Permission Check
      if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0 || MQLInfoInteger(MQL_TRADE_ALLOWED) == 0)
         continue;

      // Per-Symbol & Total Portfolio Position Cap Checks
      if((CountOpenPositions(slot.config.symbol) + CountPendingOrders(slot.config.symbol)) >= InpMaxOpenPositions)
         continue;
      if(InpEnableMultiAsset && InpMaxTotalOpenPositions > 0)
      {
         if((CountOpenPositions("") + CountPendingOrders("")) >= InpMaxTotalOpenPositions)
            continue;
      }

      if(atr <= 0.0)
         continue;

      // 6. Evaluate 3-Tier Institutional Entry Signal
      SSignalSetup setup;
      if(!slot.signalGen.EvaluateBestSetup(slot.config.symbol, slot.mtf, atr, setup))
         continue;

      // Prevent duplicate execution on the same structural swing or bar
      if(setup.signalTime == slot.lastTradedSignalTime || slot.lastBarTime == slot.lastTradedBarTime)
         continue;

      // 6b. Native GBDT ML Setup Quality Filter (per-slot asset setting)
      double mlProb = 1.0, mlThresh = 0.0;
      g_mlFilter.SetEnabled(slot.config.useMLFilter);
      g_mlFilter.SetThresholdOverride(slot.config.mlMinProbability);
      if(slot.config.useMLFilter && !g_mlFilter.EvaluateSetup(slot.config.symbol, slot.mtf, atr, setup, mlProb, mlThresh))
         continue;

      // 7. Dynamic Risk Sizing & Resilient Order Execution (Market or FVG/OB Limit Retest)
      bool isBuy = (setup.direction == SIGNAL_BUY);
      double limitPrice = 0.0;
      bool placeLimit = false;
      if(slot.config.useLimitEntry &&
         slot.signalGen.SuggestLimitEntryPrice(slot.mtf, slot.config.symbol, isBuy, setup.entryPrice, atr, 1.5, limitPrice))
      {
         double riskDist = isBuy ? (limitPrice - setup.stopLoss) : (setup.stopLoss - limitPrice);
         double minDist  = atr * slot.config.minStopAtrMult;
         if(riskDist >= minDist)
            placeLimit = true;
      }

      double orderEntry = placeLimit ? limitPrice : setup.entryPrice;
      double lots = g_riskManager.CalculateLotSize(slot.config.symbol, orderEntry, setup.stopLoss, slot.config.riskPercent, isBuy);
      if(lots <= 0.0)
         continue;

      bool executed = false;
      if(placeLimit)
      {
         int tfSecs = PeriodSeconds(slot.config.triggerTF);
         if(tfSecs <= 0) tfSecs = 900;
         datetime expiry = TimeCurrent() + (datetime)(tfSecs * MathMax(1, slot.config.limitExpiryBars));
         executed = g_riskManager.ExecuteLimitOrderWithRetry(g_trade, slot.config.symbol, isBuy, lots,
                                                             orderEntry, setup.stopLoss, setup.takeProfit,
                                                             expiry, InpTradeComment, InpMaxOrderRetries, InpMaxSlippagePoints);
      }
      else
      {
         executed = g_riskManager.ExecuteOrderWithRetry(g_trade, slot.config.symbol, isBuy, lots,
                                                        setup.stopLoss, setup.takeProfit,
                                                        InpTradeComment, InpMaxOrderRetries, InpMaxSlippagePoints);
      }

      if(executed)
      {
         slot.lastTradedSignalTime = setup.signalTime;
         slot.lastTradedBarTime    = slot.lastBarTime;
         slot.PersistLastTradedTimes(InpMagicNumber, InpEnableMultiAsset);

         Print(StringFormat("[IMSF EA EXECUTED] %s %s %s%s #%I64u | Lots=%.2f | Entry=%.5f | SL=%.5f | TP=%.5f | %s%s",
                            slot.config.symbol,
                            CUtilities::PeriodToString(slot.config.triggerTF),
                            (isBuy ? "BUY" : "SELL"),
                            (placeLimit ? "_LIMIT" : ""),
                            g_trade.ResultOrder(),
                            lots,
                            orderEntry,
                            setup.stopLoss,
                            setup.takeProfit,
                            setup.reason,
                            (slot.config.useMLFilter ? StringFormat(" | ML=%.3f/%.3f", mlProb, mlThresh) : "")));
      }
   }
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("[IMSF EA v2.1] Initializing InstitutionalSMC Autonomous EA...");
   ReleaseAllSlots();

   // Disable GDI overhead automatically during non-visual Strategy Tester / Optimization
   bool isTester       = (MQLInfoInteger(MQL_TESTER) != 0);
   bool isOptimization = (MQLInfoInteger(MQL_OPTIMIZATION) != 0);
   bool isVisualTester = (MQLInfoInteger(MQL_VISUAL_MODE) != 0);
   g_visualsActive     = InpEnableVisuals && !isOptimization && (!isTester || isVisualTester);

   // Restore persisted daily drawdown baseline across restarts
   g_riskManager.InitPersistence(InpMagicNumber);

   // Configure Trade Executor
   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints((ulong)MathMax(1, InpMaxSlippagePoints));
   g_trade.SetTypeFillingBySymbol(_Symbol);

   // Configure Visuals
   g_objectManager.SetChartId(0);
   g_objectManager.SetPrefix(InpObjectNamePrefix);
   g_objectManager.SetEnabled(g_visualsActive);
   if(g_visualsActive)
   {
      g_objectManager.DeleteAllObjects();
      if(InpShowDashboard)
      {
         g_dashboard.Init(0, InpObjectNamePrefix + "DASH_", InpDashboardCorner, InpDashboardX, InpDashboardY, InpDashboardStartCollapsed);
         g_dashboard.DeleteAllObjects();
      }
   }

   // Configure Production Safeguards & Alerts
   g_spreadFilter.SetMaxSpreadPips(InpMaxSpreadPips);
   g_spreadFilter.SetRolloverFilter(InpRolloverFilter);
   g_spreadFilter.SetUseGMT(InpUseGmtRollover);
   int rollStartHour = InpUseGmtRollover ? InpRolloverUtcStartHour : InpRolloverStartHour;
   int rollEndHour   = InpUseGmtRollover ? InpRolloverUtcEndHour   : InpRolloverEndHour;
   g_spreadFilter.SetRolloverWindow(rollStartHour, InpRolloverStartMin, rollEndHour, InpRolloverEndMin);
   g_spreadFilter.SetWeekendGuard(InpFlattenBeforeWeekend, InpFridayCloseHour, 23);
   g_spreadFilter.SetBypassScheduleOnSynthetics(InpBypassFXGuardsOnSynthetics);

   g_newsFilter.SetEnabled(InpUseNewsFilter);
   g_newsFilter.SetBypassOnSynthetics(InpBypassFXGuardsOnSynthetics);
   g_newsFilter.SetPauseWindow(InpNewsPauseMinutes, InpNewsPauseMinutes);
   g_alertManager.ConfigureFromSettings();

   // Build Single-Symbol or Multi-Asset Portfolio Worker Slots
   if(!InpEnableMultiAsset)
   {
      SPortfolioSlotConfig cfg;
      BuildGlobalSlotConfig(cfg);
      if(cfg.triggerTF == PERIOD_CURRENT)
         cfg.triggerTF = (ENUM_TIMEFRAMES)_Period;
      cfg.rawToken   = _Symbol;
      cfg.symbol     = _Symbol;
      cfg.profileTag = "SingleChart";

      CPortfolioSlot* slot = new CPortfolioSlot();
      if(!slot.InitSlot(cfg, InpATRPeriod, InpMagicNumber, false))
      {
         delete slot;
         Print("[IMSF EA ERROR] Failed to initialize ATR/MTF slot for ", _Symbol);
         return(INIT_FAILED);
      }

      ArrayResize(g_slots, 1);
      g_slots[0] = slot;
      g_primaryVisualSlotIdx = 0;

      if(cfg.useMLFilter)
         Print(StringFormat("[IMSF ML] Enabled | Model=%s | Threshold=%.4f",
                            g_mlFilter.GetActiveModelName(cfg.symbol),
                            g_mlFilter.GetEffectiveThreshold(cfg.symbol)));
   }
   else
   {
      string tokens[];
      int tokCount = CPortfolioHelper::SplitPortfolioTokens(InpPortfolioSymbols, tokens);
      if(tokCount <= 0)
      {
         Print("[IMSF PORTFOLIO ERROR] InpPortfolioSymbols is empty while InpEnableMultiAsset=true.");
         return(INIT_FAILED);
      }

      for(int t = 0; t < tokCount; t++)
      {
         string rawSym = "";
         ENUM_TIMEFRAMES tfOver = PERIOD_CURRENT;
         CPortfolioHelper::ParsePortfolioEntry(tokens[t], rawSym, tfOver);

         string brokerSym = "";
         if(!CPortfolioHelper::ResolveBrokerSymbol(rawSym, brokerSym))
         {
            Print(StringFormat("[IMSF PORTFOLIO WARN] Symbol '%s' not found on broker; skipping.", rawSym));
            continue;
         }

         SPortfolioSlotConfig cfg;
         BuildGlobalSlotConfig(cfg);
         cfg.rawToken = tokens[t];
         cfg.symbol   = brokerSym;

         if(InpUseAssetPresetProfiles)
         {
            string key = CPortfolioHelper::CanonicalAssetKey(rawSym);
            if(key == CPortfolioHelper::TrimWhitespace(rawSym))
               key = CPortfolioHelper::CanonicalAssetKey(brokerSym);
            CPortfolioHelper::ApplyVerifiedProfile(key, tfOver, (ENUM_TIMEFRAMES)_Period, cfg);
         }
         else if(tfOver != PERIOD_CURRENT)
         {
            cfg.triggerTF = tfOver;
         }
         if(cfg.triggerTF == PERIOD_CURRENT)
            cfg.triggerTF = (ENUM_TIMEFRAMES)_Period;

         if(SlotPairExists(cfg.symbol, cfg.triggerTF))
         {
            Print(StringFormat("[IMSF PORTFOLIO WARN] Duplicate slot %s %s skipped.",
                               cfg.symbol, CUtilities::PeriodToString(cfg.triggerTF)));
            continue;
         }

         CPortfolioSlot* slot = new CPortfolioSlot();
         bool slotOk = slot.InitSlot(cfg, InpATRPeriod, InpMagicNumber, true);

         int idx = ArraySize(g_slots);
         ArrayResize(g_slots, idx + 1);
         g_slots[idx] = slot;

         if(cfg.symbol == _Symbol && (g_primaryVisualSlotIdx < 0 || cfg.triggerTF == (ENUM_TIMEFRAMES)_Period))
            g_primaryVisualSlotIdx = idx;

         Print(StringFormat("[IMSF PORTFOLIO] Slot[%d] %s %s (%s/%s/%s) | Profile=%s | ML=%s | Limit=%s | BE=%s | PTP=%s | Ready=%s",
                            idx,
                            cfg.symbol,
                            CUtilities::PeriodToString(cfg.triggerTF),
                            CUtilities::PeriodToString(cfg.macroTF),
                            CUtilities::PeriodToString(cfg.setupTF),
                            CUtilities::PeriodToString(cfg.triggerTF),
                            cfg.profileTag,
                            (cfg.useMLFilter ? "ON" : "OFF"),
                            (cfg.useLimitEntry ? "ON" : "OFF"),
                            (cfg.enableBreakEven ? "ON" : "OFF"),
                            (cfg.enablePartialTP ? "ON" : "OFF"),
                            (slotOk ? (slot.initialSyncReady ? "YES" : "PENDING_SYNC") : "DEFERRED_HISTORY")));
      }

      if(ArraySize(g_slots) == 0)
      {
         Print("[IMSF PORTFOLIO ERROR] No valid broker symbols could be initialized.");
         return(INIT_FAILED);
      }

      EventSetTimer(isTester ? 15 : 1);
   }

   for(int i = 0; i < ArraySize(g_slots); i++)
   {
      if(g_slots[i].initialSyncReady)
      {
         g_alertManager.EvaluateMTFEvents(g_slots[i].config.symbol, g_slots[i].mtf, true);
         g_slots[i].alertsPrimed = true;
      }
   }

   if(g_primaryVisualSlotIdx >= 0)
      RenderSlotVisuals(g_primaryVisualSlotIdx);
   else if(InpEnableMultiAsset)
      RenderSlotVisuals(0);

   if(!InpEnableMultiAsset && ArraySize(g_slots) > 0)
   {
      Print(StringFormat("[IMSF EA v2.1] Ready (Visuals=%s | Ready=%s | OpenPos=%d). %s",
                         (g_visualsActive ? "ON" : "HEADLESS"),
                         (g_slots[0].initialSyncReady ? "YES" : "PENDING_SYNC"),
                         CountOpenPositions(_Symbol),
                         g_slots[0].mtf.GetConfluenceSummary()));
   }
   else
   {
      Print(StringFormat("[IMSF EA v2.1] Multi-Asset Portfolio Ready (Slots=%d | Visuals=%s | MaxTotalOpen=%d).",
                         ArraySize(g_slots),
                         (g_visualsActive ? "ON" : "HEADLESS"),
                         InpMaxTotalOpenPositions));
   }

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(InpEnableMultiAsset)
      EventKillTimer();

   ReleaseAllSlots();

   if(g_visualsActive)
   {
      g_objectManager.DeleteAllObjects();
      if(InpShowDashboard)
         g_dashboard.DeleteAllObjects();
   }

   Print("[IMSF EA v2.1] Deinitialized cleanly. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick & timer functions                                    |
//+------------------------------------------------------------------+
void OnTick()
{
   ProcessPortfolioCycle(false);
}

void OnTimer()
{
   if(InpEnableMultiAsset)
      ProcessPortfolioCycle(true);
}

//+------------------------------------------------------------------+
//| Chart event function (Interactive Dashboard clicks)              |
//+------------------------------------------------------------------+
void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
{
   if(g_visualsActive && InpShowDashboard)
      g_dashboard.OnChartEvent(id, lparam, dparam, sparam);
}
//+------------------------------------------------------------------+
