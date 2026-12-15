//+------------------------------------------------------------------+
//|                                              PortfolioEngine.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_PORTFOLIOENGINE_MQH__
#define __IMSF_PORTFOLIOENGINE_MQH__

#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"
#include "TimeframeManager.mqh"
#include "SignalGenerator.mqh"

//+------------------------------------------------------------------+
//| Per-Asset Configuration Profile (Headless)                       |
//+------------------------------------------------------------------+
struct SPortfolioSlotConfig
{
   string          rawToken;
   string          symbol;
   ENUM_TIMEFRAMES macroTF;
   ENUM_TIMEFRAMES setupTF;
   ENUM_TIMEFRAMES triggerTF;
   int             triggerSwingLeft;
   int             triggerSwingRight;
   int             triggerMinSwingBars;
   bool            persistBiasOnRange;
   int             minConfluenceScore;
   bool            requireHTFPOI;
   bool            requireSetupHarmony;
   bool            requireFVGMitigation;
   bool            requireSweepOrCHoCH;
   bool            requireCandleConfirm;
   double          maxTriggerBodyAtr;
   bool            useLimitEntry;
   int             limitExpiryBars;
   bool            useMLFilter;
   double          mlMinProbability;
   double          fvgProximityAtr;
   double          minStopAtrMult;
   double          slAtrBuffer;
   bool            useSessionFilter;
   int             sessionStartHour;
   int             sessionEndHour;
   bool            enableBreakEven;
   double          breakEvenAtrMult;
   double          breakEvenTriggerR;
   double          breakEvenLockR;
   bool            enablePartialTP;
   double          partialTriggerR;
   double          partialFraction;
   bool            enableTrailingStop;
   double          trailingStopAtrMult;
   double          riskPercent;
   double          minRiskReward;
   string          profileTag;

   SPortfolioSlotConfig()
   {
      rawToken             = "";
      symbol               = "";
      macroTF              = PERIOD_H4;
      setupTF              = PERIOD_H1;
      triggerTF            = PERIOD_CURRENT;
      triggerSwingLeft     = 5;
      triggerSwingRight    = 5;
      triggerMinSwingBars  = 8;
      persistBiasOnRange   = false;
      minConfluenceScore   = 70;
      requireHTFPOI        = true;
      requireSetupHarmony  = true;
      requireFVGMitigation = true;
      requireSweepOrCHoCH  = false;
      requireCandleConfirm = true;
      maxTriggerBodyAtr    = 1.2;
      useLimitEntry        = false;
      limitExpiryBars      = 4;
      useMLFilter          = false;
      mlMinProbability     = 0.0;
      fvgProximityAtr      = 0.50;
      minStopAtrMult       = 1.2;
      slAtrBuffer          = 0.5;
      useSessionFilter     = false;
      sessionStartHour     = 7;
      sessionEndHour       = 17;
      enableBreakEven      = true;
      breakEvenAtrMult     = 1.5;
      breakEvenTriggerR    = 1.5;
      breakEvenLockR       = 0.15;
      enablePartialTP      = true;
      partialTriggerR      = 1.1;
      partialFraction      = 0.50;
      enableTrailingStop   = false;
      trailingStopAtrMult  = 1.5;
      riskPercent          = 1.0;
      minRiskReward        = 2.0;
      profileTag           = "Custom";
   }
};

//+------------------------------------------------------------------+
//| Headless Per-Asset Portfolio Worker                              |
//+------------------------------------------------------------------+
class CPortfolioSlot
{
public:
   SPortfolioSlotConfig config;
   CTimeframeManager    mtf;
   CSignalGenerator     signalGen;
   int                  atrHandle;
   datetime             lastBarTime;
   datetime             lastTradedSignalTime;
   datetime             lastTradedBarTime;
   bool                 initialSyncReady;
   bool                 alertsPrimed;
   bool                 initialized;
   int                  atrPeriodCached;
   ulong                magicCached;
   bool                 multiModeCached;
   datetime             lastInitRetryDay;
   ulong                lastSyncRetryMs;
   int                  syncRetryCount;

   CPortfolioSlot() :
      atrHandle(INVALID_HANDLE),
      lastBarTime(0),
      lastTradedSignalTime(0),
      lastTradedBarTime(0),
      initialSyncReady(false),
      alertsPrimed(false),
      initialized(false),
      atrPeriodCached(14),
      magicCached(0),
      multiModeCached(false),
      lastInitRetryDay(0),
      lastSyncRetryMs(0),
      syncRetryCount(0)
   {
   }

   ~CPortfolioSlot()
   {
      Release();
   }

   void Release()
   {
      if(atrHandle != INVALID_HANDLE)
      {
         IndicatorRelease(atrHandle);
         atrHandle = INVALID_HANDLE;
      }
      initialized = false;
   }

   string LastSignalVarName(const ulong magicNumber, const bool multiAssetMode) const
   {
      if(!multiAssetMode)
         return StringFormat("IMSF_LASTSIG_%s_%I64u", config.symbol, magicNumber);
      return StringFormat("IMSF_LASTSIG_%s_%s_%I64u",
                          config.symbol,
                          CUtilities::PeriodToString(config.triggerTF),
                          magicNumber);
   }

   void RestorePersistentState(const ulong magicNumber, const bool multiAssetMode)
   {
      string sigVar = LastSignalVarName(magicNumber, multiAssetMode);
      if(GlobalVariableCheck(sigVar))
         lastTradedSignalTime = (datetime)GlobalVariableGet(sigVar);
   }

   void PersistLastTradedTimes(const ulong magicNumber, const bool multiAssetMode) const
   {
      GlobalVariableSet(LastSignalVarName(magicNumber, multiAssetMode), (double)lastTradedSignalTime);
   }

   bool InitSlot(const SPortfolioSlotConfig &cfg,
                 const int atrPeriod,
                 const ulong magicNumber,
                 const bool multiAssetMode)
   {
      Release();
      config               = cfg;
      atrPeriodCached      = atrPeriod;
      magicCached          = magicNumber;
      multiModeCached      = multiAssetMode;
      lastBarTime          = 0;
      lastTradedBarTime    = 0;
      lastTradedSignalTime = 0;
      initialSyncReady     = false;
      alertsPrimed         = false;
      lastSyncRetryMs      = 0;
      syncRetryCount       = 0;

      RestorePersistentState(magicNumber, multiAssetMode);

      // Ensure MarketWatch subscription for non-chart symbols in live & tester modes
      if(MQLInfoInteger(MQL_TESTER) == 0)
         SymbolSelect(config.symbol, true);

      atrHandle = iATR(config.symbol, config.triggerTF, atrPeriod);
      if(atrHandle == INVALID_HANDLE)
         return false;

      signalGen.SetMinRiskReward(config.minRiskReward);
      signalGen.SetMinConfluenceScore(config.minConfluenceScore);
      signalGen.SetSlAtrBuffer(config.slAtrBuffer);
      signalGen.SetFvgProximityAtr(config.fvgProximityAtr);
      signalGen.SetStopAtrBounds(config.minStopAtrMult, 5.0);
      signalGen.SetRequireHTFPOI(config.requireHTFPOI);
      signalGen.SetRequireSetupAlignment(config.requireSetupHarmony);
      signalGen.SetRequireFVGOnly(config.requireFVGMitigation);
      signalGen.SetRequireFVGOrSweep(true);
      signalGen.SetRequireSweepOrCHoCH(config.requireSweepOrCHoCH);
      signalGen.SetRequireRejectionCandle(config.requireCandleConfirm);
      signalGen.SetMaxTriggerBodyAtr(config.maxTriggerBodyAtr);

      mtf.SetTimeframes(config.macroTF, config.setupTF, config.triggerTF, false);
      mtf.SetTriggerSwingParams(config.triggerSwingLeft, config.triggerSwingRight, config.triggerMinSwingBars);
      mtf.SetStructurePersistence(config.persistBiasOnRange);
      if(!mtf.Init(config.symbol))
      {
         Release();
         return false;
      }

      mtf.RequestHistorySync();
      mtf.SyncAllTiers(250);
      CMarketData* triggerData = mtf.GetTriggerData();
      bool isTester = (MQLInfoInteger(MQL_TESTER) != 0);
      initialSyncReady = mtf.IsReady() || (isTester && triggerData != NULL && triggerData.TotalSwings() >= 2);
      initialized = true;
      return true;
   }

   bool EnsureInitialized()
   {
      if(initialized)
         return true;

      datetime today = TimeCurrent() / 86400;
      if(today == lastInitRetryDay)
         return false;
      lastInitRetryDay = today;

      if(Bars(config.symbol, config.triggerTF) < 30)
         return false;

      return InitSlot(config, atrPeriodCached, magicCached, multiModeCached);
   }

   double GetCachedATR() const
   {
      if(atrHandle != INVALID_HANDLE && BarsCalculated(atrHandle) > 1)
      {
         double buf[];
         ArraySetAsSeries(buf, true);
         if(CopyBuffer(atrHandle, 0, 1, 1, buf) > 0 &&
            buf[0] > 0.0 && buf[0] != EMPTY_VALUE && MathIsValidNumber(buf[0]))
         {
            return buf[0];
         }
      }

      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      int copied = CopyRates(config.symbol, config.triggerTF, 0, atrPeriodCached + 3, rates);
      return CUtilities::CalculateATRFromRates(rates, copied, atrPeriodCached);
   }
};

//+------------------------------------------------------------------+
//| Portfolio Symbol Parsing, Broker Mapping & Preset Helpers        |
//+------------------------------------------------------------------+
class CPortfolioHelper
{
public:
   static string TrimWhitespace(const string s)
   {
      string res = s;
      StringTrimLeft(res);
      StringTrimRight(res);
      return res;
   }

   static ENUM_TIMEFRAMES ParseTimeframeToken(const string tfRaw)
   {
      string t = TrimWhitespace(tfRaw);
      StringToUpper(t);
      if(t == "M1")  return PERIOD_M1;
      if(t == "M5")  return PERIOD_M5;
      if(t == "M15") return PERIOD_M15;
      if(t == "M30") return PERIOD_M30;
      if(t == "H1")  return PERIOD_H1;
      if(t == "H4")  return PERIOD_H4;
      if(t == "D1")  return PERIOD_D1;
      if(t == "W1")  return PERIOD_W1;
      if(t == "MN1") return PERIOD_MN1;
      return PERIOD_CURRENT;
   }

   // Splits optional ":TF" suffix (e.g. "EURUSD:M15" or "US Tech 100:M15")
   static void ParsePortfolioEntry(const string rawEntry, string &outSymbolToken, ENUM_TIMEFRAMES &outTfOverride)
   {
      string clean = TrimWhitespace(rawEntry);
      outSymbolToken = clean;
      outTfOverride  = PERIOD_CURRENT;

      int colonPos = StringFind(clean, ":");
      while(colonPos >= 0)
      {
         int nextPos = StringFind(clean, ":", colonPos + 1);
         if(nextPos < 0)
            break;
         colonPos = nextPos;
      }

      if(colonPos > 0)
      {
         string maybeTf = StringSubstr(clean, colonPos + 1);
         ENUM_TIMEFRAMES parsed = ParseTimeframeToken(maybeTf);
         if(parsed != PERIOD_CURRENT)
         {
            outSymbolToken = TrimWhitespace(StringSubstr(clean, 0, colonPos));
            outTfOverride  = parsed;
         }
      }
   }

   static int SplitPortfolioTokens(const string rawCsv, string &outTokens[])
   {
      ArrayResize(outTokens, 0);
      string normalized = rawCsv;
      StringReplace(normalized, ";", ",");

      string parts[];
      int count = StringSplit(normalized, ',', parts);
      for(int i = 0; i < count; i++)
      {
         string tok = TrimWhitespace(parts[i]);
         if(tok == "")
            continue;
         int n = ArraySize(outTokens);
         ArrayResize(outTokens, n + 1);
         outTokens[n] = tok;
      }
      return ArraySize(outTokens);
   }

   // Normalizes symbol string into canonical asset family for preset profile lookup
   static string CanonicalAssetKey(const string symbolName)
   {
      string u = TrimWhitespace(symbolName);
      StringToUpper(u);

      if(StringFind(u, "XAUUSD") >= 0 || StringFind(u, "GOLD") >= 0)
         return "XAUUSD";
      if(StringFind(u, "GBPUSD") >= 0)
         return "GBPUSD";
      if(StringFind(u, "EURUSD") >= 0)
         return "EURUSD";
      if(StringFind(u, "USDJPY") >= 0)
         return "USDJPY";
      if(StringFind(u, "GBPNZD") >= 0)
         return "GBPNZD";
      if(StringFind(u, "EURGBP") >= 0)
         return "EURGBP";
      if(StringFind(u, "USDCHF") >= 0)
         return "USDCHF";
      if(StringFind(u, "VOLATILITY 50 (1S)") >= 0 || StringFind(u, "1HZ50V") >= 0)
         return "V50_1S";
      if(StringFind(u, "DEX 900 DOWN") >= 0)
         return "DEX900DOWN";
      if(StringFind(u, "US TECH 100") >= 0 || StringFind(u, "US100") >= 0 ||
         StringFind(u, "NAS100") >= 0 || StringFind(u, "USTEC") >= 0 ||
         StringFind(u, "NASDAQ") >= 0)
         return "US100";

      return u;
   }

   // Resolves exact or suffixed/aliased broker symbol from MarketWatch/Server
   static bool ResolveBrokerSymbol(const string requestedToken, string &outBrokerSymbol)
   {
      string req = TrimWhitespace(requestedToken);
      if(req == "")
         return false;

      if(SymbolInfoInteger(req, SYMBOL_EXIST) != 0)
      {
         outBrokerSymbol = req;
         return true;
      }

      string reqUpper = req;
      StringToUpper(reqUpper);
      string canonical = CanonicalAssetKey(req);

      string bestMatch = "";
      int bestLen = 999999;

      int total = SymbolsTotal(false);
      for(int i = 0; i < total; i++)
      {
         string cand = SymbolName(i, false);
         string candUpper = cand;
         StringToUpper(candUpper);

         if(candUpper == reqUpper)
         {
            outBrokerSymbol = cand;
            return true;
         }

         bool match = false;
         if(StringFind(candUpper, reqUpper) == 0)
         {
            match = true;
         }
         else if(canonical == "US100")
         {
            if(StringFind(candUpper, "US TECH 100") >= 0 ||
               StringFind(candUpper, "US100") >= 0 ||
               StringFind(candUpper, "NAS100") >= 0 ||
               StringFind(candUpper, "USTEC") >= 0)
               match = true;
         }
         else if(canonical == "XAUUSD" && StringFind(candUpper, "GOLD") == 0)
         {
            match = true;
         }

         if(match && StringLen(cand) < bestLen)
         {
            bestMatch = cand;
            bestLen   = StringLen(cand);
         }
      }

      if(bestMatch != "")
      {
         outBrokerSymbol = bestMatch;
         return true;
      }

      return false;
   }

   // Applies verified Presets/*.set parameters onto a portfolio slot config
   static void ApplyVerifiedProfile(const string canonicalKey,
                                    const ENUM_TIMEFRAMES tfOverride,
                                    const ENUM_TIMEFRAMES fallbackPeriod,
                                    SPortfolioSlotConfig &cfg)
   {
      if(canonicalKey == "XAUUSD")
      {
         cfg.macroTF              = PERIOD_H4;
         cfg.setupTF              = PERIOD_H1;
         cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_M15;
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = false;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.fvgProximityAtr      = 0.50;
         cfg.minStopAtrMult       = 1.2;
         cfg.maxTriggerBodyAtr    = 0.0;
         cfg.useLimitEntry        = true;
         cfg.limitExpiryBars      = 4;
         cfg.useMLFilter          = true;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = false;
         cfg.enableBreakEven      = false;
         cfg.enablePartialTP      = false;
         cfg.enableTrailingStop   = false;
         cfg.profileTag           = "XAUUSD_M15_ML_NoBE";
         return;
      }

      if(canonicalKey == "GBPUSD")
      {
         cfg.macroTF              = PERIOD_D1;
         cfg.setupTF              = PERIOD_H4;
         cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_H1;
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = true;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.fvgProximityAtr      = 0.25;
         cfg.minStopAtrMult       = 1.5;
         cfg.maxTriggerBodyAtr    = 1.2;
         cfg.useLimitEntry        = false;
         cfg.useMLFilter          = false;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = true;
         cfg.sessionStartHour     = 7;
         cfg.sessionEndHour       = 17;
         cfg.enableBreakEven      = true;
         cfg.breakEvenAtrMult     = 1.5;
         cfg.breakEvenTriggerR    = 1.5;
         cfg.breakEvenLockR       = 0.15;
         cfg.enablePartialTP      = true;
         cfg.partialTriggerR      = 1.1;
         cfg.partialFraction      = 0.50;
         cfg.enableTrailingStop   = false;
         cfg.profileTag           = "GBPUSD_D1H4H1_SessionSwing";
         return;
      }

      if(canonicalKey == "EURUSD")
      {
         if(tfOverride == PERIOD_M15)
         {
            cfg.macroTF              = PERIOD_H4;
            cfg.setupTF              = PERIOD_H1;
            cfg.triggerTF            = PERIOD_M15;
            cfg.fvgProximityAtr      = 0.50;
            cfg.useLimitEntry        = true;
            cfg.limitExpiryBars      = 4;
            cfg.profileTag           = "EURUSD_M15_LimitIntraday";
         }
         else
         {
            cfg.macroTF              = PERIOD_D1;
            cfg.setupTF              = PERIOD_H4;
            cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_H1;
            cfg.fvgProximityAtr      = 0.25;
            cfg.useLimitEntry        = false;
            cfg.profileTag           = "EURUSD_D1H4H1_Swing";
         }
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = false;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.minStopAtrMult       = 1.5;
         cfg.maxTriggerBodyAtr    = 1.2;
         cfg.useMLFilter          = false;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = false;
         cfg.enableBreakEven      = true;
         cfg.breakEvenAtrMult     = 1.5;
         cfg.breakEvenTriggerR    = 1.5;
         cfg.breakEvenLockR       = 0.15;
         cfg.enablePartialTP      = true;
         cfg.partialTriggerR      = 1.1;
         cfg.partialFraction      = 0.50;
         cfg.enableTrailingStop   = false;
         return;
      }

      if(canonicalKey == "US100")
      {
         cfg.macroTF              = PERIOD_H4;
         cfg.setupTF              = PERIOD_H1;
         cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_M15;
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = false;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.fvgProximityAtr      = 0.50;
         cfg.minStopAtrMult       = 1.2;
         cfg.maxTriggerBodyAtr    = 0.0;
         cfg.useLimitEntry        = true;
         cfg.limitExpiryBars      = 4;
         cfg.useMLFilter          = false;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = true;
         cfg.sessionStartHour     = 7;
         cfg.sessionEndHour       = 20;
         cfg.enableBreakEven      = false;
         cfg.enablePartialTP      = false;
         cfg.enableTrailingStop   = false;
         cfg.profileTag           = "US100_M15_SessionLimit";
         return;
      }

      if(canonicalKey == "USDJPY")
      {
         cfg.macroTF              = PERIOD_H4;
         cfg.setupTF              = PERIOD_H1;
         cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_M15;
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = false;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.fvgProximityAtr      = 0.50;
         cfg.minStopAtrMult       = 1.5;
         cfg.maxTriggerBodyAtr    = 1.2;
         cfg.useLimitEntry        = true;
         cfg.limitExpiryBars      = 4;
         cfg.useMLFilter          = false;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = false;
         cfg.enableBreakEven      = true;
         cfg.breakEvenAtrMult     = 1.5;
         cfg.breakEvenTriggerR    = 1.0;
         cfg.breakEvenLockR       = 0.0;
         cfg.enablePartialTP      = false;
         cfg.enableTrailingStop   = false;
         cfg.profileTag           = "USDJPY_M15_Intraday";
         return;
      }

      if(canonicalKey == "GBPNZD")
      {
         cfg.macroTF              = PERIOD_D1;
         cfg.setupTF              = PERIOD_H4;
         cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_H1;
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = false;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.fvgProximityAtr      = 0.25;
         cfg.minStopAtrMult       = 1.5;
         cfg.maxTriggerBodyAtr    = 1.2;
         cfg.useLimitEntry        = false;
         cfg.useMLFilter          = false;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = true;
         cfg.sessionStartHour     = 7;
         cfg.sessionEndHour       = 17;
         cfg.enableBreakEven      = true;
         cfg.breakEvenAtrMult     = 1.5;
         cfg.breakEvenTriggerR    = 1.5;
         cfg.breakEvenLockR       = 0.15;
         cfg.enablePartialTP      = true;
         cfg.partialTriggerR      = 1.1;
         cfg.partialFraction      = 0.50;
         cfg.enableTrailingStop   = false;
         cfg.profileTag           = "GBPNZD_D1H4H1_SessionSwing";
         return;
      }

      if(canonicalKey == "EURGBP")
      {
         cfg.macroTF              = PERIOD_D1;
         cfg.setupTF              = PERIOD_H4;
         cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_H1;
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = true;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.fvgProximityAtr      = 0.25;
         cfg.minStopAtrMult       = 1.5;
         cfg.maxTriggerBodyAtr    = 1.2;
         cfg.useLimitEntry        = false;
         cfg.useMLFilter          = false;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = true;
         cfg.sessionStartHour     = 7;
         cfg.sessionEndHour       = 17;
         cfg.enableBreakEven      = true;
         cfg.breakEvenAtrMult     = 1.5;
         cfg.breakEvenTriggerR    = 1.5;
         cfg.breakEvenLockR       = 0.15;
         cfg.enablePartialTP      = true;
         cfg.partialTriggerR      = 1.1;
         cfg.partialFraction      = 0.50;
         cfg.enableTrailingStop   = false;
         cfg.profileTag           = "EURGBP_D1H4H1_SessionSwing";
         return;
      }

      if(canonicalKey == "USDCHF")
      {
         cfg.macroTF              = PERIOD_D1;
         cfg.setupTF              = PERIOD_H4;
         cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_H1;
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = false;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.fvgProximityAtr      = 0.25;
         cfg.minStopAtrMult       = 1.5;
         cfg.maxTriggerBodyAtr    = 1.2;
         cfg.useLimitEntry        = false;
         cfg.useMLFilter          = false;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = false;
         cfg.enableBreakEven      = false;
         cfg.enablePartialTP      = false;
         cfg.enableTrailingStop   = false;
         cfg.profileTag           = "USDCHF_D1H4H1_NoBE";
         return;
      }

      if(canonicalKey == "DEX900DOWN")
      {
         cfg.macroTF              = PERIOD_D1;
         cfg.setupTF              = PERIOD_H4;
         cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_H1;
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = false;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.fvgProximityAtr      = 0.25;
         cfg.minStopAtrMult       = 1.5;
         cfg.maxTriggerBodyAtr    = 0.0;
         cfg.useLimitEntry        = false;
         cfg.useMLFilter          = false;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = false;
         cfg.enableBreakEven      = true;
         cfg.breakEvenAtrMult     = 1.5;
         cfg.breakEvenTriggerR    = 1.5;
         cfg.breakEvenLockR       = 0.15;
         cfg.enablePartialTP      = true;
         cfg.partialTriggerR      = 1.1;
         cfg.partialFraction      = 0.50;
         cfg.enableTrailingStop   = false;
         cfg.profileTag           = "DEX900DOWN_H1_SynSwing";
         return;
      }

      if(canonicalKey == "V50_1S")
      {
         cfg.macroTF              = PERIOD_D1;
         cfg.setupTF              = PERIOD_H4;
         cfg.triggerTF            = (tfOverride != PERIOD_CURRENT) ? tfOverride : PERIOD_H1;
         cfg.triggerSwingLeft     = 5;
         cfg.triggerSwingRight    = 5;
         cfg.triggerMinSwingBars  = 8;
         cfg.persistBiasOnRange   = true;
         cfg.requireHTFPOI        = true;
         cfg.requireSetupHarmony  = true;
         cfg.requireFVGMitigation = true;
         cfg.requireSweepOrCHoCH  = false;
         cfg.requireCandleConfirm = true;
         cfg.fvgProximityAtr      = 0.25;
         cfg.minStopAtrMult       = 1.5;
         cfg.maxTriggerBodyAtr    = 0.0;
         cfg.useLimitEntry        = false;
         cfg.useMLFilter          = false;
         cfg.mlMinProbability     = 0.0;
         cfg.useSessionFilter     = false;
         cfg.enableBreakEven      = true;
         cfg.breakEvenAtrMult     = 1.5;
         cfg.breakEvenTriggerR    = 1.5;
         cfg.breakEvenLockR       = 0.15;
         cfg.enablePartialTP      = true;
         cfg.partialTriggerR      = 1.1;
         cfg.partialFraction      = 0.50;
         cfg.enableTrailingStop   = false;
         cfg.profileTag           = "V50_1s_H1_SynSwing";
         return;
      }

      // Generic fallback for custom symbols added to InpPortfolioSymbols
      if(tfOverride != PERIOD_CURRENT)
         cfg.triggerTF = tfOverride;
      else if(cfg.triggerTF == PERIOD_CURRENT)
         cfg.triggerTF = (fallbackPeriod != PERIOD_CURRENT) ? fallbackPeriod : PERIOD_H1;

      if(cfg.triggerTF == PERIOD_H1)
      {
         cfg.macroTF = PERIOD_D1;
         cfg.setupTF = PERIOD_H4;
      }
      else if(cfg.triggerTF == PERIOD_M15)
      {
         cfg.macroTF = PERIOD_H4;
         cfg.setupTF = PERIOD_H1;
      }
      cfg.profileTag = "Generic_" + CUtilities::PeriodToString(cfg.triggerTF);
   }
};

#endif // __IMSF_PORTFOLIOENGINE_MQH__
