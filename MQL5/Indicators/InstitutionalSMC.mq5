//+------------------------------------------------------------------+
//|                                             InstitutionalSMC.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.20"
#property description "Institutional Market Structure Framework (IMSF) - MTF & Alert Suite"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0
#property strict

//--- Include Framework Core
#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/TimeframeManager.mqh>
#include <SMC/ObjectManager.mqh>
#include <SMC/Dashboard.mqh>
#include <SMC/AlertManager.mqh>

//--- Global Engine Instances
CTimeframeManager g_mtfManager;
CObjectManager    g_objectManager;
CDashboard        g_dashboard;
CAlertManager     g_alertManager;
datetime          g_lastBarTime      = 0;
bool              g_initialSyncReady = false;
bool              g_alertsPrimed     = false;
bool              g_hasCalculatedOnce= false;
ulong             g_lastSyncRetryMs  = 0;
int               g_syncRetryCount   = 0;

//+------------------------------------------------------------------+
//| Helper: Renders all chart overlays and HUD from active state     |
//+------------------------------------------------------------------+
void RenderChartVisuals(CMarketData &triggerData)
{
   g_objectManager.ClearAnalysisObjects();
   g_objectManager.RenderAllZones(triggerData);
   g_objectManager.RenderAllOrderBlocks(triggerData);
   g_objectManager.RenderAllFVGs(triggerData);
   g_objectManager.RenderAllLiquidityPools(triggerData);
   g_objectManager.RenderAllSweeps(triggerData);
   g_objectManager.RenderAllSwings(triggerData);

   if(InpShowDashboard)
   {
      g_dashboard.UpdateFromEngines(_Symbol, _Period, g_mtfManager, triggerData);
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
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("[IMSF] Initializing Institutional Market Structure Framework (v1.2.0 - MTF & Alert Suite)...");
   g_lastBarTime       = 0;
   g_initialSyncReady  = false;
   g_alertsPrimed      = false;
   g_hasCalculatedOnce = false;
   g_lastSyncRetryMs   = 0;
   g_syncRetryCount    = 0;

   // 1. Configure Presentation & Alert Engines
   g_objectManager.SetChartId(0);
   g_objectManager.SetPrefix(InpObjectNamePrefix);
   g_objectManager.DeleteAllObjects();

   g_alertManager.ConfigureFromSettings();

   if(InpShowDashboard)
   {
      g_dashboard.Init(0, InpObjectNamePrefix + "DASH_", InpDashboardCorner, InpDashboardX, InpDashboardY, InpDashboardStartCollapsed);
      g_dashboard.DeleteAllObjects();
   }

   // 2. Initialize 3-Tier Multi-Timeframe Synchronization Engine (H4, H1, Current)
   if(!g_mtfManager.Init(_Symbol))
   {
      Print("[IMSF ERROR] Failed to initialize TimeframeManager ATR handles.");
      return(INIT_FAILED);
   }

   // 3. Initial Synchronization Across All Tiers
   g_mtfManager.RequestHistorySync();
   g_mtfManager.SyncAllTiers(400);
   g_initialSyncReady = g_mtfManager.IsReady();

   CMarketData* triggerData = g_mtfManager.GetTriggerData();

   // 4. Render Visuals & Prime Alert Baseline Silently (avoid stale startup spam)
   if(triggerData != NULL)
      RenderChartVisuals(*triggerData);

   if(g_initialSyncReady)
   {
      g_alertManager.EvaluateMTFEvents(_Symbol, g_mtfManager, true);
      g_alertsPrimed = true;
   }

   Print(StringFormat("[IMSF] MTF Suite Initialized. Ready=%s | Confluence: %s",
                      (g_initialSyncReady ? "YES" : "PENDING_SYNC"),
                      g_mtfManager.GetConfluenceSummary()));

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   g_objectManager.DeleteAllObjects();
   if(InpShowDashboard)
      g_dashboard.DeleteAllObjects();
   Print("[IMSF] Deinitialized Institutional Market Structure Framework. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(rates_total < (InpSwingLeftBars + InpSwingRightBars + 20))
      return(0);

   bool isNewBar = CUtilities::IsNewBar(_Symbol, _Period, g_lastBarTime);
   bool shouldCatchUpSync = false;

   // Re-sync if chart history reloaded after initial pass
   if(prev_calculated == 0 && g_hasCalculatedOnce)
   {
      g_initialSyncReady = false;
      g_alertsPrimed     = false;
      g_syncRetryCount   = 0;
      shouldCatchUpSync  = true;
   }
   else if(!g_initialSyncReady && !isNewBar)
   {
      ulong nowMs = GetTickCount64();
      if(g_mtfManager.IsReady())
      {
         shouldCatchUpSync = true;
      }
      else if(g_syncRetryCount < 30 && (nowMs - g_lastSyncRetryMs) >= 1000)
      {
         g_mtfManager.RequestHistorySync();
         shouldCatchUpSync = true;
      }
   }

   // Event-driven: Execute on closed candle or when async MTF history & iATR become ready
   if(isNewBar || shouldCatchUpSync)
   {
      g_lastSyncRetryMs = GetTickCount64();
      if(!g_initialSyncReady)
         g_syncRetryCount++;

      // 1. Refresh 3-Tier MTF Synchronization Pipeline
      g_mtfManager.SyncAllTiers(400);

      if(g_mtfManager.IsReady())
         g_initialSyncReady = true;

      CMarketData* triggerData = g_mtfManager.GetTriggerData();

      // 2. Render Chart Objects & Confluence HUD
      if(triggerData != NULL)
         RenderChartVisuals(*triggerData);

      // 3. Evaluate & Dispatch Rate-Limited Multi-Channel Alerts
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
   }

   g_hasCalculatedOnce = true;
   return(rates_total);
}

//+------------------------------------------------------------------+
//| Chart event function (Interactive Dashboard clicks)             |
//+------------------------------------------------------------------+
void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
{
   if(InpShowDashboard)
      g_dashboard.OnChartEvent(id, lparam, dparam, sparam);
}
//+------------------------------------------------------------------+
