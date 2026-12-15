//+------------------------------------------------------------------+
//|                                         Test_PortfolioEngine.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.00"
#property description "Phase 14 Unit Test: Multi-Asset Portfolio Parser, Preset Profiles & Slot Lifecycle"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/PortfolioEngine.mqh>

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   Print("==================================================");
   Print("[IMSF TEST] Starting Phase 14 PortfolioEngine Tests...");
   Print("==================================================");

   int testsPassed = 0;
   int testsFailed = 0;

   // Test 1: CSV/Semicolon Token Splitting & Optional :TF Parsing
   string tokens[];
   int count = CPortfolioHelper::SplitPortfolioTokens(" XAUUSD ; GBPUSD , EURUSD:M15 , US Tech 100:H1 ", tokens);
   string s0 = "", s2 = "", s3 = "";
   ENUM_TIMEFRAMES tf0 = PERIOD_CURRENT, tf2 = PERIOD_CURRENT, tf3 = PERIOD_CURRENT;
   if(count == 4)
   {
      CPortfolioHelper::ParsePortfolioEntry(tokens[0], s0, tf0);
      CPortfolioHelper::ParsePortfolioEntry(tokens[2], s2, tf2);
      CPortfolioHelper::ParsePortfolioEntry(tokens[3], s3, tf3);
   }

   if(count == 4 && s0 == "XAUUSD" && tf0 == PERIOD_CURRENT &&
      s2 == "EURUSD" && tf2 == PERIOD_M15 &&
      s3 == "US Tech 100" && tf3 == PERIOD_H1)
   {
      Print("[PASS] Test 1: Portfolio token splitting and :TF override parsing validated.");
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 1: count=%d | s0=%s(%d) | s2=%s(%d) | s3=%s(%d)",
                         count, s0, (int)tf0, s2, (int)tf2, s3, (int)tf3));
      testsFailed++;
   }

   // Test 2: Canonical Asset Family & Verified Preset Profile Binding
   SPortfolioSlotConfig cXau, cGbp, cEurH1, cEurM15, cUs100, cJpy, cGbpNzd, cEurGbp, cUsdChf, cDex, cV50;
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("XAUUSD"), PERIOD_CURRENT, PERIOD_H1, cXau);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("GBPUSD"), PERIOD_CURRENT, PERIOD_M15, cGbp);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("EURUSD"), PERIOD_CURRENT, PERIOD_M15, cEurH1);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("EURUSD"), PERIOD_M15, PERIOD_H1, cEurM15);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("US Tech 100"), PERIOD_CURRENT, PERIOD_H1, cUs100);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("USDJPY"), PERIOD_CURRENT, PERIOD_H1, cJpy);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("GBPNZD"), PERIOD_CURRENT, PERIOD_M15, cGbpNzd);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("EURGBP"), PERIOD_CURRENT, PERIOD_M15, cEurGbp);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("USDCHF"), PERIOD_CURRENT, PERIOD_M15, cUsdChf);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("DEX 900 DOWN Index"), PERIOD_CURRENT, PERIOD_M15, cDex);
   CPortfolioHelper::ApplyVerifiedProfile(CPortfolioHelper::CanonicalAssetKey("Volatility 50 (1s) Index"), PERIOD_CURRENT, PERIOD_M15, cV50);

   bool xauOk = (cXau.macroTF == PERIOD_H4 && cXau.setupTF == PERIOD_H1 && cXau.triggerTF == PERIOD_M15 &&
                 cXau.useMLFilter && cXau.useLimitEntry && !cXau.enableBreakEven && !cXau.enablePartialTP && cXau.maxTriggerBodyAtr == 0.0);
   bool gbpOk = (cGbp.macroTF == PERIOD_D1 && cGbp.setupTF == PERIOD_H4 && cGbp.triggerTF == PERIOD_H1 &&
                 cGbp.persistBiasOnRange && cGbp.useSessionFilter && cGbp.sessionStartHour == 7 && cGbp.sessionEndHour == 17 &&
                 cGbp.enableBreakEven && cGbp.enablePartialTP && MathAbs(cGbp.fvgProximityAtr - 0.25) < 1e-6);
   bool eurOk = (cEurH1.triggerTF == PERIOD_H1 && !cEurH1.useLimitEntry &&
                 cEurM15.triggerTF == PERIOD_M15 && cEurM15.useLimitEntry && cEurM15.macroTF == PERIOD_H4);
   bool usOk  = (cUs100.triggerTF == PERIOD_M15 && cUs100.useLimitEntry && cUs100.useSessionFilter &&
                 cUs100.sessionStartHour == 7 && cUs100.sessionEndHour == 20 && !cUs100.enableBreakEven && !cUs100.useMLFilter);
   bool jpyOk = (cJpy.triggerTF == PERIOD_M15 && cJpy.useLimitEntry && cJpy.enableBreakEven &&
                 MathAbs(cJpy.breakEvenTriggerR - 1.0) < 1e-6 && !cJpy.enablePartialTP);
   bool gnOk  = (cGbpNzd.macroTF == PERIOD_D1 && cGbpNzd.setupTF == PERIOD_H4 && cGbpNzd.triggerTF == PERIOD_H1 &&
                 !cGbpNzd.persistBiasOnRange && cGbpNzd.useSessionFilter && cGbpNzd.sessionStartHour == 7 && cGbpNzd.sessionEndHour == 17 &&
                 cGbpNzd.enableBreakEven && cGbpNzd.enablePartialTP && MathAbs(cGbpNzd.fvgProximityAtr - 0.25) < 1e-6);
   bool egOk  = (cEurGbp.macroTF == PERIOD_D1 && cEurGbp.setupTF == PERIOD_H4 && cEurGbp.triggerTF == PERIOD_H1 &&
                 cEurGbp.persistBiasOnRange && cEurGbp.useSessionFilter && cEurGbp.sessionStartHour == 7 && cEurGbp.sessionEndHour == 17 &&
                 cEurGbp.enableBreakEven && cEurGbp.enablePartialTP);
   bool chfOk = (cUsdChf.macroTF == PERIOD_D1 && cUsdChf.setupTF == PERIOD_H4 && cUsdChf.triggerTF == PERIOD_H1 &&
                 !cUsdChf.persistBiasOnRange && !cUsdChf.useSessionFilter && !cUsdChf.enableBreakEven && !cUsdChf.enablePartialTP &&
                 MathAbs(cUsdChf.minStopAtrMult - 1.5) < 1e-6);
   bool dexOk = (cDex.macroTF == PERIOD_D1 && cDex.setupTF == PERIOD_H4 && cDex.triggerTF == PERIOD_H1 &&
                 !cDex.persistBiasOnRange && !cDex.useSessionFilter && cDex.maxTriggerBodyAtr == 0.0 &&
                 cDex.enableBreakEven && cDex.enablePartialTP && !cDex.useMLFilter);
   bool v50Ok = (cV50.macroTF == PERIOD_D1 && cV50.setupTF == PERIOD_H4 && cV50.triggerTF == PERIOD_H1 &&
                 cV50.persistBiasOnRange && !cV50.useSessionFilter && cV50.maxTriggerBodyAtr == 0.0 &&
                 cV50.enableBreakEven && cV50.enablePartialTP && !cV50.useMLFilter);

   if(xauOk && gbpOk && eurOk && usOk && jpyOk && gnOk && egOk && chfOk && dexOk && v50Ok)
   {
      Print("[PASS] Test 2: Per-asset verified TF, session, ML, limit, synthetic, and exit profiles validated.");
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 2: xau=%d gbp=%d eur=%d us=%d jpy=%d gn=%d eg=%d chf=%d dex=%d v50=%d",
                         (xauOk ? 1 : 0), (gbpOk ? 1 : 0), (eurOk ? 1 : 0), (usOk ? 1 : 0),
                         (jpyOk ? 1 : 0), (gnOk ? 1 : 0), (egOk ? 1 : 0), (chfOk ? 1 : 0),
                         (dexOk ? 1 : 0), (v50Ok ? 1 : 0)));
      testsFailed++;
   }

   // Test 3: Broker Symbol Resolution & Generic Fallback Profile
   string resolvedSym = "";
   bool resolved = CPortfolioHelper::ResolveBrokerSymbol(_Symbol, resolvedSym);
   SPortfolioSlotConfig cCustom;
   CPortfolioHelper::ApplyVerifiedProfile("AUDCAD", PERIOD_CURRENT, PERIOD_H1, cCustom);
   if(resolved && resolvedSym == _Symbol && cCustom.triggerTF == PERIOD_H1 && cCustom.macroTF == PERIOD_D1 && cCustom.setupTF == PERIOD_H4)
   {
      Print(StringFormat("[PASS] Test 3: Broker symbol resolution (%s) & generic fallback profile validated.", resolvedSym));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 3: resolved=%d sym=%s | customTF=%d", (resolved ? 1 : 0), resolvedSym, (int)cCustom.triggerTF));
      testsFailed++;
   }

   // Test 4: CPortfolioSlot Init, Cross-Slot Handle Isolation & Clean Release
   CPortfolioSlot* slot = new CPortfolioSlot();
   SPortfolioSlotConfig slotCfg;
   slotCfg.symbol    = _Symbol;
   slotCfg.macroTF   = PERIOD_D1;
   slotCfg.setupTF   = PERIOD_H4;
   slotCfg.triggerTF = PERIOD_H1;

   bool initOk = slot.InitSlot(slotCfg, 14, 200201, true);
   string vSingle = slot.LastSignalVarName(200201, false);
   string vMulti  = slot.LastSignalVarName(200201, true);
   bool handleOk = (slot.atrHandle != INVALID_HANDLE);

   // Initializing a second slot on a different symbol must not release slot[0]'s _Symbol ATR handle
   string secondSym = "";
   bool hasSecond = CPortfolioHelper::ResolveBrokerSymbol("GBPUSD", secondSym);
   if(!hasSecond || secondSym == _Symbol)
      secondSym = _Symbol;
   CPortfolioSlot* slot2 = new CPortfolioSlot();
   SPortfolioSlotConfig slot2Cfg;
   slot2Cfg.symbol    = secondSym;
   slot2Cfg.macroTF   = PERIOD_D1;
   slot2Cfg.setupTF   = PERIOD_H4;
   slot2Cfg.triggerTF = PERIOD_H1;
   bool init2Ok = slot2.InitSlot(slot2Cfg, 14, 200201, true);
   double cachedAtr1 = 0.0;
   for(int retry = 0; retry < 20 && cachedAtr1 <= 0.0; retry++)
   {
      cachedAtr1 = slot.GetCachedATR();
      if(cachedAtr1 <= 0.0)
         Sleep(100);
   }
   slot2.Release();
   delete slot2;

   slot.Release();
   bool releasedOk = (slot.atrHandle == INVALID_HANDLE);
   delete slot;

   if(initOk && init2Ok && handleOk && cachedAtr1 > 0.0 && releasedOk && vSingle != vMulti && StringFind(vMulti, "H1") >= 0)
   {
      Print(StringFormat("[PASS] Test 4: Cross-slot ATR isolation (ATR=%.5f), key (%s), and cleanup validated.", cachedAtr1, vMulti));
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 4: init=%d init2=%d handle=%d atr=%.5f rel=%d vSingle=%s vMulti=%s",
                         (initOk ? 1 : 0), (init2Ok ? 1 : 0), (handleOk ? 1 : 0), cachedAtr1, (releasedOk ? 1 : 0), vSingle, vMulti));
      testsFailed++;
   }

   Print("==================================================");
   Print(StringFormat("[PHASE 14 TEST RESULT] Total Passed: %d | Failed: %d", testsPassed, testsFailed));
   Print("==================================================");
}
//+------------------------------------------------------------------+
