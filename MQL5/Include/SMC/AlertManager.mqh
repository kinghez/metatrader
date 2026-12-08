//+------------------------------------------------------------------+
//|                                                 AlertManager.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_ALERTMANAGER_MQH__
#define __IMSF_ALERTMANAGER_MQH__

#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"
#include "TimeframeManager.mqh"

//+------------------------------------------------------------------+
//| Rate-Limit & Deduplication Bucket per Event Key                  |
//+------------------------------------------------------------------+
struct SAlertRateBucket
{
   string   eventKey;
   datetime lastSentTime;
   ulong    lastEventId;

   SAlertRateBucket()
   {
      eventKey     = "";
      lastSentTime = 0;
      lastEventId  = 0;
   }
};

//+------------------------------------------------------------------+
//| Class CAlertManager                                              |
//| Multi-channel institutional alert router supporting MT5 Desktop  |
//| Popups, Mobile Push (SendNotification), and Discord/Telegram     |
//| Webhooks (WebRequest) with per-event rate-limiting and dedup.    |
//+------------------------------------------------------------------+
class CAlertManager
{
private:
   bool                 m_enabled;
   bool                 m_desktopPopup;
   bool                 m_mobilePush;
   bool                 m_webhookEnabled;
   string               m_webhookUrl;
   bool                 m_webhookIsTelegram;
   string               m_telegramChatId;
   int                  m_cooldownSeconds;
   int                  m_minConfluenceScore;
   bool                 m_dryRun;
   bool                 m_suppressInTester;

   SAlertRateBucket     m_buckets[];
   int                  m_bucketCount;

   int                  m_sentCount;
   int                  m_suppressedCount;
   string               m_lastMessage;
   string               m_lastPayload;
   ENUM_ALERT_EVENT_TYPE m_lastEventType;
   bool                 m_webRequestWarned;

   // Escapes special JSON string characters
   static string EscapeJson(const string text)
   {
      string s = text;
      StringReplace(s, "\\", "\\\\");
      StringReplace(s, "\"", "\\\"");
      StringReplace(s, "\r", "\\r");
      StringReplace(s, "\n", "\\n");
      StringReplace(s, "\t", "\\t");
      return s;
   }

   int FindOrCreateBucket(const string eventKey)
   {
      for(int i = 0; i < m_bucketCount; i++)
      {
         if(m_buckets[i].eventKey == eventKey)
            return i;
      }

      m_bucketCount++;
      ArrayResize(m_buckets, m_bucketCount);
      m_buckets[m_bucketCount - 1].eventKey     = eventKey;
      m_buckets[m_bucketCount - 1].lastSentTime = 0;
      m_buckets[m_bucketCount - 1].lastEventId  = 0;
      return (m_bucketCount - 1);
   }

   bool IsRateLimitedOrDuplicate(const int bucketIdx, const ulong eventId, const datetime nowTime) const
   {
      if(bucketIdx < 0 || bucketIdx >= m_bucketCount)
         return false;

      // Exact same structural/sweep/zone event ID never fires twice
      if(eventId != 0 && m_buckets[bucketIdx].lastEventId == eventId)
         return true;

      // Time-window cooldown prevents notification flooding on volatile candles
      if(m_cooldownSeconds > 0 && m_buckets[bucketIdx].lastSentTime > 0)
      {
         if((nowTime - m_buckets[bucketIdx].lastSentTime) < m_cooldownSeconds)
            return true;
      }

      return false;
   }

   // Dispatches formatted message to enabled MT5 and Webhook channels
   bool DispatchChannels(const string formattedMsg)
   {
      m_lastPayload = BuildWebhookPayload(formattedMsg);

      bool isTester = (MQLInfoInteger(MQL_TESTER) != 0 || MQLInfoInteger(MQL_OPTIMIZATION) != 0);
      if(m_dryRun || (m_suppressInTester && isTester))
         return true;

      bool anyDispatched = false;

      if(m_desktopPopup)
      {
         Alert(formattedMsg);
         anyDispatched = true;
      }

      if(m_mobilePush)
      {
         // MT5 SendNotification enforces a 255-character limit
         string pushMsg = (StringLen(formattedMsg) > 250) ? (StringSubstr(formattedMsg, 0, 247) + "...") : formattedMsg;
         if(SendNotification(pushMsg))
            anyDispatched = true;
         else
            Print(StringFormat("[ALERT WARN] SendNotification failed (Error: %d).", GetLastError()));
      }

      if(m_webhookEnabled && m_webhookUrl != "")
      {
         char postData[];
         int len = StringToCharArray(m_lastPayload, postData, 0, WHOLE_ARRAY, CP_UTF8);
         if(len > 0)
            ArrayResize(postData, len - 1); // Strip trailing null byte for strict JSON endpoints

         char result[];
         string resultHeaders = "";
         string headers = "Content-Type: application/json\r\n";

         ResetLastError();
         int status = WebRequest("POST", m_webhookUrl, headers, 3000, postData, result, resultHeaders);
         if(status >= 200 && status < 300)
         {
            anyDispatched = true;
         }
         else
         {
            int err = GetLastError();
            if(!m_webRequestWarned)
            {
               Print(StringFormat("[ALERT WARN] Webhook POST failed (HTTP=%d, Error=%d). Ensure URL is allowed in Tools->Options->Expert Advisors.",
                                  status, err));
               m_webRequestWarned = true;
            }
         }
      }

      return anyDispatched;
   }

public:
   CAlertManager() :
      m_enabled(true),
      m_desktopPopup(true),
      m_mobilePush(false),
      m_webhookEnabled(false),
      m_webhookUrl(""),
      m_webhookIsTelegram(false),
      m_telegramChatId(""),
      m_cooldownSeconds(300),
      m_minConfluenceScore(65),
      m_dryRun(false),
      m_suppressInTester(true),
      m_bucketCount(0),
      m_sentCount(0),
      m_suppressedCount(0),
      m_lastMessage(""),
      m_lastPayload(""),
      m_lastEventType(ALERT_NONE),
      m_webRequestWarned(false)
   {
      ArrayResize(m_buckets, 0);
   }

   ~CAlertManager()
   {
      ResetRateLimits();
   }

   // Loads configuration from global Settings.mqh input parameters
   void ConfigureFromSettings()
   {
      m_enabled            = InpEnableAlerts;
      m_desktopPopup       = InpAlertDesktopPopup;
      m_mobilePush         = InpAlertMobilePush;
      m_webhookEnabled     = InpAlertWebhook;
      m_webhookUrl         = InpWebhookURL;
      m_webhookIsTelegram  = InpWebhookIsTelegram;
      m_telegramChatId     = InpTelegramChatId;
      m_cooldownSeconds    = MathMax(0, InpAlertCooldownSeconds);
      m_minConfluenceScore = MathMin(100, MathMax(0, InpAlertMinConfluence));
   }

   // Programmatic Configuration Setters
   void SetEnabled(const bool enabled)                { m_enabled = enabled; }
   bool IsEnabled() const                             { return m_enabled; }

   void SetChannels(const bool desktopPopup, const bool mobilePush, const bool webhook)
   {
      m_desktopPopup   = desktopPopup;
      m_mobilePush     = mobilePush;
      m_webhookEnabled = webhook;
   }

   void SetWebhook(const string url, const bool isTelegram = false, const string telegramChatId = "")
   {
      m_webhookUrl        = url;
      m_webhookIsTelegram = isTelegram;
      m_telegramChatId    = telegramChatId;
      m_webRequestWarned  = false;
   }

   void SetCooldownSeconds(const int seconds)         { m_cooldownSeconds = MathMax(0, seconds); }
   int  GetCooldownSeconds() const                    { return m_cooldownSeconds; }

   void SetMinConfluenceScore(const int score)        { m_minConfluenceScore = MathMin(100, MathMax(0, score)); }
   int  GetMinConfluenceScore() const                 { return m_minConfluenceScore; }

   void SetDryRun(const bool dryRun)                  { m_dryRun = dryRun; }
   void SetSuppressInTester(const bool suppress)      { m_suppressInTester = suppress; }

   void ResetRateLimits()
   {
      m_bucketCount = 0;
      ArrayFree(m_buckets);
      ArrayResize(m_buckets, 0);
   }

   void ResetStats()
   {
      m_sentCount       = 0;
      m_suppressedCount = 0;
      m_lastMessage     = "";
      m_lastPayload     = "";
      m_lastEventType   = ALERT_NONE;
   }

   int                   GetSentCount() const         { return m_sentCount; }
   int                   GetSuppressedCount() const   { return m_suppressedCount; }
   string                GetLastMessage() const       { return m_lastMessage; }
   string                GetLastPayload() const       { return m_lastPayload; }
   ENUM_ALERT_EVENT_TYPE GetLastEventType() const     { return m_lastEventType; }

   static string EventTypeToString(const ENUM_ALERT_EVENT_TYPE eventType)
   {
      switch(eventType)
      {
         case ALERT_HTF_ZONE_TAP: return "HTF_ZONE_TAP";
         case ALERT_LTF_SWEEP:    return "LTF_SWEEP";
         case ALERT_CHOCH:        return "CHOCH";
         default:                 return "INFO";
      }
   }

   // Formats JSON payload for Discord or Telegram Bot API webhooks
   string BuildWebhookPayload(const string message) const
   {
      string escapedMsg = EscapeJson(message);
      if(m_webhookIsTelegram)
      {
         string escapedChat = EscapeJson(m_telegramChatId);
         return StringFormat("{\"chat_id\":\"%s\",\"text\":\"%s\"}", escapedChat, escapedMsg);
      }
      return StringFormat("{\"content\":\"%s\"}", escapedMsg);
   }

   //+------------------------------------------------------------------+
   //| Rate-Limited & Deduplicated Alert Dispatcher                     |
   //+------------------------------------------------------------------+
   bool TriggerAlert(const ENUM_ALERT_EVENT_TYPE eventType,
                     const string eventKey,
                     const ulong eventId,
                     const string title,
                     const string details,
                     const datetime nowOverride = 0,
                     const bool silentPrime = false)
   {
      if(!m_enabled || eventType == ALERT_NONE)
         return false;

      datetime nowTime = (nowOverride > 0) ? nowOverride : TimeCurrent();
      int bucketIdx = FindOrCreateBucket(eventKey);

      if(IsRateLimitedOrDuplicate(bucketIdx, eventId, nowTime))
      {
         if(!silentPrime)
            m_suppressedCount++;
         return false;
      }

      // Record eventId unconditionally; start cooldown timer only on actual dispatch
      m_buckets[bucketIdx].lastEventId = eventId;
      if(silentPrime)
         return false;

      m_buckets[bucketIdx].lastSentTime = nowTime;

      string formattedMsg = StringFormat("[IMSF %s] %s | %s",
                                         EventTypeToString(eventType),
                                         title,
                                         details);

      m_lastMessage   = formattedMsg;
      m_lastEventType = eventType;
      m_sentCount++;

      DispatchChannels(formattedMsg);
      return true;
   }

   //+------------------------------------------------------------------+
   //| Evaluates all Phase 11 Institutional Events from MTF Engine      |
   //| 1. High-confluence HTF Zone / Order Block tapped                 |
   //| 2. Liquidity sweep confirmed on lower timeframe                  |
   //| 3. Confirmed Change of Character (CHoCH)                         |
   //+------------------------------------------------------------------+
   int EvaluateMTFEvents(const string symbol,
                         const CTimeframeManager &mtf,
                         const bool silentPrime = false,
                         const datetime nowOverride = 0)
   {
      if(!m_enabled)
         return 0;

      int alertsSent = 0;
      int confluence = mtf.GetConfluenceScore();
      string macroTfStr   = CUtilities::PeriodToString(mtf.MacroTimeframe());
      string setupTfStr   = CUtilities::PeriodToString(mtf.SetupTimeframe());
      ENUM_TIMEFRAMES trigTF = (mtf.TriggerTimeframe() == PERIOD_CURRENT) ? (ENUM_TIMEFRAMES)_Period : mtf.TriggerTimeframe();
      string triggerTfStr = CUtilities::PeriodToString(trigTF);

      //--- 1. High-Confluence Zone / OB Tapped on HTF (Macro)
      if(confluence >= m_minConfluenceScore)
      {
         double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
         if(bid > 0.0)
         {
            SZone tappedZone;
            if(mtf.IsPriceInMacroZone(bid, ZONE_NONE, tappedZone))
            {
               string zDir = (tappedZone.type == ZONE_DEMAND) ? "DEMAND" : "SUPPLY";
               string key  = "HTF_ZONE:" + symbol + ":" + zDir;
               string title   = StringFormat("%s %s %s Zone Tap", symbol, macroTfStr, zDir);
               string details = StringFormat("Price=%.5f inside [%.5f - %.5f] | ZoneScore=%d | MTF=%d/100",
                                             bid, tappedZone.bottomPrice, tappedZone.topPrice,
                                             tappedZone.strengthScore, confluence);

               if(TriggerAlert(ALERT_HTF_ZONE_TAP, key, tappedZone.id, title, details, nowOverride, silentPrime))
                  alertsSent++;
            }
            else
            {
               SOrderBlock tappedOB;
               bool obHit = mtf.IsPriceInMacroOrderBlock(bid, true, tappedOB) ||
                            mtf.IsPriceInMacroOrderBlock(bid, false, tappedOB);
               if(obHit)
               {
                  string obDir = tappedOB.isBullish ? "BULL_OB" : "BEAR_OB";
                  string key   = "HTF_OB:" + symbol + ":" + obDir;
                  string title   = StringFormat("%s %s %s Tapped", symbol, macroTfStr, obDir);
                  string details = StringFormat("Price=%.5f inside [%.5f - %.5f] | MTF=%d/100",
                                                bid, tappedOB.lowPrice, tappedOB.highPrice, confluence);

                  if(TriggerAlert(ALERT_HTF_ZONE_TAP, key, tappedOB.id, title, details, nowOverride, silentPrime))
                     alertsSent++;
               }
            }
         }
      }

      //--- 2. Liquidity Sweep Confirmed on Lower Timeframe (Trigger)
      if(mtf.HasActiveTriggerSweep())
      {
         SLiquiditySweep sweep = mtf.GetLatestTriggerSweep();
         // Trigger only on freshly confirmed sweep (bar 1 or bar 2)
         if(sweep.time > 0 && sweep.barIndex >= 1 && sweep.barIndex <= 2)
         {
            string dirTag  = sweep.isBullishSweep ? "BULL" : "BEAR";
            string poolTag = sweep.isPoolSweep ? ((sweep.poolType == LIQ_EQH) ? " [EQH]" : " [EQL]") : "";
            string key     = "LTF_SWEEP:" + symbol + ":" + dirTag;
            string title   = StringFormat("%s %s %s Sweep%s", symbol, triggerTfStr, dirTag, poolTag);
            string details = StringFormat("Swept=%.5f | Wick=%.5f | MTF=%d/100",
                                          sweep.sweepPrice, sweep.extremeWickPrice, confluence);

            if(TriggerAlert(ALERT_LTF_SWEEP, key, sweep.id, title, details, nowOverride, silentPrime))
               alertsSent++;
         }
      }

      //--- 3. Confirmed Change of Character (CHoCH) on Trigger or Setup Tier
      if(mtf.HasTriggerCHoCH() &&
         EvaluateCHoCH(symbol, triggerTfStr, "Structural Reversal", mtf.GetTriggerCHoCHDirection(),
                       mtf.GetTriggerCHoCHTime(), mtf.GetConfluenceSummary(), nowOverride, silentPrime))
      {
         alertsSent++;
      }

      if(mtf.HasSetupCHoCH() &&
         EvaluateCHoCH(symbol, setupTfStr, "Setup Reversal", mtf.GetSetupCHoCHDirection(),
                       mtf.GetSetupCHoCHTime(), mtf.GetConfluenceSummary(), nowOverride, silentPrime))
      {
         alertsSent++;
      }

      return alertsSent;
   }

private:
   bool EvaluateCHoCH(const string symbol,
                      const string tfStr,
                      const string label,
                      const ENUM_TREND_BIAS dir,
                      const datetime chochTime,
                      const string summary,
                      const datetime nowOverride,
                      const bool silentPrime)
   {
      string dirStr  = CUtilities::BiasToString(dir);
      string key     = "CHOCH:" + symbol + ":" + tfStr + ":" + dirStr;
      string title   = StringFormat("%s %s %s CHoCH", symbol, tfStr, dirStr);
      string details = StringFormat("%s -> %s | %s", label, dirStr, summary);
      return TriggerAlert(ALERT_CHOCH, key, (ulong)chochTime, title, details, nowOverride, silentPrime);
   }
};

#endif // __IMSF_ALERTMANAGER_MQH__
