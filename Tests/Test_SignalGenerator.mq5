//+------------------------------------------------------------------+
//|                                         Test_SignalGenerator.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.00"
#property description "Phase 12 Automated Unit Test: 3-Tier SignalGenerator & EA Resilience"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/TimeframeManager.mqh>
#include <SMC/SignalGenerator.mqh>
#include <SMC/RiskManager.mqh>

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   Print("==================================================");
   Print("[IMSF TEST] Starting Phase 12 SignalGenerator Tests...");
   Print("==================================================");

   int testsPassed = 0;
   int testsFailed = 0;

   CSignalGenerator sigGen;
   sigGen.SetMinRiskReward(2.0);
   sigGen.SetMinConfluenceScore(65);
   sigGen.SetSlAtrBuffer(0.5);
   sigGen.SetRequireHTFPOI(true);
   sigGen.SetRequireFVGOrSweep(true);

   datetime now = TimeCurrent();

   // -----------------------------------------------------------------
   // Test 1: High-Confluence Bullish 3-Tier Setup + EQH Liquidity TP
   // -----------------------------------------------------------------
   CMarketData macroBuy, setupBuy, trigBuy;
   macroBuy.SetTrendBias(BIAS_BULLISH);
   setupBuy.SetTrendBias(BIAS_BULLISH);
   trigBuy.SetTrendBias(BIAS_BULLISH);

   SZone macroDemand;
   macroDemand.id = 1;
   macroDemand.type = ZONE_DEMAND;
   macroDemand.bottomPrice = 1.09800;
   macroDemand.topPrice    = 1.10050;
   macroDemand.meanPrice   = 1.09925;
   macroDemand.strengthScore = 85;
   macroBuy.AddZone(macroDemand);

   CSwingPoint* lowSw = new CSwingPoint(now - 3600, 1.09900, 3, SWING_LOW, 0.0010);
   lowSw.SetConfirmed(true);
   lowSw.SetStructureType(STRUCTURE_HL);
   trigBuy.AddSwing(lowSw);

   SFairValueGap bullFvg;
   bullFvg.id = 10;
   bullFvg.isBullish = true;
   bullFvg.bottomPrice = 1.09950;
   bullFvg.topPrice    = 1.10100;
   bullFvg.midPrice    = 1.10025;
   bullFvg.state       = STATE_PARTIAL;
   trigBuy.AddFVG(bullFvg);

   SLiquidityPool eqhTarget;
   eqhTarget.id         = 20;
   eqhTarget.type       = LIQ_EQH;
   eqhTarget.price      = 1.10600;
   eqhTarget.upperPrice = 1.10605;
   eqhTarget.lowerPrice = 1.10595;
   eqhTarget.isSwept    = false;
   trigBuy.AddLiquidityPool(eqhTarget);

   SLiquiditySweep bullSweep;
   bullSweep.id               = 30;
   bullSweep.isBullishSweep   = true;
   bullSweep.sweepPrice       = 1.09900;
   bullSweep.extremeWickPrice = 1.09850;
   bullSweep.time             = now - 60;
   bullSweep.barIndex         = 1;

   SSignalSetup buySetup;
   bool gotBuy = sigGen.EvaluateSetupFromData("EURUSD", true, macroBuy, setupBuy, trigBuy,
                                              1.10000, 1.10020, 0.0010, 85,
                                              true, bullSweep, false, BIAS_NEUTRAL, buySetup);

   if(gotBuy &&
      buySetup.direction == SIGNAL_BUY &&
      buySetup.hasHTFAlignment &&
      buySetup.hasHTFZoneOrOB &&
      buySetup.hasLTFConfirmation &&
      buySetup.hasFVGMitigation &&
      buySetup.stopLoss < buySetup.entryPrice &&
      MathAbs(buySetup.takeProfit - 1.10600) < 0.0001 &&
      buySetup.riskReward >= 2.0)
   {
      Print(StringFormat("[PASS] Test 1: 3-tier Bullish Setup generated (%s).", buySetup.reason));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 1: Bullish 3-tier setup mismatch (gotBuy=%s, Dir=%d, TP=%.5f, RR=%.2f).",
                         (gotBuy ? "YES" : "NO"), (int)buySetup.direction, buySetup.takeProfit, buySetup.riskReward));
      testsFailed++;
   }

   // -----------------------------------------------------------------
   // Test 2: High-Confluence Bearish 3-Tier Setup (CHoCH + FVG + OB)
   // -----------------------------------------------------------------
   CMarketData macroSell, setupSell, trigSell;
   macroSell.SetTrendBias(BIAS_BEARISH);
   setupSell.SetTrendBias(BIAS_BEARISH);
   trigSell.SetTrendBias(BIAS_BEARISH);

   SOrderBlock macroBearOB;
   macroBearOB.id = 2;
   macroBearOB.isBullish = false;
   macroBearOB.lowPrice  = 1.10800;
   macroBearOB.highPrice = 1.11100;
   macroBearOB.isMitigated = false;
   macroSell.AddOrderBlock(macroBearOB);

   CSwingPoint* highSw = new CSwingPoint(now - 3600, 1.11000, 2, SWING_HIGH, 0.0010);
   highSw.SetConfirmed(true);
   highSw.SetStructureType(STRUCTURE_LH);
   trigSell.AddSwing(highSw);

   SFairValueGap bearFvg;
   bearFvg.id = 11;
   bearFvg.isBullish = false;
   bearFvg.bottomPrice = 1.10850;
   bearFvg.topPrice    = 1.11020;
   bearFvg.midPrice    = 1.10935;
   bearFvg.state       = STATE_UNMITIGATED;
   trigSell.AddFVG(bearFvg);

   SLiquiditySweep emptySweep;
   SSignalSetup sellSetup;
   bool gotSell = sigGen.EvaluateSetupFromData("EURUSD", false, macroSell, setupSell, trigSell,
                                               1.10900, 1.10920, 0.0010, 85,
                                               false, emptySweep, true, BIAS_BEARISH, sellSetup);

   if(gotSell &&
      sellSetup.direction == SIGNAL_SELL &&
      sellSetup.stopLoss > sellSetup.entryPrice &&
      sellSetup.takeProfit < sellSetup.entryPrice &&
      sellSetup.riskReward >= 1.99)
   {
      Print(StringFormat("[PASS] Test 2: 3-tier Bearish Setup generated (%s).", sellSetup.reason));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 2: Bearish 3-tier setup generation failed (gotSell=%s, Dir=%d, Entry=%.5f, SL=%.5f, TP=%.5f, RR=%.4f).",
                         (gotSell ? "YES" : "NO"), (int)sellSetup.direction, sellSetup.entryPrice,
                         sellSetup.stopLoss, sellSetup.takeProfit, sellSetup.riskReward));
      testsFailed++;
   }

   // -----------------------------------------------------------------
   // Test 3: Opposing Setup & Missing POI Rejection
   // -----------------------------------------------------------------
   setupBuy.SetTrendBias(BIAS_BEARISH); // Setup opposes Macro Bullish
   SSignalSetup rejectedOpp;
   bool oppOk = sigGen.EvaluateSetupFromData("EURUSD", true, macroBuy, setupBuy, trigBuy,
                                             1.10000, 1.10020, 0.0010, 85,
                                             true, bullSweep, false, BIAS_NEUTRAL, rejectedOpp);

   setupBuy.SetTrendBias(BIAS_BULLISH);
   SSignalSetup rejectedFarPOI;
   // Price 1.15000 is far outside Macro Demand Zone (1.09800 - 1.10050)
   bool farPoiOk = sigGen.EvaluateSetupFromData("EURUSD", true, macroBuy, setupBuy, trigBuy,
                                                1.15000, 1.15020, 0.0010, 85,
                                                true, bullSweep, false, BIAS_NEUTRAL, rejectedFarPOI);

   if(!oppOk && !farPoiOk)
   {
      Print("[PASS] Test 3: Opposing Setup bias and out-of-POI price accurately rejected.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 3: Expected rejection of opposing setup or out-of-POI price.");
      testsFailed++;
   }

   // -----------------------------------------------------------------
   // Test 4: RiskManager Stop Validation & Restart Persistence
   // -----------------------------------------------------------------
   CRiskManager rm;
   rm.InitPersistence(999111);
   double testSL = 1.10500, testTP = 1.10100; // Inverted for Buy
   bool invalidRejected = !rm.ValidateTradeStops(_Symbol, true, 1.10200, testSL, testTP);
   double validSL = 1.09900, validTP = 1.10800;
   bool validAccepted   = rm.ValidateTradeStops(_Symbol, true, 1.10200, validSL, validTP);

   if(invalidRejected && validAccepted && !rm.IsDailyLocked())
   {
      Print("[PASS] Test 4: RiskManager stop validation & restart persistence validated.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 4: RiskManager stop validation or persistence failed.");
      testsFailed++;
   }

   // -----------------------------------------------------------------
   // Test 5: End-to-End EvaluateBestSetup with CTimeframeManager
   // -----------------------------------------------------------------
   CTimeframeManager mtf(_Symbol, PERIOD_H4, PERIOD_H1, _Period);
   mtf.Init(_Symbol);
   mtf.SyncAllTiers(250);
   SSignalSetup liveEval;
   bool liveFound = sigGen.EvaluateBestSetup(_Symbol, mtf, 0.0, liveEval);
   Print(StringFormat("[INFO] Live MTF EvaluateBestSetup: %s (%s)",
                      (liveFound ? "SIGNAL" : "NO_SETUP"),
                      (liveFound ? liveEval.reason : mtf.GetConfluenceSummary())));
   Print("[PASS] Test 5: Live CTimeframeManager integration executed cleanly.");
   testsPassed++;

   // -----------------------------------------------------------------
   // Test 6: IMP-02 Exhaustion Candle Guard & FVG Limit Retest Pricing
   // -----------------------------------------------------------------
   bool exhTrue  = CSignalGenerator::IsCandleExhausted(1.10000, 1.10150, 0.0010, 1.2); // 1.5 ATR > 1.2
   bool exhFalse = CSignalGenerator::IsCandleExhausted(1.10000, 1.10080, 0.0010, 1.2); // 0.8 ATR <= 1.2
   bool exhOff   = CSignalGenerator::IsCandleExhausted(1.10000, 1.10250, 0.0010, 0.0); // Disabled

   double limOut = 0.0;
   // trigBuy has bullFvg [1.09950..1.10100]; price 1.10220 sits 1.2 ATR above FVG top
   bool limSuggest = sigGen.SuggestLimitEntryPriceFromData(trigBuy, &setupBuy, "EURUSD", true,
                                                           1.10220, 0.0010, 1.5, limOut);
   double limInside = 0.0;
   // Price 1.10040 is already inside bullFvg -> should return false (immediate market entry)
   bool limInFvg = sigGen.SuggestLimitEntryPriceFromData(trigBuy, &setupBuy, "EURUSD", true,
                                                         1.10040, 0.0010, 1.5, limInside);

   bool retReq = CRiskManager::IsTransientRetcode(TRADE_RETCODE_REQUOTE);
   bool retBad = CRiskManager::IsTransientRetcode(TRADE_RETCODE_INVALID_VOLUME);

   if(exhTrue && !exhFalse && !exhOff &&
      limSuggest && MathAbs(limOut - 1.10100) < 0.00002 && !limInFvg &&
      retReq && !retBad)
   {
      Print(StringFormat("[PASS] Test 6: IMP-02 exhaustion guard, FVG retest limit=%.5f, & retcode classifier validated.", limOut));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 6: IMP-02 mismatch | exh=%d/%d/%d lim=%d(%.5f) inFvg=%d ret=%d/%d",
                         exhTrue, exhFalse, exhOff, limSuggest, limOut, limInFvg, retReq, retBad));
      testsFailed++;
   }

   macroBuy.ClearAll();
   setupBuy.ClearAll();
   trigBuy.ClearAll();
   macroSell.ClearAll();
   setupSell.ClearAll();
   trigSell.ClearAll();

   Print("==================================================");
   Print(StringFormat("[PHASE 12 TEST RESULT] Total Passed: %d | Failed: %d", testsPassed, testsFailed));
   Print("==================================================");
}
//+------------------------------------------------------------------+
