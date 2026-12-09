//+------------------------------------------------------------------+
//|                                                Test_MLFilter.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.00"
#property description "Phase 13 Unit Test: Native GBDT MLFilter Dispatch, Gate & Bit-Parity"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/TimeframeManager.mqh>
#include <SMC/SignalGenerator.mqh>
#include <SMC/MLFilter.mqh>

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   Print("==================================================");
   Print("[IMSF TEST] Starting Phase 13 MLFilter Unit Tests...");
   Print("==================================================");

   int testsPassed = 0;
   int testsFailed = 0;

   CMLFilter filter;

   // Test 1: Symbol Dispatch & Threshold Override
   string nEur = filter.GetActiveModelName("EURUSD");
   string nGbp = filter.GetActiveModelName("GBPUSD.r");
   string nJpy = filter.GetActiveModelName("USDJPY");
   string nXau = filter.GetActiveModelName("XAUUSD");
   string nDef = filter.GetActiveModelName("AUDUSD");

   double tEur = filter.GetEffectiveThreshold("EURUSD");
   double tGbp = filter.GetEffectiveThreshold("GBPUSD.r");
   double tJpy = filter.GetEffectiveThreshold("USDJPY");
   double tXau = filter.GetEffectiveThreshold("XAUUSD");
   double tDef = filter.GetEffectiveThreshold("AUDUSD");

   filter.SetThresholdOverride(0.62);
   double tOver = filter.GetEffectiveThreshold("EURUSD");
   filter.SetThresholdOverride(0.0);

   if(nEur == "EURUSD:lightgbm" && MathAbs(tEur - 0.3500) < 1e-6 &&
      nGbp == "GBPUSD:xgboost"  && MathAbs(tGbp - 0.3300) < 1e-6 &&
      nJpy == "USDJPY:xgboost"  && MathAbs(tJpy - 0.3000) < 1e-6 &&
      nXau == "XAUUSD:xgboost"  && MathAbs(tXau - 0.4200) < 1e-6 &&
      nDef == "DEFAULT:xgboost" && MathAbs(tDef - 0.3700) < 1e-6 &&
      MathAbs(tOver - 0.6200) < 1e-6)
   {
      Print("[PASS] Test 1: Symbol model dispatch and threshold overrides validated.");
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 1: Dispatch mismatch | EUR=%s(%.4f) GBP=%s(%.4f) JPY=%s(%.4f) XAU=%s(%.4f) DEF=%s(%.4f) OVR=%.4f",
                         nEur, tEur, nGbp, tGbp, nJpy, tJpy, nXau, tXau, nDef, tDef, tOver));
      testsFailed++;
   }

   // Test 2: Exact Python <-> MQL5 Parity (EURUSD LightGBM double split check)
   double eurFeat[IMSF_ML_FEATURE_COUNT] = {
      1.3283, -1.0, -1.0, 52.0, 0.0, 0.0, 0.9431, 0.3719, 0.2857, 0.0476,
      2.0, -1.0, 1.0, 100.0, 2.0, 2.0721, 0.0, 0.0, 21.0,
      0.5526315789474828, 0.04761904761934972
   };
   double pEurMql = filter.PredictFromFeatures("EURUSD", eurFeat);
   double pEurPy  = 0.4545356925;
   if(MathAbs(pEurMql - pEurPy) < 1e-5)
   {
      Print(StringFormat("[PASS] Test 2: EURUSD LightGBM MQL5=%.8f matches Python=%.8f (diff=%.2e).",
                         pEurMql, pEurPy, MathAbs(pEurMql - pEurPy)));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 2: EURUSD LightGBM parity mismatch MQL5=%.8f vs Python=%.8f.",
                         pEurMql, pEurPy));
      testsFailed++;
   }

   // Test 3: Exact Python <-> MQL5 Parity (GBPUSD XGBoost float32 split check)
   double gbpFeat[IMSF_ML_FEATURE_COUNT] = {
      1.039, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0742, 1.1799, 0.0526, 0.0658,
      1.0, 1.0, 1.0, 100.0, 2.01, 2.0428, 1.0, 0.0, 8.0,
      1.3333333333334982, 0.9473684210525855
   };
   double pGbpMql = filter.PredictFromFeatures("GBPUSD", gbpFeat);
   double pGbpPy  = 0.2800701261;
   if(MathAbs(pGbpMql - pGbpPy) < 1e-5)
   {
      Print(StringFormat("[PASS] Test 3: GBPUSD XGBoost MQL5=%.8f matches Python=%.8f (diff=%.2e).",
                         pGbpMql, pGbpPy, MathAbs(pGbpMql - pGbpPy)));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 3: GBPUSD XGBoost parity mismatch MQL5=%.8f vs Python=%.8f.",
                         pGbpMql, pGbpPy));
      testsFailed++;
   }

   // Test 4: Disabled Pass-Through, Strict Gate & Live MTF EvaluateSetup
   CTimeframeManager mtf(_Symbol, PERIOD_H4, PERIOD_H1, PERIOD_M15);
   mtf.Init(_Symbol);
   mtf.SyncAllTiers(200);

   SSignalSetup setup;
   ZeroMemory(setup);
   double px = iClose(_Symbol, PERIOD_M15, 1);
   if(px <= 0.0) px = 1.1000;
   double atr = CUtilities::CalculateATR(_Symbol, PERIOD_M15, 14, 1);
   if(atr <= 0.0) atr = 0.0010;

   setup.direction       = SIGNAL_BUY;
   setup.entryPrice      = px;
   setup.stopLoss        = px - atr * 1.5;
   setup.takeProfit      = px + atr * 3.0;
   setup.riskReward      = 2.0;
   setup.confluenceScore = 80;
   setup.hasHTFZoneOrOB  = true;
   setup.signalTime      = iTime(_Symbol, PERIOD_M15, 1);

   double outProb = 0.0, outThresh = 0.0;
   filter.SetEnabled(false);
   bool passDisabled = filter.EvaluateSetup(_Symbol, mtf, atr, setup, outProb, outThresh);

   filter.SetEnabled(true);
   filter.SetThresholdOverride(0.9999);
   bool passStrict = filter.EvaluateSetup(_Symbol, mtf, atr, setup, outProb, outThresh);
   filter.SetThresholdOverride(0.0);

   if(passDisabled && !passStrict && outProb > 0.0 && outProb < 1.0)
   {
      Print(StringFormat("[PASS] Test 4: Disabled pass-through + EvaluateSetup gate (prob=%.4f < 0.9999) validated.", outProb));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 4: Gate failed | disabled=%s strict=%s prob=%.4f",
                         (passDisabled ? "true" : "false"),
                         (passStrict ? "true" : "false"),
                         outProb));
      testsFailed++;
   }

   // Test 5: BuildFeatureVector Completeness & DEFAULT Model Bounds
   double vec[];
   CMarketData* macroData = mtf.GetMacroData();
   CMarketData* trigData  = mtf.GetTriggerData();
   MqlRates bar1[];
   ArraySetAsSeries(bar1, true);
   int copied = CopyRates(_Symbol, PERIOD_M15, 1, 1, bar1);
   bool vecOk = false;
   if(macroData != NULL && trigData != NULL && copied == 1)
   {
      filter.BuildFeatureVector(_Symbol, *macroData, *trigData,
                                bar1[0].close, bar1[0].open, bar1[0].high, bar1[0].low, bar1[0].time,
                                atr, mtf.HasActiveTriggerSweep(), mtf.GetLatestTriggerSweep(),
                                mtf.HasTriggerCHoCH(), setup, vec);
      vecOk = (ArraySize(vec) == IMSF_ML_FEATURE_COUNT);
      for(int k = 0; k < ArraySize(vec); k++)
      {
         if(!MathIsValidNumber(vec[k]))
            vecOk = false;
      }
   }
   double pDef = filter.PredictFromFeatures("AUDUSD", eurFeat);

   if(vecOk && pDef > 0.0 && pDef < 1.0 && MathIsValidNumber(pDef))
   {
      Print(StringFormat("[PASS] Test 5: 21-feature vector finite and DEFAULT probability %.4f in (0,1).", pDef));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 5: Vector finite=%s | pDef=%.6f",
                         (vecOk ? "true" : "false"), pDef));
      testsFailed++;
   }

   Print("==================================================");
   Print(StringFormat("[PHASE 13 TEST RESULT] Total Passed: %d | Failed: %d", testsPassed, testsFailed));
   Print("==================================================");
}
//+------------------------------------------------------------------+
