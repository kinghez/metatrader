//+------------------------------------------------------------------+
//|                                             Test_ZoneEngine.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.00"
#property description "Phase 6 Automated Unit Test: ZoneEngine Clustering, Mitigation & Scoring"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/ZoneEngine.mqh>

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   Print("==================================================");
   Print("[IMSF TEST] Starting Phase 6 ZoneEngine Tests...");
   Print("==================================================");

   int testsPassed = 0;
   int testsFailed = 0;

   CMarketData marketData;
   CZoneEngine zoneEngine(_Symbol, _Period, 1.0, 0.5, 20);

   datetime now = TimeCurrent();
   double refPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(refPrice <= 0.0) refPrice = 1.10000;
   double step = CUtilities::GetPipSize(_Symbol);
   if(step <= 0.0) step = 0.0001;

   // Anchor synthetic unmitigated supply above current price and demand below current price
   // High 1 & High 2 are 5 pips apart (< 1.0*ATR) -> should cluster into 1 Supply zone;
   // Low 1 & Low 2 remain well below current market so recent bars do not mitigate them.
   double high1 = refPrice + (500.0 * step);
   double high2 = high1 + (5.0 * step);
   double low1  = refPrice - (500.0 * step);
   double low2  = low1 + (100.0 * step);

   CSwingPoint* h1 = new CSwingPoint(now - 3600*10, high1, 10, SWING_HIGH, 15.0 * step); h1.SetConfirmed(true); marketData.AddSwing(h1);
   CSwingPoint* l1 = new CSwingPoint(now - 3600*8,  low1,  8,  SWING_LOW,  15.0 * step); l1.SetConfirmed(true); marketData.AddSwing(l1);
   CSwingPoint* h2 = new CSwingPoint(now - 3600*6,  high2, 6,  SWING_HIGH, 15.0 * step); h2.SetConfirmed(true); marketData.AddSwing(h2);
   CSwingPoint* l2 = new CSwingPoint(now - 3600*4,  low2,  4,  SWING_LOW,  15.0 * step); l2.SetConfirmed(true); marketData.AddSwing(l2);

   // Test 1: Zone Building
   bool built = zoneEngine.BuildZones(marketData, 200);
   int totalZones = marketData.TotalZones();
   Print(StringFormat("[INFO] Zone building complete. Total zones registered: %d", totalZones));

   if(built && totalZones > 0)
   {
      Print("[PASS] Test 1: Zone building executed successfully.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 1: Zone building failed or zero zones generated.");
      testsFailed++;
   }

   // Test 2: Clustering Verification
   // High 1 (1.1050) and High 2 (1.1055) are only 5 pips apart (less than 1.0*ATR), so they should merge!
   int supplyZonesCount = 0;
   for(int i = 0; i < totalZones; i++)
   {
      SZone z;
      if(marketData.GetZone(i, z) && z.type == ZONE_SUPPLY)
         supplyZonesCount++;
   }

   if(supplyZonesCount == 1)
   {
      Print("[PASS] Test 2: Adjacent supply swings successfully clustered into 1 consolidated zone.");
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 2: Clustering failed. Expected 1 consolidated supply zone, got %d.", supplyZonesCount));
      testsFailed++;
   }

   // Test 3: Nearest Zone Query & Zone Tap Detection
   SZone nearestDemand;
   bool foundDemand = zoneEngine.GetNearestZone(marketData, low1 + (300.0 * step), ZONE_DEMAND, nearestDemand);

   if(foundDemand && nearestDemand.type == ZONE_DEMAND && nearestDemand.strengthScore >= 20)
   {
      Print(StringFormat("[PASS] Test 3: Nearest demand zone located: Top=%.5f, Bottom=%.5f, Score=%d/100.",
                         nearestDemand.topPrice, nearestDemand.bottomPrice, nearestDemand.strengthScore));
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 3: Failed to query nearest demand zone.");
      testsFailed++;
   }

   SZone tappedZone;
   bool insideHit  = foundDemand && zoneEngine.IsPriceInZone(marketData, nearestDemand.meanPrice, ZONE_DEMAND, tappedZone);
   bool outsideHit = zoneEngine.IsPriceInZone(marketData, 999.0, ZONE_NONE, tappedZone);
   if(insideHit && !outsideHit)
   {
      Print("[PASS] Test 4: IsPriceInZone() accurately detects active zone taps and rejects out-of-range prices.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 4: IsPriceInZone() validation failed.");
      testsFailed++;
   }

   // Cleanup
   marketData.ClearAll();

   Print("==================================================");
   Print(StringFormat("[PHASE 6 TEST RESULT] Total Passed: %d | Failed: %d", testsPassed, testsFailed));
   Print("==================================================");
}
//+------------------------------------------------------------------+

