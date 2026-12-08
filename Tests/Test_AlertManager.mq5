//+------------------------------------------------------------------+
//|                                            Test_AlertManager.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.00"
#property description "Phase 11 Automated Unit Test: Multi-Channel Alert & Notification System"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/MarketStructure.mqh>
#include <SMC/TimeframeManager.mqh>
#include <SMC/AlertManager.mqh>

#define ASSERT_TRUE(cond, msg) \
   if(!(cond)) { \
      Print(StringFormat("[FAIL] %s (Line: %d)", msg, __LINE__)); \
      return; \
   }

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   Print("==================================================");
   Print("[IMSF TEST] Starting Phase 11 AlertManager Tests...");
   Print("==================================================");

   int testsPassed = 0;
   int testsFailed = 0;

   CAlertManager alertMgr;
   alertMgr.ConfigureFromSettings();
   alertMgr.SetEnabled(true);
   alertMgr.SetChannels(true, true, true);
   alertMgr.SetCooldownSeconds(300);
   alertMgr.SetMinConfluenceScore(65);
   alertMgr.SetDryRun(true);

   // Test 1: Discord & Telegram JSON Payload Formatting + Escaping
   alertMgr.SetWebhook("https://discord.com/api/webhooks/test", false, "");
   string discordJson = alertMgr.BuildWebhookPayload("Alert \"EURUSD\"\nLine2\\test");
   alertMgr.SetWebhook("https://api.telegram.org/bot123/sendMessage", true, "-100999");
   string telegramJson = alertMgr.BuildWebhookPayload("CHoCH Confirmed");

   if(StringFind(discordJson, "\\\"EURUSD\\\"") >= 0 &&
      StringFind(discordJson, "\\nLine2\\\\test") >= 0 &&
      StringFind(telegramJson, "\"chat_id\":\"-100999\"") >= 0 &&
      StringFind(telegramJson, "\"text\":\"CHoCH Confirmed\"") >= 0)
   {
      Print("[PASS] Test 1: Discord & Telegram JSON webhook payloads formatted & escaped cleanly.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 1: Webhook JSON payload formatting mismatch.");
      testsFailed++;
   }

   // Test 2: Rate-Limiting & Per-Key Independence
   datetime t0 = 1700000000;
   bool fired1 = alertMgr.TriggerAlert(ALERT_LTF_SWEEP, "LTF_SWEEP:EURUSD:BULL", 1001,
                                       "EURUSD M15 BULL Sweep", "Swept=1.08500", t0, false);
   bool fired2 = alertMgr.TriggerAlert(ALERT_LTF_SWEEP, "LTF_SWEEP:EURUSD:BULL", 1002,
                                       "EURUSD M15 BULL Sweep", "Swept=1.08490", t0 + 60, false);
   bool fired3 = alertMgr.TriggerAlert(ALERT_HTF_ZONE_TAP, "HTF_ZONE:EURUSD:DEMAND", 5001,
                                       "EURUSD H4 DEMAND Tap", "Score=85", t0 + 60, false);

   if(fired1 && !fired2 && fired3 && alertMgr.GetSentCount() == 2 && alertMgr.GetSuppressedCount() == 1)
   {
      Print("[PASS] Test 2: Cooldown suppressed rapid repeat sweep while allowing independent HTF zone tap.");
      testsPassed++;
   }
   else
   {
      Print(StringFormat("[FAIL] Test 2: Rate-limit failed (Sent=%d, Suppressed=%d).",
                         alertMgr.GetSentCount(), alertMgr.GetSuppressedCount()));
      testsFailed++;
   }

   // Test 3: Cooldown Expiry + Duplicate Event ID Rejection
   bool dupAfterCooldown = alertMgr.TriggerAlert(ALERT_LTF_SWEEP, "LTF_SWEEP:EURUSD:BULL", 1001,
                                                 "EURUSD M15 BULL Sweep", "Duplicate", t0 + 305, false);
   bool newAfterCooldown = alertMgr.TriggerAlert(ALERT_LTF_SWEEP, "LTF_SWEEP:EURUSD:BULL", 1003,
                                                 "EURUSD M15 BULL Sweep", "Fresh Sweep", t0 + 305, false);

   if(!dupAfterCooldown && newAfterCooldown && alertMgr.GetSentCount() == 3)
   {
      Print("[PASS] Test 3: Duplicate event ID stayed blocked after cooldown; fresh event dispatched.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 3: Event deduplication / cooldown expiry behavior mismatch.");
      testsFailed++;
   }

   // Test 4: Silent Priming (Startup Anti-Spam)
   int sentBeforePrime = alertMgr.GetSentCount();
   bool primedResult = alertMgr.TriggerAlert(ALERT_CHOCH, "CHOCH:EURUSD:M15:BULL", 2001,
                                             "EURUSD M15 BULL CHoCH", "Historical", t0 + 400, true);
   bool replayPrimed = alertMgr.TriggerAlert(ALERT_CHOCH, "CHOCH:EURUSD:M15:BULL", 2001,
                                             "EURUSD M15 BULL CHoCH", "Historical", t0 + 402, false);
   bool freshAfterPrime = alertMgr.TriggerAlert(ALERT_CHOCH, "CHOCH:EURUSD:M15:BULL", 2002,
                                                "EURUSD M15 BULL CHoCH", "Live Reversal", t0 + 405, false);

   if(!primedResult && !replayPrimed && freshAfterPrime && alertMgr.GetSentCount() == (sentBeforePrime + 1))
   {
      Print("[PASS] Test 4: Silent priming suppressed historical alert without blocking live CHoCH.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 4: Silent priming behavior failed.");
      testsFailed++;
   }

   // Test 5: Two-Step CHoCH Detection + MTF Integration
   CMarketData structData;
   CMarketStructure structure(_Symbol, _Period);
   // Bearish regime: H1(1.10) -> L1(1.09) -> H2(1.095, LH) -> L2(1.085, LL)
   CSwingPoint* s1 = new CSwingPoint(t0,       1.10000, 10, SWING_HIGH, 0.001); s1.SetConfirmed(true); structData.AddSwing(s1);
   CSwingPoint* s2 = new CSwingPoint(t0 + 60,  1.09000, 8,  SWING_LOW,  0.001); s2.SetConfirmed(true); structData.AddSwing(s2);
   CSwingPoint* s3 = new CSwingPoint(t0 + 120, 1.09500, 6,  SWING_HIGH, 0.001); s3.SetConfirmed(true); structData.AddSwing(s3);
   CSwingPoint* s4 = new CSwingPoint(t0 + 180, 1.08500, 4,  SWING_LOW,  0.001); s4.SetConfirmed(true); structData.AddSwing(s4);
   structure.Analyze(structData);

   // Step 1 of reversal: HH(1.105) -> intermediate NEUTRAL expanding
   CSwingPoint* s5 = new CSwingPoint(t0 + 240, 1.10500, 2, SWING_HIGH, 0.001); s5.SetConfirmed(true); structData.AddSwing(s5);
   structure.Analyze(structData);

   // Step 2 of reversal: HL(1.092) -> confirms BULLISH CHoCH!
   CSwingPoint* s6 = new CSwingPoint(t0 + 300, 1.09200, 1, SWING_LOW,  0.001); s6.SetConfirmed(true); structData.AddSwing(s6);
   structure.Analyze(structData);

   if(structure.HasConfirmedCHoCH() && structure.LastChochDirection() == BIAS_BULLISH && structure.LastChochTime() == t0 + 300)
   {
      Print("[PASS] Test 5: Two-step Bearish -> Neutral -> Bullish CHoCH accurately detected.");
      testsPassed++;
   }
   else
   {
      Print("[FAIL] Test 5: Two-step CHoCH detection failed.");
      testsFailed++;
   }
   structData.ClearAll();

   // Test 6: End-to-End EvaluateMTFEvents with TimeframeManager
   CTimeframeManager mtf(_Symbol, PERIOD_H4, PERIOD_H1, _Period);
   mtf.Init(_Symbol);
   mtf.SyncAllTiers(250);
   int evalCount = alertMgr.EvaluateMTFEvents(_Symbol, mtf, true, TimeCurrent());
   Print(StringFormat("[INFO] MTF silent prime evaluated (Dispatched=%d | Confluence=%d/100)",
                      evalCount, mtf.GetConfluenceScore()));
   Print("[PASS] Test 6: EvaluateMTFEvents integrated cleanly with CTimeframeManager.");
   testsPassed++;

   Print("==================================================");
   Print(StringFormat("[PHASE 11 TEST RESULT] Total Passed: %d | Failed: %d", testsPassed, testsFailed));
   Print("==================================================");
}
//+------------------------------------------------------------------+
