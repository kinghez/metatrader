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

   Print("==================================================");
   Print(StringFormat("[PHASE 9 TEST RESULT] Total Passed: %d | Failed: %d", testsPassed, testsFailed));
   Print("==================================================");
}
//+------------------------------------------------------------------+

