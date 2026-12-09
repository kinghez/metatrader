//+------------------------------------------------------------------+
//|                                          InstitutionalSMC_EA.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "2.00"
#property description "Institutional Market Structure Framework (IMSF) - Autonomous Production EA"
#property strict

#include <Trade\Trade.mqh>

//--- Include Complete Framework Suite
#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/TimeframeManager.mqh>
#include <SMC/SignalGenerator.mqh>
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
input bool            InpFlattenBeforeWeekend= true;            // Close Open Trades Before Weekend Gap (Fri 20:45)
input int             InpFridayCloseHour     = 17;              // Friday No-New-Entry Hour (UTC)
input bool            InpUseSessionFilter    = false;           // Restrict Entries to Active Session Hours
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

//--- Global Engine Instances
CTrade            g_trade;
CTimeframeManager g_mtfManager;
CSignalGenerator  g_signalGenerator;
CMLFilter         g_mlFilter;
CRiskManager      g_riskManager;
CSpreadFilter     g_spreadFilter;
CNewsFilter       g_newsFilter;
CAlertManager     g_alertManager;
CObjectManager    g_objectManager;
CDashboard        g_dashboard;

//--- Runtime & Persistence State
int               g_atrHandle            = INVALID_HANDLE;
datetime          g_lastBarTime          = 0;
datetime          g_lastTradedSignalTime = 0;
datetime          g_lastTradedBarTime    = 0;
bool              g_visualsActive        = false;
bool              g_initialSyncReady     = false;
bool              g_alertsPrimed         = false;
ulong             g_lastSyncRetryMs      = 0;
int               g_syncRetryCount       = 0;

string LastSignalVarName()
{
   return StringFormat("IMSF_LASTSIG_%s_%I64u", _Symbol, InpMagicNumber);
}

void PersistLastTradedTimes()
{
   GlobalVariableSet(LastSignalVarName(), (double)g_lastTradedSignalTime);
}

void RestorePersistentState()
{
   g_riskManager.InitPersistence(InpMagicNumber);

   string sigVar = LastSignalVarName();
   if(GlobalVariableCheck(sigVar))
      g_lastTradedSignalTime = (datetime)GlobalVariableGet(sigVar);
}

double GetCachedATR()
{
   if(g_atrHandle == INVALID_HANDLE || BarsCalculated(g_atrHandle) <= 1)
      return 0.0;

   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(g_atrHandle, 0, 1, 1, buf) > 0)
   {
      if(buf[0] > 0.0 && buf[0] != EMPTY_VALUE && MathIsValidNumber(buf[0]))
         return buf[0];
   }
   return 0.0;
}

int CountOpenPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetSymbol(i) == _Symbol && PositionGetInteger(POSITION_MAGIC) == (long)InpMagicNumber)
         count++;
   }
   return count;
}

int CountPendingOrders()
{
   int count = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket > 0 &&
         OrderGetString(ORDER_SYMBOL) == _Symbol &&
         OrderGetInteger(ORDER_MAGIC) == (long)InpMagicNumber)
      {
         count++;
      }
   }
   return count;
}

void RenderEAVisuals(CMarketData &triggerData)
{
   if(!g_visualsActive)
      return;

   g_objectManager.ClearAnalysisObjects();
   g_objectManager.RenderAllZones(triggerData);
   g_objectManager.RenderAllOrderBlocks(triggerData);
   g_objectManager.RenderAllFVGs(triggerData);
   g_objectManager.RenderAllLiquidityPools(triggerData);
   g_objectManager.RenderAllSweeps(triggerData);
   g_objectManager.RenderAllSwings(triggerData);

   if(InpShowDashboard)
   {
      g_dashboard.UpdateFromEngines(_Symbol, _Period, g_mtfManager, triggerData,
                                    &g_riskManager, &g_spreadFilter, &g_newsFilter,
                                    CountOpenPositions());
   }
   else
   {
      g_objectManager.DrawTrendBiasHUD(g_mtfManager.GetConfluenceBias(),
                                       g_mtfManager.GetConfluenceSummary(),
                                       triggerData.TotalSwings(),
                                       triggerData.TotalZones(),
                                       triggerData.TotalOrderBlocks(),
                                       triggerData.TotalFVGs());
   }
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("[IMSF EA v2.0] Initializing InstitutionalSMC Autonomous EA...");

   // Disable GDI overhead automatically during non-visual Strategy Tester / Optimization
   bool isTester       = (MQLInfoInteger(MQL_TESTER) != 0);
   bool isOptimization = (MQLInfoInteger(MQL_OPTIMIZATION) != 0);
   bool isVisualTester = (MQLInfoInteger(MQL_VISUAL_MODE) != 0);
   g_visualsActive     = InpEnableVisuals && !isOptimization && (!isTester || isVisualTester);

   g_lastBarTime       = 0;
   g_lastTradedBarTime = 0;
   g_initialSyncReady  = false;
   g_alertsPrimed      = false;
   g_lastSyncRetryMs   = 0;
   g_syncRetryCount    = 0;

   // Restore persisted daily drawdown state and last traded signal across restarts
   RestorePersistentState();

   // Configure Trade Executor
   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints((ulong)MathMax(1, InpMaxSlippagePoints));
   g_trade.SetTypeFillingBySymbol(_Symbol);

   // Persistent ATR Handle (zero per-tick handle allocation)
   g_atrHandle = iATR(_Symbol, _Period, InpATRPeriod);
   if(g_atrHandle == INVALID_HANDLE)
   {
      Print("[IMSF EA ERROR] Failed to create ATR indicator handle.");
      return(INIT_FAILED);
   }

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

   g_newsFilter.SetEnabled(InpUseNewsFilter);
   g_newsFilter.SetPauseWindow(InpNewsPauseMinutes, InpNewsPauseMinutes);
   g_alertManager.ConfigureFromSettings();

   // Configure 3-Tier Signal Generator
   g_signalGenerator.SetMinRiskReward(InpMinRiskRewardRatio);
   g_signalGenerator.SetMinConfluenceScore(InpMinConfluenceScore);
   g_signalGenerator.SetSlAtrBuffer(InpSlAtrBuffer);
   g_signalGenerator.SetFvgProximityAtr(InpFvgProximityAtr);
   g_signalGenerator.SetStopAtrBounds(InpMinStopAtrMult, 5.0);
   g_signalGenerator.SetRequireHTFPOI(InpRequireHTFPOI);
   g_signalGenerator.SetRequireSetupAlignment(InpRequireSetupHarmony);
   g_signalGenerator.SetRequireFVGOnly(InpRequireFVGMitigation);
   g_signalGenerator.SetRequireFVGOrSweep(true);
   g_signalGenerator.SetRequireSweepOrCHoCH(InpRequireSweepOrCHoCH);
   g_signalGenerator.SetRequireRejectionCandle(InpRequireCandleConfirm);
   g_signalGenerator.SetMaxTriggerBodyAtr(InpMaxTriggerBodyAtr);

   g_mlFilter.SetEnabled(InpUseMLFilter);
   g_mlFilter.SetThresholdOverride(InpMLMinProbability);
   if(InpUseMLFilter)
      Print(StringFormat("[IMSF ML] Enabled | Model=%s | Threshold=%.4f",
                         g_mlFilter.GetActiveModelName(_Symbol),
                         g_mlFilter.GetEffectiveThreshold(_Symbol)));

   // Configure Multi-Timeframe Engine
   g_mtfManager.SetTimeframes(InpMacroTimeframe, InpSetupTimeframe, InpTriggerTimeframe);
   g_mtfManager.SetTriggerSwingParams(InpTriggerSwingLeft, InpTriggerSwingRight, InpTriggerMinSwingBars);
   g_mtfManager.SetStructurePersistence(InpPersistBiasOnRange);
   if(!g_mtfManager.Init(_Symbol))
   {
      Print("[IMSF EA ERROR] Failed to initialize TimeframeManager.");
      return(INIT_FAILED);
   }

   g_mtfManager.RequestHistorySync();
   g_mtfManager.SyncAllTiers(250);
   CMarketData* triggerData = g_mtfManager.GetTriggerData();
   g_initialSyncReady = g_mtfManager.IsReady() || (isTester && triggerData != NULL && triggerData.TotalSwings() >= 2);

   if(triggerData != NULL)
      RenderEAVisuals(*triggerData);

   if(g_initialSyncReady)
   {
      g_alertManager.EvaluateMTFEvents(_Symbol, g_mtfManager, true);
      g_alertsPrimed = true;
   }

   Print(StringFormat("[IMSF EA v2.0] Ready (Visuals=%s | Ready=%s | OpenPos=%d). %s",
                      (g_visualsActive ? "ON" : "HEADLESS"),
                      (g_initialSyncReady ? "YES" : "PENDING_SYNC"),
                      CountOpenPositions(),
                      g_mtfManager.GetConfluenceSummary()));

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_atrHandle != INVALID_HANDLE)
   {
      IndicatorRelease(g_atrHandle);
      g_atrHandle = INVALID_HANDLE;
   }

   if(g_visualsActive)
   {
      g_objectManager.DeleteAllObjects();
      if(InpShowDashboard)
         g_dashboard.DeleteAllObjects();
   }

   Print("[IMSF EA v2.0] Deinitialized cleanly. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   bool isTester = (MQLInfoInteger(MQL_TESTER) != 0);
   if(!isTester && TerminalInfoInteger(TERMINAL_CONNECTED) == 0)
      return; // Wait safely during temporary connection drops

   double atr = GetCachedATR();

   // 1. Continuous Tick-Level Position Management (R-Safe Break-Even & Trailing Stop)
   if(CountOpenPositions() > 0 && atr > 0.0)
   {
      if(InpFlattenBeforeWeekend && g_spreadFilter.IsWeekendFlattenWindow())
      {
         g_riskManager.CloseAllPositions(_Symbol, InpMagicNumber, g_trade);
         return;
      }
      if(InpEnableBreakEven || InpEnableTrailingStop || InpEnablePartialTP)
      {
         g_riskManager.ManageOpenPositions(_Symbol, InpMagicNumber, g_trade, atr,
                                           InpBreakEvenAtrMult, InpTrailingStopAtrMult,
                                           InpEnableBreakEven, InpEnableTrailingStop,
                                           InpBreakEvenTriggerR, InpBreakEvenLockR,
                                           InpEnablePartialTP, InpPartialTriggerR, InpPartialFraction);
      }
   }

   // 2. Bar-Close & Async Catch-Up Synchronization Gate
   bool isNewBar = CUtilities::IsNewBar(_Symbol, _Period, g_lastBarTime);
   bool shouldCatchUpSync = false;

   if(!g_initialSyncReady && !isNewBar)
   {
      if(isTester)
      {
         // In Strategy Tester, avoid wall-clock GetTickCount64() overhead on every tick
         if(g_mtfManager.GetTriggerData().TotalSwings() >= 2)
            g_initialSyncReady = true;
      }
      else
      {
         ulong nowMs = GetTickCount64();
         if((nowMs - g_lastSyncRetryMs) >= 1000)
         {
            if(g_mtfManager.IsReady())
            {
               shouldCatchUpSync = true;
            }
            else if(g_syncRetryCount < 30)
            {
               g_mtfManager.RequestHistorySync();
               shouldCatchUpSync = true;
            }
         }
      }
   }

   if(!isNewBar && !shouldCatchUpSync)
      return;

   if(!isTester)
      g_lastSyncRetryMs = GetTickCount64();
   if(!g_initialSyncReady)
      g_syncRetryCount++;

   // 3. Synchronize 3-Tier MTF Pipeline (250 bars balances full SMC context with tester throughput)
   g_mtfManager.SyncAllTiers(250);
   if(g_mtfManager.IsReady() || (isTester && g_mtfManager.GetTriggerData().TotalSwings() >= 2))
      g_initialSyncReady = true;

   CMarketData* triggerData = g_mtfManager.GetTriggerData();
   if(triggerData == NULL)
      return;

   // 4. Update Visuals & Multi-Channel Alerts
   RenderEAVisuals(*triggerData);

   if(!g_alertsPrimed)
   {
      if(g_initialSyncReady)
      {
         g_alertManager.EvaluateMTFEvents(_Symbol, g_mtfManager, true);
         g_alertsPrimed = true;
      }
   }
   else if(isNewBar)
   {
      g_alertManager.EvaluateMTFEvents(_Symbol, g_mtfManager, false);
   }

   // Execute new trade evaluations strictly on confirmed closed bar when MTF is synchronized
   if(!isNewBar || !g_initialSyncReady)
      return;

   // 5. Production Hardening Safeguards (Daily Loss Circuit Breaker)
   if(!g_riskManager.IsTradingPermitted(_Symbol, InpMaxSpreadPips, InpMaxDailyDrawdownPct))
   {
      g_riskManager.CloseAllPositions(_Symbol, InpMagicNumber, g_trade);
      return;
   }

   // Spread, Rollover & Friday Close Protection
   if(!g_spreadFilter.IsExecutionSafe(_Symbol, atr, InpMaxSpreadAtrRatio))
      return;

   // Optional Active Trading Session Filter
   if(InpUseSessionFilter)
   {
      MqlDateTime dtNow;
      TimeToStruct(InpUseGmtRollover ? TimeGMT() : TimeCurrent(), dtNow);
      bool inSession = (InpSessionStartHour < InpSessionEndHour)
                       ? (dtNow.hour >= InpSessionStartHour && dtNow.hour < InpSessionEndHour)
                       : (dtNow.hour >= InpSessionStartHour || dtNow.hour < InpSessionEndHour);
      if(!inSession)
         return;
   }

   // Economic Calendar Blackout Guard
   if(g_newsFilter.IsNewsBlackoutActive(_Symbol))
      return;

   // Terminal & EA Trading Permission Check
   if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0 || MQLInfoInteger(MQL_TRADE_ALLOWED) == 0)
      return;

   // Position & Pending Order Cap Check
   if((CountOpenPositions() + CountPendingOrders()) >= InpMaxOpenPositions)
      return;

   if(atr <= 0.0)
      return;

   // 6. Evaluate 3-Tier Institutional Entry Signal
   SSignalSetup setup;
   if(!g_signalGenerator.EvaluateBestSetup(_Symbol, g_mtfManager, atr, setup))
      return;

   // Prevent duplicate execution on the same structural swing or bar
   if(setup.signalTime == g_lastTradedSignalTime || g_lastBarTime == g_lastTradedBarTime)
      return;

   // 6b. Native GBDT ML Setup Quality Filter (optional gate)
   double mlProb = 1.0, mlThresh = 0.0;
   if(InpUseMLFilter && !g_mlFilter.EvaluateSetup(_Symbol, g_mtfManager, atr, setup, mlProb, mlThresh))
      return;

   // 7. Dynamic Risk Sizing & Resilient Order Execution (Market or FVG/OB Limit Retest)
   bool isBuy = (setup.direction == SIGNAL_BUY);
   double limitPrice = 0.0;
   bool placeLimit = false;
   if(InpUseLimitEntry &&
      g_signalGenerator.SuggestLimitEntryPrice(g_mtfManager, _Symbol, isBuy, setup.entryPrice, atr, 1.5, limitPrice))
   {
      double riskDist = isBuy ? (limitPrice - setup.stopLoss) : (setup.stopLoss - limitPrice);
      double minDist  = atr * InpMinStopAtrMult;
      if(riskDist >= minDist)
         placeLimit = true;
   }

   double orderEntry = placeLimit ? limitPrice : setup.entryPrice;
   double lots = g_riskManager.CalculateLotSize(_Symbol, orderEntry, setup.stopLoss, InpRiskPercent, isBuy);
   if(lots <= 0.0)
      return;

   bool executed = false;
   if(placeLimit)
   {
      int tfSecs = PeriodSeconds(_Period);
      if(tfSecs <= 0) tfSecs = 900;
      datetime expiry = TimeCurrent() + (datetime)(tfSecs * MathMax(1, InpLimitExpiryBars));
      executed = g_riskManager.ExecuteLimitOrderWithRetry(g_trade, _Symbol, isBuy, lots,
                                                          orderEntry, setup.stopLoss, setup.takeProfit,
                                                          expiry, InpTradeComment, InpMaxOrderRetries, InpMaxSlippagePoints);
   }
   else
   {
      executed = g_riskManager.ExecuteOrderWithRetry(g_trade, _Symbol, isBuy, lots,
                                                     setup.stopLoss, setup.takeProfit,
                                                     InpTradeComment, InpMaxOrderRetries, InpMaxSlippagePoints);
   }

   if(executed)
   {
      g_lastTradedSignalTime = setup.signalTime;
      g_lastTradedBarTime    = g_lastBarTime;
      PersistLastTradedTimes();

      Print(StringFormat("[IMSF EA EXECUTED] %s%s #%I64u | Lots=%.2f | Entry=%.5f | SL=%.5f | TP=%.5f | %s%s",
                         (isBuy ? "BUY" : "SELL"),
                         (placeLimit ? "_LIMIT" : ""),
                         g_trade.ResultOrder(),
                         lots,
                         orderEntry,
                         setup.stopLoss,
                         setup.takeProfit,
                         setup.reason,
                         (InpUseMLFilter ? StringFormat(" | ML=%.3f/%.3f", mlProb, mlThresh) : "")));
   }
}

//+------------------------------------------------------------------+
//| Chart event function (Interactive Dashboard clicks)             |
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
