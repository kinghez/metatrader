//+------------------------------------------------------------------+
//|                                             TimeframeManager.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_TIMEFRAMEMANAGER_MQH__
#define __IMSF_TIMEFRAMEMANAGER_MQH__

#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"
#include "MarketData.mqh"
#include "SwingDetector.mqh"
#include "MarketStructure.mqh"
#include "ZoneEngine.mqh"
#include "FVGEngine.mqh"
#include "OrderBlockEngine.mqh"
#include "LiquidityEngine.mqh"

//+------------------------------------------------------------------+
//| Class CTimeframeManager                                          |
//| Coordinates multi-timeframe synchronization (Macro, Setup, and   |
//| Trigger tiers), eliminates async data lag, and calculates a      |
//| multi-tier confluence score and systemic directional bias.       |
//+------------------------------------------------------------------+
class CTimeframeManager
{
private:
   string               m_symbol;
   ENUM_TIMEFRAMES      m_macroTF;   // Tier 1: Macro Trend & Major Liquidity (e.g. H4/D1)
   ENUM_TIMEFRAMES      m_setupTF;   // Tier 2: Intermediate Setup & Retracements (e.g. H1)
   ENUM_TIMEFRAMES      m_triggerTF; // Tier 3: Micro Trigger & Execution (e.g. M15/M5/Current)

   CMarketData          m_macroData;
   CMarketData          m_setupData;
   CMarketData          m_triggerData;

   CSwingDetector       m_macroDetector;
   CSwingDetector       m_setupDetector;
   CSwingDetector       m_triggerDetector;

   CMarketStructure     m_macroStructure;
   CMarketStructure     m_setupStructure;
   CMarketStructure     m_triggerStructure;

   CZoneEngine          m_macroZoneEngine;
   CZoneEngine          m_setupZoneEngine;
   CZoneEngine          m_triggerZoneEngine;

   COrderBlockEngine    m_macroOBEngine;
   COrderBlockEngine    m_setupOBEngine;
   COrderBlockEngine    m_triggerOBEngine;

   CFVGEngine           m_macroFVGEngine;
   CFVGEngine           m_setupFVGEngine;
   CFVGEngine           m_triggerFVGEngine;

   CLiquidityEngine     m_macroLiqEngine;
   CLiquidityEngine     m_setupLiqEngine;
   CLiquidityEngine     m_triggerLiqEngine;

   ENUM_TREND_BIAS      m_confluenceBias;
   int                  m_confluenceScore;
   datetime             m_lastMacroBarTime;
   datetime             m_lastSetupBarTime;

   // Internal: Checks and initiates background server synchronization for secondary timeframe
   bool EnsureHistorySynchronized(const string symbol, const ENUM_TIMEFRAMES tf)
   {
      if(!SeriesInfoInteger(symbol, tf, SERIES_SYNCHRONIZED))
      {
         datetime temp[];
         ArraySetAsSeries(temp, true);
         CopyTime(symbol, tf, 0, 1, temp);
         return false;
      }
      return true;
   }

   // Internal: Binds all engines in a timeframe tier to symbol and target timeframe
   bool InitTier(const ENUM_TIMEFRAMES tf,
                 CSwingDetector &detector,
                 CMarketStructure &structure,
                 CZoneEngine &zoneEngine,
                 COrderBlockEngine &obEngine,
                 CFVGEngine &fvgEngine,
                 CLiquidityEngine &liqEngine)
   {
      bool ok = detector.SetContext(m_symbol, tf);
      structure.Init(m_symbol, tf);
      zoneEngine.Init(m_symbol, tf);
      obEngine.Init(m_symbol, tf);
      fvgEngine.Init(m_symbol, tf);
      liqEngine.Init(m_symbol, tf);
      return ok;
   }

   // Internal: Runs the complete headless SMC pipeline for one timeframe tier
   void SyncTier(const ENUM_TIMEFRAMES tf,
                 CSwingDetector &detector,
                 CMarketStructure &structure,
                 CZoneEngine &zoneEngine,
                 COrderBlockEngine &obEngine,
                 CFVGEngine &fvgEngine,
                 CLiquidityEngine &liqEngine,
                 CMarketData &data,
                 const int maxBars,
                 const int sweepLookback)
   {
      EnsureHistorySynchronized(m_symbol, tf);
      detector.ScanHistory(data, maxBars);
      structure.Analyze(data);
      zoneEngine.BuildZones(data, maxBars);
      obEngine.DetectOrderBlocks(data, maxBars);
      fvgEngine.ScanFVGs(data, maxBars);
      liqEngine.ScanLiquidity(data, maxBars, sweepLookback);
   }

public:
   // Default Constructor
   CTimeframeManager() :
      m_symbol(_Symbol),
      m_macroTF(PERIOD_H4),
      m_setupTF(PERIOD_H1),
      m_triggerTF(PERIOD_CURRENT),
      m_confluenceBias(BIAS_NEUTRAL),
      m_confluenceScore(50),
      m_lastMacroBarTime(0),
      m_lastSetupBarTime(0)
   {
   }

   // Parameterized Constructor
   CTimeframeManager(const string symbol,
                     const ENUM_TIMEFRAMES macroTF = PERIOD_H4,
                     const ENUM_TIMEFRAMES setupTF = PERIOD_H1,
                     const ENUM_TIMEFRAMES triggerTF = PERIOD_CURRENT) :
      m_symbol(symbol),
      m_macroTF(macroTF),
      m_setupTF(setupTF),
      m_triggerTF(triggerTF),
      m_confluenceBias(BIAS_NEUTRAL),
      m_confluenceScore(50),
      m_lastMacroBarTime(0),
      m_lastSetupBarTime(0)
   {
   }

   // Destructor
   ~CTimeframeManager()
   {
      m_macroData.ClearAll();
      m_setupData.ClearAll();
      m_triggerData.ClearAll();
   }

   // Initialize all tier engines with their respective timeframes and ATR handles
   bool Init(const string symbol = "")
   {
      if(symbol != "")
         m_symbol = symbol;

      m_lastMacroBarTime = 0;
      m_lastSetupBarTime = 0;

      bool okMacro   = InitTier(m_macroTF,   m_macroDetector,   m_macroStructure,   m_macroZoneEngine,   m_macroOBEngine,   m_macroFVGEngine,   m_macroLiqEngine);
      bool okSetup   = InitTier(m_setupTF,   m_setupDetector,   m_setupStructure,   m_setupZoneEngine,   m_setupOBEngine,   m_setupFVGEngine,   m_setupLiqEngine);
      bool okTrigger = InitTier(m_triggerTF, m_triggerDetector, m_triggerStructure, m_triggerZoneEngine, m_triggerOBEngine, m_triggerFVGEngine, m_triggerLiqEngine);

      return (okMacro && okSetup && okTrigger);
   }

   // Dynamic timeframe configuration (skip premature _Symbol Init when caller invokes Init(symbol) next)
   void SetTimeframes(const ENUM_TIMEFRAMES macroTF,
                      const ENUM_TIMEFRAMES setupTF,
                      const ENUM_TIMEFRAMES triggerTF,
                      const bool reinit = true)
   {
      m_macroTF   = macroTF;
      m_setupTF   = setupTF;
      m_triggerTF = triggerTF;
      if(reinit)
         Init(m_symbol);
   }

   // Configure independent Trigger pivot sensitivity without altering Macro/Setup stability
   void SetTriggerSwingParams(const int leftBars, const int rightBars, const int minBarsBetween)
   {
      m_triggerDetector.SetLeftBars(leftBars);
      m_triggerDetector.SetRightBars(rightBars);
      m_triggerDetector.SetMinBarsBetween(minBarsBetween);
   }

   // Configure BOS-persistent bias across inside consolidations per tier
   void SetStructurePersistence(const bool persistOnRange)
   {
      m_macroStructure.SetPersistBiasOnRange(persistOnRange);
      m_setupStructure.SetPersistBiasOnRange(persistOnRange);
      m_triggerStructure.SetPersistBiasOnRange(persistOnRange);
   }

   //+------------------------------------------------------------------+
   //| Core MTF Pipeline: Synchronizes and processes all 3 tiers        |
   //| Macro and Setup rescan only on their own bar closes (unless empty)|
   //+------------------------------------------------------------------+
   bool SyncAllTiers(const int maxBars = 400, const bool forceFullResync = false)
   {
      // 1. Tier 1: Macro Processing (H4/D1) - rescan only on new Macro bar or empty cache
      if(forceFullResync || m_macroData.TotalSwings() == 0 ||
         CUtilities::IsNewBar(m_symbol, m_macroTF, m_lastMacroBarTime))
      {
         SyncTier(m_macroTF, m_macroDetector, m_macroStructure, m_macroZoneEngine, m_macroOBEngine, m_macroFVGEngine, m_macroLiqEngine, m_macroData, maxBars, 12);
      }

      // 2. Tier 2: Intermediate Setup Processing (H1) - rescan only on new Setup bar or empty cache
      if(forceFullResync || m_setupData.TotalSwings() == 0 ||
         CUtilities::IsNewBar(m_symbol, m_setupTF, m_lastSetupBarTime))
      {
         SyncTier(m_setupTF, m_setupDetector, m_setupStructure, m_setupZoneEngine, m_setupOBEngine, m_setupFVGEngine, m_setupLiqEngine, m_setupData, maxBars, 10);
      }

      // 3. Tier 3: Micro Trigger Processing (M15/M5/Current)
      SyncTier(m_triggerTF, m_triggerDetector, m_triggerStructure, m_triggerZoneEngine, m_triggerOBEngine, m_triggerFVGEngine, m_triggerLiqEngine, m_triggerData, maxBars, 8);

      // 4. Compute 3-Tier Confluence Matrix
      CalculateConfluence();

      return true;
   }

   //+------------------------------------------------------------------+
   //| Computes Confluence Score (0 - 100) and Directional Bias         |
   //+------------------------------------------------------------------+
   void CalculateConfluence()
   {
      ENUM_TREND_BIAS macroBias   = m_macroStructure.CurrentBias();
      ENUM_TREND_BIAS setupBias   = m_setupStructure.CurrentBias();
      ENUM_TREND_BIAS triggerBias = m_triggerStructure.CurrentBias();

      int score = 40; // Base score

      // Component 1: Multi-Tier Trend Harmony (up to 50 pts)
      if(macroBias == setupBias && macroBias != BIAS_NEUTRAL)
      {
         score += 35;
         if(triggerBias == macroBias)
            score += 15; // Full 3-tier confluence!
      }
      else if(macroBias != BIAS_NEUTRAL && setupBias == BIAS_NEUTRAL)
      {
         score += 15;
      }
      else if(macroBias != setupBias && macroBias != BIAS_NEUTRAL && setupBias != BIAS_NEUTRAL)
      {
         score -= 25; // Conflict between Macro and Intermediate setup
      }

      // Component 2: SMC Setup Confluence (Liquidity Sweep or HTF Zone/OB tap) (+10 pts)
      if(m_setupLiqEngine.HasActiveSweep() || m_triggerLiqEngine.HasActiveSweep())
         score += 10;

      double currentBid = SymbolInfoDouble(m_symbol, SYMBOL_BID);
      if(currentBid > 0.0 && macroBias != BIAS_NEUTRAL)
      {
         SZone macroZone;
         SOrderBlock macroOB;
         ENUM_ZONE_TYPE alignedZone = (macroBias == BIAS_BULLISH) ? ZONE_DEMAND : ZONE_SUPPLY;
         if(IsPriceInMacroZone(currentBid, alignedZone, macroZone) ||
            IsPriceInMacroOrderBlock(currentBid, (macroBias == BIAS_BULLISH), macroOB))
         {
            score += 10;
         }
      }

      m_confluenceScore = MathMin(100, MathMax(0, score));

      // Determine Combined Confluence Bias
      if(macroBias == BIAS_BULLISH && setupBias == BIAS_BULLISH && m_confluenceScore >= 65)
         m_confluenceBias = BIAS_BULLISH;
      else if(macroBias == BIAS_BEARISH && setupBias == BIAS_BEARISH && m_confluenceScore >= 65)
         m_confluenceBias = BIAS_BEARISH;
      else
         m_confluenceBias = BIAS_NEUTRAL;
   }

   // Getters & Status Queries
   ENUM_TREND_BIAS GetMacroBias() const          { return m_macroStructure.CurrentBias(); }
   ENUM_TREND_BIAS GetSetupBias() const          { return m_setupStructure.CurrentBias(); }
   ENUM_TREND_BIAS GetTriggerBias() const        { return m_triggerStructure.CurrentBias(); }
   ENUM_TREND_BIAS GetConfluenceBias() const      { return m_confluenceBias; }
   int             GetConfluenceScore() const     { return m_confluenceScore; }

   ENUM_TREND_BIAS GetBias(const ENUM_TIMEFRAMES tf) const
   {
      if(tf == m_macroTF) return GetMacroBias();
      if(tf == m_setupTF) return GetSetupBias();
      return GetTriggerBias();
   }

   bool IsBullishConfluence() const               { return (m_confluenceBias == BIAS_BULLISH); }
   bool IsBearishConfluence() const               { return (m_confluenceBias == BIAS_BEARISH); }

   bool IsTierSynchronized(const ENUM_TIMEFRAMES tf) const
   {
      if(MQLInfoInteger(MQL_TESTER) != 0)
         return (Bars(m_symbol, tf) >= 20);
      return (bool)SeriesInfoInteger(m_symbol, tf, SERIES_SYNCHRONIZED);
   }

   bool IsSynchronized() const
   {
      return (IsTierSynchronized(m_macroTF) && IsTierSynchronized(m_setupTF) && IsTierSynchronized(m_triggerTF));
   }

   // Triggers asynchronous history download for any un-synchronized tiers
   void RequestHistorySync()
   {
      EnsureHistorySynchronized(m_symbol, m_macroTF);
      EnsureHistorySynchronized(m_symbol, m_setupTF);
      EnsureHistorySynchronized(m_symbol, m_triggerTF);
   }

   // True once all 3 tiers have synchronized history and calculated ATR buffers
   bool IsReady() const
   {
      return (IsSynchronized() &&
              m_macroDetector.IsReady() &&
              m_setupDetector.IsReady() &&
              m_triggerDetector.IsReady());
   }

   // Liquidity Sweep Queries across Tiers
   bool HasActiveMacroSweep() const               { return m_macroLiqEngine.HasActiveSweep(); }
   bool HasActiveSetupSweep() const               { return m_setupLiqEngine.HasActiveSweep(); }
   bool HasActiveTriggerSweep() const             { return m_triggerLiqEngine.HasActiveSweep(); }

   SLiquiditySweep GetLatestMacroSweep() const    { return m_macroLiqEngine.GetLatestSweep(); }
   SLiquiditySweep GetLatestSetupSweep() const    { return m_setupLiqEngine.GetLatestSweep(); }
   SLiquiditySweep GetLatestTriggerSweep() const  { return m_triggerLiqEngine.GetLatestSweep(); }

   // Structural Change of Character (CHoCH) Queries across Tiers
   bool HasSetupCHoCH() const                     { return m_setupStructure.HasConfirmedCHoCH(); }
   bool HasTriggerCHoCH() const                   { return m_triggerStructure.HasConfirmedCHoCH(); }
   ENUM_TREND_BIAS GetSetupCHoCHDirection() const { return m_setupStructure.LastChochDirection(); }
   ENUM_TREND_BIAS GetTriggerCHoCHDirection() const { return m_triggerStructure.LastChochDirection(); }
   datetime        GetSetupCHoCHTime() const      { return m_setupStructure.LastChochTime(); }
   datetime        GetTriggerCHoCHTime() const    { return m_triggerStructure.LastChochTime(); }

   // HTF Zone / Order Block Tap Helpers
   bool IsPriceInMacroZone(const double price, const ENUM_ZONE_TYPE type, SZone &outZone) const
   {
      return m_macroZoneEngine.IsPriceInZone(m_macroData, price, type, outZone);
   }

   bool IsPriceInMacroOrderBlock(const double price, const bool isBullish, SOrderBlock &outOB) const
   {
      return m_macroOBEngine.IsPriceInOrderBlock(m_macroData, price, isBullish, outOB);
   }

   ENUM_TIMEFRAMES MacroTimeframe() const         { return m_macroTF; }
   ENUM_TIMEFRAMES SetupTimeframe() const         { return m_setupTF; }
   ENUM_TIMEFRAMES TriggerTimeframe() const       { return m_triggerTF; }

   CMarketData*       GetMacroData()              { return &m_macroData; }
   CMarketData*       GetSetupData()              { return &m_setupData; }
   CMarketData*       GetTriggerData()            { return &m_triggerData; }

   CZoneEngine*       GetMacroZoneEngine()        { return &m_macroZoneEngine; }
   COrderBlockEngine* GetMacroOBEngine()          { return &m_macroOBEngine; }
   CFVGEngine*        GetMacroFVGEngine()         { return &m_macroFVGEngine; }
   CLiquidityEngine*  GetMacroLiquidityEngine()   { return &m_macroLiqEngine; }

   CZoneEngine*       GetSetupZoneEngine()        { return &m_setupZoneEngine; }
   COrderBlockEngine* GetSetupOBEngine()          { return &m_setupOBEngine; }
   CFVGEngine*        GetSetupFVGEngine()         { return &m_setupFVGEngine; }
   CLiquidityEngine*  GetSetupLiquidityEngine()   { return &m_setupLiqEngine; }

   CZoneEngine*       GetTriggerZoneEngine()      { return &m_triggerZoneEngine; }
   COrderBlockEngine* GetTriggerOBEngine()        { return &m_triggerOBEngine; }
   CFVGEngine*        GetTriggerFVGEngine()       { return &m_triggerFVGEngine; }
   CLiquidityEngine*  GetTriggerLiquidityEngine() { return &m_triggerLiqEngine; }

   string BiasToString(const ENUM_TREND_BIAS b) const
   {
      switch(b)
      {
         case BIAS_BULLISH: return "BULL";
         case BIAS_BEARISH: return "BEAR";
         default:           return "NEUT";
      }
   }

   string GetConfluenceSummary() const
   {
      return StringFormat("[%s (%d/100)] Macro(%s): %s | Setup(%s): %s | Trigger(%s): %s",
                          (m_confluenceBias == BIAS_BULLISH ? "BULLISH" : (m_confluenceBias == BIAS_BEARISH ? "BEARISH" : "NEUTRAL")),
                          m_confluenceScore,
                          EnumToString(m_macroTF), BiasToString(GetMacroBias()),
                          EnumToString(m_setupTF), BiasToString(GetSetupBias()),
                          EnumToString(m_triggerTF), BiasToString(GetTriggerBias()));
   }
};

#endif // __IMSF_TIMEFRAMEMANAGER_MQH__

