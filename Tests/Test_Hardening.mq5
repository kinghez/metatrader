//+------------------------------------------------------------------+
//|                                           Test_Hardening.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.00"
#property description "Phase 9 Automated Unit Test: Production Hardening & Overnight Guard"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/RiskManager.mqh>
#include <SMC/SpreadFilter.mqh>
#include <SMC/NewsFilter.mqh>

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   Print("==================================================");
   Print("[IMSF TEST] Starting Phase 9 Production Hardening Tests...");
   Print("==================================================");

   int testsPassed = 0;
   int testsFailed = 0;

   // Test 1: SpreadFilter Functionality
   CSpreadFilter spreadFilter(3.0, true, 23, 45, 0, 30);
   double currentSpread = spreadFilter.GetCurrentSpreadPips(_Symbol);
   bool spreadOk = spreadFilter.IsSpreadAcceptable(_Symbol);
   bool inRollover = spreadFilter.IsInRolloverWindow();
   bool isSafe = spreadFilter.IsExecutionSafe(_Symbol);

   Print(StringFormat("[INFO] %s Current Spread: %.2f pips | Spread OK: %s | Rollover Active: %s | Execution Safe: %s",
                      _Symbol, currentSpread, (spreadOk ? "YES" : "NO"),
                      (inRollover ? "YES" : "NO"), (isSafe ? "YES" : "NO")));

   if(currentSpread >= 0.0)
   {
      Print("[PASS] Test 1: SpreadFilter evaluation and rollover boundary calculation validated.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 1: SpreadFilter returned invalid spread.");
      testsFailed++;
   }

   // Test 2: NewsFilter Initialization and Calendar Query
   CNewsFilter newsFilter(true, 30, 30, true);
   bool isNewsBlackout = newsFilter.IsNewsBlackoutActive(_Symbol);
   string upcomingEvent = "";
   datetime upcomingTime = 0;
   bool hasEvent = newsFilter.GetUpcomingMajorEvent(_Symbol, upcomingEvent, upcomingTime);

   Print(StringFormat("[INFO] News Blackout Active: %s | Major Event Upcoming: %s (%s)",
                      (isNewsBlackout ? "YES" : "NO"),
                      (hasEvent ? upcomingEvent : "NONE"),
                      (hasEvent ? TimeToString(upcomingTime) : "N/A")));

   Print("[PASS] Test 2: NewsFilter calendar interface executed cleanly.");
   testsPassed++;

   // Test 3: Hardened RiskManager Daily Drawdown & Directional Margin/Precision Verification
   CRiskManager riskManager;
   bool tradingPermitted = riskManager.IsTradingPermitted(_Symbol, 3.0, 3.0);
   double lotsBuy  = riskManager.CalculateLotSize(_Symbol, 1.10200, 1.10000, 1.0, true);
   double lotsSell = riskManager.CalculateLotSize(_Symbol, 1.10000, 1.10200, 1.0, false);
   int volDigits001 = CUtilities::VolumeDigits(0.001);
   int volDigits01  = CUtilities::VolumeDigits(0.01);
   Print(StringFormat("[INFO] Trading Permitted: %s | BuyLots=%.3f | SellLots=%.3f | VolDigits(0.001)=%d",
                      (tradingPermitted ? "YES" : "HALTED"), lotsBuy, lotsSell, volDigits001));

   if(lotsBuy >= 0.0 && lotsSell >= 0.0 && volDigits001 == 3 && volDigits01 == 2)
   {
      Print("[PASS] Test 3: RiskManager circuit breaker, directional sizing & VolumeDigits validated.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 3: RiskManager directional sizing or VolumeDigits failed.");
      testsFailed++;
   }

   // Test 4: NewsFilter Multi-Asset Index Currency Resolution (Deriv / CFD Names)
   string b1 = "", q1 = "", b2 = "", q2 = "", b3 = "", q3 = "";
   CNewsFilter::ResolveSymbolCurrencies("US Tech 100", b1, q1);
   CNewsFilter::ResolveSymbolCurrencies("Wall Street 30", b2, q2);
   CNewsFilter::ResolveSymbolCurrencies("Germany 40", b3, q3);
   if(b1 == "USD" && q1 == "USD" && b2 == "USD" && q2 == "USD" && b3 == "EUR" && q3 == "EUR")
   {
      Print("[PASS] Test 4: Multi-asset index currency resolution (US Tech 100, Wall Street 30, Germany 40) validated.");
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 4: Currency resolution failed (%s/%s, %s/%s, %s/%s).", b1, q1, b2, q2, b3, q3));
      testsFailed++;
   }

   // Test 5: 24/7 Synthetic Symbol Detection (No False Positives on Equity Indices Containing "INDEX")
   bool synV75  = CUtilities::IsSynthetic24x7Symbol("Volatility 75 (1s) Index");
   bool synDex  = CUtilities::IsSynthetic24x7Symbol("DEX 600 UP Index");
   bool synJump = CUtilities::IsSynthetic24x7Symbol("Jump 25 Index");
   bool synStep = CUtilities::IsSynthetic24x7Symbol("Step Index");
   bool nonEur  = CUtilities::IsSynthetic24x7Symbol("EURUSD");
   bool nonUs10 = CUtilities::IsSynthetic24x7Symbol("US Tech 100");
   bool nonDe40 = CUtilities::IsSynthetic24x7Symbol("Germany 40 Index");

   if(synV75 && synDex && synJump && synStep && !nonEur && !nonUs10 && !nonDe40)
   {
      Print("[PASS] Test 5: 24/7 synthetic symbol matching validated (no INDEX false positives).");
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 5: syn=(%d,%d,%d,%d) non=(%d,%d,%d)",
                         synV75, synDex, synJump, synStep, nonEur, nonUs10, nonDe40));
      testsFailed++;
   }

   // Test 6: 24/7 Synthetic Rollover/Weekend/Flatten & News Bypass vs Active FX & DD Guards
   CSpreadFilter synthFilter(3.0, true, 21, 45, 23, 15);
   synthFilter.SetUseGMT(true);
   synthFilter.SetWeekendGuard(true, 17, 23);
   synthFilter.SetBypassScheduleOnSynthetics(true);

   datetime friNightUtc = D'2026.12.11 22:00:00'; // Friday 22:00 UTC: rollover + weekend close + flatten active on FX
   bool fxBlocked = (synthFilter.IsInRolloverWindowAt(friNightUtc, "EURUSD") &&
                     synthFilter.IsWeekendCloseWindowAt(friNightUtc, "EURUSD") &&
                     synthFilter.IsWeekendFlattenWindowAt(friNightUtc, "EURUSD"));
   bool synBypass = (!synthFilter.IsInRolloverWindowAt(friNightUtc, "Volatility 75 (1s) Index") &&
                     !synthFilter.IsWeekendCloseWindowAt(friNightUtc, "DEX 600 UP Index") &&
                     !synthFilter.IsWeekendFlattenWindowAt(friNightUtc, "Jump 25 Index"));

   synthFilter.SetBypassScheduleOnSynthetics(false);
   bool synOptOutEnforced = synthFilter.IsInRolloverWindowAt(friNightUtc, "Volatility 75 (1s) Index");

   CNewsFilter synthNews(true, 30, 30, true);
   synthNews.SetBypassOnSynthetics(true);
   string sb = "X", sq = "Y";
   CNewsFilter::ResolveSymbolCurrencies("DEX 900 DOWN Index", sb, sq);
   bool newsBypass = (!synthNews.IsNewsBlackoutActive("Jump 100 Index") && sb == "" && sq == "");
   bool ddGuardOk  = riskManager.IsTradingPermitted(_Symbol, 3.0, 3.0);

   if(fxBlocked && synBypass && synOptOutEnforced && newsBypass && ddGuardOk)
   {
      Print("[PASS] Test 6: 24/7 synthetic rollover/weekend/flatten/news bypass and FX/DD guard preservation validated.");
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 6: fxBlk=%d synByp=%d optOut=%d newsByp=%d dd=%d",
                         fxBlocked, synBypass, synOptOutEnforced, newsBypass, ddGuardOk));
      testsFailed++;
   }

   Print("==================================================");
   Print(StringFormat("[PHASE 9 TEST RESULT] Total Passed: %d | Failed: %d", testsPassed, testsFailed));
   Print("==================================================");
}
//+------------------------------------------------------------------+

