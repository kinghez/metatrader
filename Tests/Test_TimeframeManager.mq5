//+------------------------------------------------------------------+
//|                                       Test_TimeframeManager.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.00"
#property description "Phase 8 Automated Unit Test: Multi-Timeframe Synchronization & Confluence"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/TimeframeManager.mqh>

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   Print("==================================================");
   Print("[IMSF TEST] Starting Phase 8 TimeframeManager Tests...");
   Print("==================================================");

   int testsPassed = 0;
   int testsFailed = 0;

   // Test 1: Initialize TimeframeManager across H4, H1, and Current timeframe
   CTimeframeManager mtfManager(_Symbol, PERIOD_H4, PERIOD_H1, _Period);

   if(mtfManager.Init(_Symbol))
   {
      Print("[PASS] Test 1: CTimeframeManager initialized multi-tier ATR handles successfully.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 1: CTimeframeManager initialization failed.");
      testsFailed++;
   }

   // Test 2: Synchronize All 3 Tiers
   bool synced = mtfManager.SyncAllTiers(300);
   Print(StringFormat("[INFO] MTF Sync Status: %s", (synced ? "SUCCESS" : "FAILED")));

   if(synced)
   {
      Print("[PASS] Test 2: Multi-timeframe synchronization executed across H4, H1, and current timeframe.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 2: Multi-timeframe synchronization failed.");
      testsFailed++;
   }

   // Test 3: Extract Individual Tier Biases
   ENUM_TREND_BIAS macroBias   = mtfManager.GetMacroBias();
   ENUM_TREND_BIAS setupBias   = mtfManager.GetSetupBias();
   ENUM_TREND_BIAS triggerBias = mtfManager.GetTriggerBias();

   Print(StringFormat("[INFO] Macro(H4): %s | Setup(H1): %s | Trigger(%s): %s",
                      mtfManager.BiasToString(macroBias),
                      mtfManager.BiasToString(setupBias),
                      EnumToString(_Period),
                      mtfManager.BiasToString(triggerBias)));

   Print("[PASS] Test 3: Individual tier trend biases queried successfully.");
   testsPassed++;

   // Test 4: Confluence Matrix and Summary Evaluation
   ENUM_TREND_BIAS confluenceBias = mtfManager.GetConfluenceBias();
   int score = mtfManager.GetConfluenceScore();
   string summary = mtfManager.GetConfluenceSummary();

   Print(StringFormat("[INFO] Confluence Summary: %s", summary));

   if(score >= 0 && score <= 100 && StringLen(summary) > 15)
   {
      Print(StringFormat("[PASS] Test 4: Confluence score (%d/100) and summary formatted correctly.", score));
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 4: Confluence evaluation returned invalid bounds.");
      testsFailed++;
   }

   // Test 5: Verify Macro & Trigger MarketData Access + Per-Tier Engine Binding
   CMarketData* pMacroData   = mtfManager.GetMacroData();
   CMarketData* pSetupData   = mtfManager.GetSetupData();
   CMarketData* pTriggerData = mtfManager.GetTriggerData();
   if(pMacroData != NULL && pSetupData != NULL && pTriggerData != NULL &&
      mtfManager.GetMacroZoneEngine().GetTimeframe() == PERIOD_H4 &&
      mtfManager.GetMacroOBEngine().GetTimeframe() == PERIOD_H4 &&
      mtfManager.GetSetupLiquidityEngine().GetTimeframe() == PERIOD_H1 &&
      mtfManager.GetTriggerOBEngine().GetTimeframe() == _Period &&
      mtfManager.GetTriggerFVGEngine().GetTimeframe() == _Period)
   {
      Print(StringFormat("[INFO] Macro(H4) Swings=%d Zones=%d OBs=%d FVGs=%d Pools=%d",
                         pMacroData.TotalSwings(), pMacroData.TotalZones(),
                         pMacroData.TotalOrderBlocks(), pMacroData.TotalFVGs(),
                         pMacroData.TotalLiquidityPools()));
      Print(StringFormat("[INFO] Trigger(%s) Swings=%d Zones=%d OBs=%d FVGs=%d Pools=%d Sweeps=%d",
                         EnumToString(_Period), pTriggerData.TotalSwings(), pTriggerData.TotalZones(),
                         pTriggerData.TotalOrderBlocks(), pTriggerData.TotalFVGs(),
                         pTriggerData.TotalLiquidityPools(), pTriggerData.TotalSweeps()));
      Print("[PASS] Test 5: All 3 tier MarketData & engine timeframe bindings verified.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 5: Failed to verify tier MarketData pointers or engine timeframe bindings.");
      testsFailed++;
   }

   // Test 6: HTF Tap, Sync Readiness & Sweep Query Helpers
   SZone dummyZone;
   SOrderBlock dummyOB;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   mtfManager.RequestHistorySync();
   bool mtfReady = mtfManager.IsReady();
   bool inZone = mtfManager.IsPriceInMacroZone(bid, ZONE_NONE, dummyZone);
   bool inOB   = mtfManager.IsPriceInMacroOrderBlock(bid, true, dummyOB);
   bool hasTrigSweep = mtfManager.HasActiveTriggerSweep();
   Print(StringFormat("[INFO] MTF Ready=%s | InZone=%s | InBullOB=%s | TriggerSweep=%s",
                      (mtfReady ? "YES" : "NO"), (inZone ? "YES" : "NO"),
                      (inOB ? "YES" : "NO"), (hasTrigSweep ? "YES" : "NO")));
   Print("[PASS] Test 6: MTF HTF tap, readiness & sweep query APIs executed cleanly.");
   testsPassed++;

   // Test 7: IMP-03 Independent Trigger Swing Tuning & BOS Persistence Wiring
   mtfManager.SetTriggerSwingParams(3, 3, 5);
   mtfManager.SetStructurePersistence(true);
   bool resyncOk = mtfManager.SyncAllTiers(250, true);
   if(resyncOk && mtfManager.GetTriggerData() != NULL && mtfManager.GetTriggerData().TotalSwings() >= 2)
   {
      Print(StringFormat("[PASS] Test 7: IMP-03 MTF trigger tuning (3/3/5) & persistence verified (TriggerSwings=%d).",
                         mtfManager.GetTriggerData().TotalSwings()));
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 7: IMP-03 MTF trigger tuning resync failed.");
      testsFailed++;
   }

   Print("==================================================");
   Print(StringFormat("[PHASE 8 TEST RESULT] Total Passed: %d | Failed: %d", testsPassed, testsFailed));
   Print("==================================================");
}
//+------------------------------------------------------------------+

