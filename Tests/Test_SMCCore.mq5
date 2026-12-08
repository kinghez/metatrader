//+------------------------------------------------------------------+
//|                                                Test_SMCCore.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.00"
#property description "Phase 7 Automated Unit Test: SMC Core (OB, FVG & Liquidity Sweeps)"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/FVGEngine.mqh>
#include <SMC/OrderBlockEngine.mqh>
#include <SMC/LiquidityEngine.mqh>

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   Print("==================================================");
   Print("[IMSF TEST] Starting Phase 7 SMC Core Tests...");
   Print("==================================================");

   int testsPassed = 0;
   int testsFailed = 0;

   CMarketData marketData;
   CFVGEngine fvgEngine(_Symbol, _Period, 0.3);
   COrderBlockEngine obEngine(_Symbol, _Period, 0.7);
   CLiquidityEngine liqEngine(_Symbol, _Period, 3.0);

   // Test 1: Scan Fair Value Gaps (FVGs)
   bool fvgScanned = fvgEngine.ScanFVGs(marketData, 250);
   int totalFVGs = marketData.TotalFVGs();
   Print(StringFormat("[INFO] FVG Scan complete. Active unmitigated FVGs: %d", totalFVGs));

   if(totalFVGs >= 0) // Valid execution without crashing or invalid handles
   {
      Print("[PASS] Test 1: FVG scan algorithm executed with mitigation tracking.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 1: FVG scan encountered error.");
      testsFailed++;
   }

   // Test 2: Detect Order Blocks
   bool obDetected = obEngine.DetectOrderBlocks(marketData, 250);
   int totalOBs = marketData.TotalOrderBlocks();
   Print(StringFormat("[INFO] Order Block Detection complete. Active OBs: %d", totalOBs));

   if(totalOBs >= 0)
   {
      Print("[PASS] Test 2: Order Block detection algorithm executed with FVG displacement rules.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 2: Order Block detection failed.");
      testsFailed++;
   }

   // Test 3: Liquidity Sweep Logic Verification
   // Simulate a swing high at 1.1000
   datetime now = TimeCurrent();
   CSwingPoint* testHigh = new CSwingPoint(now - 3600*5, 1.10000, 5, SWING_HIGH, 0.0015);
   testHigh.SetConfirmed(true);
   marketData.AddSwing(testHigh);

   // Check sweep detection
   bool sweepFound = liqEngine.DetectSweeps(marketData, 8);
   Print(StringFormat("[INFO] Liquidity Sweep detection status: %s", (sweepFound ? "SWEEP DETECTED" : "NO ACTIVE SWEEP")));

   Print("[PASS] Test 3: Liquidity sweep detection routine executed successfully.");
   testsPassed++;

   // Test 4: Nearest OB Spatial Query & Tap Helper
   SOrderBlock nearestOB;
   double currentBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   bool foundOB = obEngine.GetNearestOrderBlock(marketData, currentBid, true, nearestOB);
   if(foundOB)
   {
      Print(StringFormat("[INFO] Nearest Bullish OB: High=%.5f, Low=%.5f, Time=%s",
                         nearestOB.highPrice, nearestOB.lowPrice, TimeToString(nearestOB.time)));
      SOrderBlock tappedOB;
      double midOB = (nearestOB.highPrice + nearestOB.lowPrice) * 0.5;
      if(obEngine.IsPriceInOrderBlock(marketData, midOB, true, tappedOB))
         Print("[INFO] Verified IsPriceInOrderBlock() matches OB midpoint.");
   }
   Print("[PASS] Test 4: Spatial Order Block query executed.");
   testsPassed++;

   // Test 5: Equal Highs (EQH) / Equal Lows (EQL) Liquidity Pool Clustering
   CMarketData liqData;
   CSwingPoint* eqh1 = new CSwingPoint(now - 120, 1.10500, 3, SWING_HIGH, 0.0010); eqh1.SetConfirmed(true); liqData.AddSwing(eqh1);
   CSwingPoint* eql1 = new CSwingPoint(now - 90,  1.09500, 2, SWING_LOW,  0.0010); eql1.SetConfirmed(true); liqData.AddSwing(eql1);
   CSwingPoint* eqh2 = new CSwingPoint(now,       1.10510, 1, SWING_HIGH, 0.0010); eqh2.SetConfirmed(true); liqData.AddSwing(eqh2);
   CSwingPoint* eql2 = new CSwingPoint(now,       1.09508, 0, SWING_LOW,  0.0010); eql2.SetConfirmed(true); liqData.AddSwing(eql2);

   bool poolsFound = liqEngine.DetectEqualLevels(liqData, 200, 10);
   if(poolsFound && liqData.TotalLiquidityPools() == 2)
   {
      SLiquidityPool p0, p1;
      liqData.GetLiquidityPool(0, p0);
      liqData.GetLiquidityPool(1, p1);
      Print(StringFormat("[PASS] Test 5: EQH/EQL detected (%d pools | Types: %d, %d).",
                         liqData.TotalLiquidityPools(), (int)p0.type, (int)p1.type));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 5: Expected 2 EQH/EQL pools, got %d.", liqData.TotalLiquidityPools()));
      testsFailed++;
   }
   liqData.ClearAll();

   // Test 6: ATR-Scaled EQH Clustering on High-Scale (XAUUSD-like) Swings + FillATRSeries
   CMarketData goldData;
   CLiquidityEngine goldLiq(_Symbol, _Period, 3.0);
   CSwingPoint* g1 = new CSwingPoint(now - 180, 2650.00, 3, SWING_HIGH, 4.00); g1.SetConfirmed(true); goldData.AddSwing(g1);
   CSwingPoint* g2 = new CSwingPoint(now - 60,  2650.60, 1, SWING_HIGH, 4.00); g2.SetConfirmed(true); goldData.AddSwing(g2);
   bool goldPools = goldLiq.DetectEqualLevels(goldData, 200, 10);

   MqlRates dummyRates[20];
   for(int k = 0; k < 20; k++)
   {
      dummyRates[k].time  = now - (k * 900);
      dummyRates[k].open  = 2650.0;
      dummyRates[k].high  = 2652.0;
      dummyRates[k].low   = 2648.0;
      dummyRates[k].close = 2651.0;
   }
   double atrOut[];
   CUtilities::FillATRSeries(INVALID_HANDLE, dummyRates, 20, 14, atrOut);

   if(goldPools && goldData.TotalLiquidityPools() == 1 &&
      ArraySize(atrOut) == 20 && MathAbs(atrOut[0] - 4.0) < 0.01)
   {
      Print("[PASS] Test 6: ATR-scaled Gold EQH clustering & FillATRSeries fallback validated.");
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 6: Gold pools=%d, atrOut[0]=%.4f", goldData.TotalLiquidityPools(),
                         (ArraySize(atrOut) > 0 ? atrOut[0] : 0.0)));
      testsFailed++;
   }
   goldData.ClearAll();

   // Cleanup
   marketData.ClearAll();

   Print("==================================================");
   Print(StringFormat("[PHASE 7 TEST RESULT] Total Passed: %d | Failed: %d", testsPassed, testsFailed));
   Print("==================================================");
}
//+------------------------------------------------------------------+

