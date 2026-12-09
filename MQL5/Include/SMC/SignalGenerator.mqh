//+------------------------------------------------------------------+
//|                                              SignalGenerator.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_SIGNALGENERATOR_MQH__
#define __IMSF_SIGNALGENERATOR_MQH__

#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"
#include "MarketData.mqh"
#include "TimeframeManager.mqh"

//+------------------------------------------------------------------+
//| Class CSignalGenerator                                           |
//| Headless 3-tier institutional entry engine combining Macro bias  |
//| & HTF Zone/OB context, LTF Liquidity Sweep/CHoCH confirmation,   |
//| and FVG/OB mitigation with structural SL and liquidity-targeted  |
//| Risk:Reward computation.                                         |
//+------------------------------------------------------------------+
class CSignalGenerator
{
private:
   double               m_minRiskReward;
   int                  m_minConfluenceScore;
   double               m_slAtrBuffer;
   double               m_fvgProximityAtr;
   double               m_minStopAtrMult;
   double               m_maxStopAtrMult;
   bool                 m_requireHTFPOI;
   bool                 m_requireFVGOrSweep;
   bool                 m_requireSetupAlignment;
   bool                 m_requireFVGOnly;
   bool                 m_requireSweepOrCHoCH;
   bool                 m_requireRejectionCandle;
   double               m_maxTriggerBodyAtr;

   // Checks whether price is inside or immediately reactive from an aligned Zone or OB
   bool HasAlignedPOIContext(const CMarketData &data,
                             const double price,
                             const bool isBuy,
                             const double proxDist) const
   {
      ENUM_ZONE_TYPE targetZone = isBuy ? ZONE_DEMAND : ZONE_SUPPLY;
      int totalZones = data.TotalZones();
      for(int i = 0; i < totalZones; i++)
      {
         SZone z;
         if(data.GetZone(i, z) && z.mitigationState != STATE_MITIGATED && z.type == targetZone)
         {
            if(price >= (z.bottomPrice - proxDist) && price <= (z.topPrice + proxDist))
               return true;
         }
      }

      int totalOBs = data.TotalOrderBlocks();
      for(int i = 0; i < totalOBs; i++)
      {
         SOrderBlock ob;
         if(data.GetOrderBlock(i, ob) && !ob.isMitigated && ob.isBullish == isBuy)
         {
            if(price >= (ob.lowPrice - proxDist) && price <= (ob.highPrice + proxDist))
               return true;
         }
      }

      return false;
   }

   // Checks whether price is mitigating or retesting an active aligned FVG or Trigger OB
   bool HasActiveMitigationEntry(const CMarketData &data,
                                 const double price,
                                 const bool isBuy,
                                 const double proxDist) const
   {
      int totalFVGs = data.TotalFVGs();
      for(int i = 0; i < totalFVGs; i++)
      {
         SFairValueGap fvg;
         if(data.GetFVG(i, fvg) && fvg.state != STATE_MITIGATED && fvg.isBullish == isBuy)
         {
            if(price >= (fvg.bottomPrice - proxDist) && price <= (fvg.topPrice + proxDist))
               return true;
         }
      }

      int totalOBs = data.TotalOrderBlocks();
      for(int i = 0; i < totalOBs; i++)
      {
         SOrderBlock ob;
         if(data.GetOrderBlock(i, ob) && !ob.isMitigated && ob.isBullish == isBuy)
         {
            if(price >= (ob.lowPrice - proxDist) && price <= (ob.highPrice + proxDist))
               return true;
         }
      }

      return false;
   }

   // Finds nearest opposing Liquidity Pool (EQH for Buy, EQL for Sell) within [minTP, maxTP]
   bool FindOpposingLiquidityTarget(const CMarketData &data,
                                    const bool isBuy,
                                    const double minTP,
                                    const double maxTP,
                                    double &outTargetPrice) const
   {
      ENUM_LIQUIDITY_TYPE targetPool = isBuy ? LIQ_EQH : LIQ_EQL;
      int total = data.TotalLiquidityPools();
      bool found = false;
      double bestPrice = 0.0;

      for(int i = 0; i < total; i++)
      {
         SLiquidityPool pool;
         if(!data.GetLiquidityPool(i, pool) || pool.isSwept || pool.type != targetPool)
            continue;

         if(isBuy)
         {
            if(pool.price >= minTP && pool.price <= maxTP)
            {
               if(!found || pool.price < bestPrice)
               {
                  bestPrice = pool.price;
                  found = true;
               }
            }
         }
         else
         {
            if(pool.price <= minTP && pool.price >= maxTP)
            {
               if(!found || pool.price > bestPrice)
               {
                  bestPrice = pool.price;
                  found = true;
               }
            }
         }
      }

      if(found)
         outTargetPrice = bestPrice;

      return found;
   }

public:
   CSignalGenerator() :
      m_minRiskReward(InpMinRiskRewardRatio),
      m_minConfluenceScore(65),
      m_slAtrBuffer(0.5),
      m_fvgProximityAtr(0.5),
      m_minStopAtrMult(1.0),
      m_maxStopAtrMult(5.0),
      m_requireHTFPOI(false),
      m_requireFVGOrSweep(true),
      m_requireSetupAlignment(false),
      m_requireFVGOnly(false),
      m_requireSweepOrCHoCH(false),
      m_requireRejectionCandle(true),
      m_maxTriggerBodyAtr(0.0)
   {
   }

   ~CSignalGenerator()
   {
   }

   void SetMinRiskReward(const double rr)        { m_minRiskReward = MathMax(1.0, rr); }
   void SetMinConfluenceScore(const int score)   { m_minConfluenceScore = MathMin(100, MathMax(0, score)); }
   void SetSlAtrBuffer(const double mult)        { m_slAtrBuffer = MathMax(0.1, mult); }
   void SetFvgProximityAtr(const double mult)    { m_fvgProximityAtr = MathMax(0.1, mult); }
   void SetStopAtrBounds(const double minM, const double maxM)
   {
      m_minStopAtrMult = MathMax(0.3, minM);
      m_maxStopAtrMult = MathMax(m_minStopAtrMult + 0.5, maxM);
   }
   void SetRequireHTFPOI(const bool req)         { m_requireHTFPOI = req; }
   void SetRequireFVGOrSweep(const bool req)     { m_requireFVGOrSweep = req; }
   void SetRequireSetupAlignment(const bool req) { m_requireSetupAlignment = req; }
   void SetRequireFVGOnly(const bool req)        { m_requireFVGOnly = req; }
   void SetRequireSweepOrCHoCH(const bool req)   { m_requireSweepOrCHoCH = req; }
   void SetRequireRejectionCandle(const bool req){ m_requireRejectionCandle = req; }
   void SetMaxTriggerBodyAtr(const double mult)  { m_maxTriggerBodyAtr = MathMax(0.0, mult); }

   static bool IsCandleExhausted(const double open, const double close, const double atr, const double maxBodyAtr)
   {
      if(maxBodyAtr <= 0.0 || atr <= 0.0)
         return false;
      return ((MathAbs(close - open) / atr) > maxBodyAtr);
   }

   static bool ScanTierRetestEdge(const CMarketData &tierData,
                                  const bool isBuy,
                                  const double currentPrice,
                                  const double minDist,
                                  const double maxDist,
                                  bool &found,
                                  double &bestDist,
                                  double &bestPx)
   {
      for(int i = 0; i < tierData.TotalFVGs(); i++)
      {
         SFairValueGap fvg;
         if(!tierData.GetFVG(i, fvg) || fvg.state == STATE_MITIGATED || fvg.isBullish != isBuy)
            continue;
         if(currentPrice >= fvg.bottomPrice && currentPrice <= fvg.topPrice)
            return false; // Already inside FVG -> market execution is immediate
         double edge = isBuy ? fvg.topPrice : fvg.bottomPrice;
         double dist = isBuy ? (currentPrice - edge) : (edge - currentPrice);
         if(dist >= minDist && dist <= maxDist && dist < bestDist)
         {
            bestDist = dist;
            bestPx   = edge;
            found    = true;
         }
      }

      for(int i = 0; i < tierData.TotalOrderBlocks(); i++)
      {
         SOrderBlock ob;
         if(!tierData.GetOrderBlock(i, ob) || ob.isMitigated || ob.isBullish != isBuy)
            continue;
         if(currentPrice >= ob.lowPrice && currentPrice <= ob.highPrice)
            return false; // Already inside OB
         double edge = isBuy ? ob.highPrice : ob.lowPrice;
         double dist = isBuy ? (currentPrice - edge) : (edge - currentPrice);
         if(dist >= minDist && dist <= maxDist && dist < bestDist)
         {
            bestDist = dist;
            bestPx   = edge;
            found    = true;
         }
      }
      return true;
   }

   // Finds proximal aligned FVG/OB edge below ask (Buy) or above bid (Sell) from explicit snapshots
   bool SuggestLimitEntryPriceFromData(const CMarketData &triggerData,
                                       const CMarketData *setupData,
                                       const string symbol,
                                       const bool isBuy,
                                       const double currentPrice,
                                       const double atr,
                                       const double maxPullbackAtr,
                                       double &outLimitPrice) const
   {
      outLimitPrice = 0.0;
      if(atr <= 0.0 || currentPrice <= 0.0 || maxPullbackAtr <= 0.0)
         return false;

      double point    = SymbolInfoDouble(symbol, SYMBOL_POINT);
      long   stopsLvl = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double minDist  = MathMax((double)stopsLvl * point, point * 5.0);
      double maxDist  = atr * maxPullbackAtr;
      int    digits   = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      if(digits <= 0) digits = 5;

      bool   found    = false;
      double bestDist = maxDist + 1.0;
      double bestPx   = 0.0;

      if(!ScanTierRetestEdge(triggerData, isBuy, currentPrice, minDist, maxDist, found, bestDist, bestPx))
         return false;

      if(setupData != NULL &&
         !ScanTierRetestEdge(*setupData, isBuy, currentPrice, minDist, maxDist, found, bestDist, bestPx))
         return false;

      if(found)
         outLimitPrice = NormalizeDouble(bestPx, digits);
      return found;
   }

   // Finds proximal aligned FVG/OB edge below ask (Buy) or above bid (Sell) for pullback limit entry
   bool SuggestLimitEntryPrice(CTimeframeManager &mtf,
                               const string symbol,
                               const bool isBuy,
                               const double currentPrice,
                               const double atr,
                               const double maxPullbackAtr,
                               double &outLimitPrice) const
   {
      CMarketData* triggerData = mtf.GetTriggerData();
      if(triggerData == NULL)
         return false;
      return SuggestLimitEntryPriceFromData(*triggerData, mtf.GetSetupData(),
                                            symbol, isBuy, currentPrice, atr, maxPullbackAtr, outLimitPrice);
   }

   //+------------------------------------------------------------------+
   //| Deterministic Setup Evaluation from Explicit Tier Snapshots      |
   //+------------------------------------------------------------------+
   bool EvaluateSetupFromData(const string symbol,
                              const bool isBuy,
                              const CMarketData &macroData,
                              const CMarketData &setupData,
                              const CMarketData &triggerData,
                              const double bid,
                              const double ask,
                              const double triggerAtr,
                              const int baseMtfScore,
                              const bool hasTriggerSweep,
                              const SLiquiditySweep &triggerSweep,
                              const bool hasTriggerCHoCH,
                              const ENUM_TREND_BIAS triggerChochDir,
                              SSignalSetup &outSignal) const
   {
      outSignal = SSignalSetup();
      if(bid <= 0.0 || ask <= 0.0 || triggerAtr <= 0.0)
         return false;

      ENUM_TREND_BIAS targetBias = isBuy ? BIAS_BULLISH : BIAS_BEARISH;
      ENUM_TREND_BIAS oppBias    = isBuy ? BIAS_BEARISH : BIAS_BULLISH;

      ENUM_TREND_BIAS macroBias = macroData.GetTrendBias();
      ENUM_TREND_BIAS setupBias = setupData.GetTrendBias();
      ENUM_TREND_BIAS trigBias  = triggerData.GetTrendBias();

      // Gate 1: Tier 1 Macro alignment and Tier 2 Setup harmony
      if(macroBias != targetBias)
         return false;
      if(m_requireSetupAlignment)
      {
         if(setupBias != targetBias)
            return false;
      }
      else if(setupBias == oppBias)
      {
         return false;
      }

      double entryPrice = isBuy ? ask : bid;

      // Gate 2: HTF Point-of-Interest context (Macro/Setup Zone or Order Block)
      double poiProx = triggerAtr * 1.5;
      bool hasHTFZoneOrOB = HasAlignedPOIContext(macroData, entryPrice, isBuy, poiProx) ||
                            HasAlignedPOIContext(setupData, entryPrice, isBuy, triggerAtr);

      if(m_requireHTFPOI && !hasHTFZoneOrOB)
         return false;

      // Gate 3: LTF Trigger confirmation (Sweep, CHoCH, or pullback HL/LH continuation - avoid chasing HH/LL extremes)
      bool sweepAligned = (hasTriggerSweep && triggerSweep.isBullishSweep == isBuy && triggerSweep.barIndex >= 1 && triggerSweep.barIndex <= 4);
      bool chochAligned = (hasTriggerCHoCH && triggerChochDir == targetBias);

      CSwingPoint* latestTriggerSwing = triggerData.GetLatestSwing();
      if(CheckPointer(latestTriggerSwing) == POINTER_INVALID || !latestTriggerSwing.IsConfirmed())
         return false;

      ENUM_STRUCTURE_TYPE pullStruct = isBuy ? STRUCTURE_HL : STRUCTURE_LH;
      bool structAligned = (trigBias == targetBias && latestTriggerSwing.StructureType() == pullStruct);

      bool hasLTFConfirm = m_requireSweepOrCHoCH ? (sweepAligned || chochAligned)
                                                 : (sweepAligned || chochAligned || structAligned);
      if(!hasLTFConfirm)
         return false;

      // Gate 4: FVG / Trigger OB Mitigation Check
      double fvgProx = triggerAtr * m_fvgProximityAtr;
      bool hasFVGMitigation = HasActiveMitigationEntry(triggerData, entryPrice, isBuy, fvgProx) ||
                              HasActiveMitigationEntry(setupData, entryPrice, isBuy, fvgProx);

      if(m_requireFVGOnly && !hasFVGMitigation)
         return false;
      if(m_requireFVGOrSweep && !hasFVGMitigation && !sweepAligned && !chochAligned)
         return false;

      // Gate 5: Composite Setup Confluence Score
      int setupScore = baseMtfScore;
      if(hasHTFZoneOrOB)
         setupScore += 10;
      if(hasFVGMitigation)
         setupScore += 10;
      if(sweepAligned || chochAligned)
         setupScore += 5;
      setupScore = MathMin(100, MathMax(0, setupScore));

      if(setupScore < m_minConfluenceScore)
         return false;

      // Gate 6: Structural Stop Loss & Liquidity-Targeted Take Profit
      CSwingPoint* protectiveSwing = triggerData.GetLatestSwing(isBuy ? SWING_LOW : SWING_HIGH);
      if(CheckPointer(protectiveSwing) == POINTER_INVALID)
         return false;

      double protectiveLevel = protectiveSwing.Price();
      if(sweepAligned)
      {
         protectiveLevel = isBuy ? MathMin(protectiveLevel, triggerSweep.extremeWickPrice)
                                 : MathMax(protectiveLevel, triggerSweep.extremeWickPrice);
      }

      double slBuffer = m_slAtrBuffer * triggerAtr;
      double sl = isBuy ? (protectiveLevel - slBuffer) : (protectiveLevel + slBuffer);

      double riskDist = isBuy ? (entryPrice - sl) : (sl - entryPrice);
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      long   stopsLvl = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double minBrokerDist = MathMax((double)stopsLvl * point, point * 5.0);
      double minStopDist = MathMax(triggerAtr * m_minStopAtrMult, minBrokerDist);
      if(riskDist < minStopDist || riskDist > (triggerAtr * m_maxStopAtrMult))
         return false;

      double minTP = isBuy ? (entryPrice + riskDist * m_minRiskReward)
                           : (entryPrice - riskDist * m_minRiskReward);
      double maxTP = isBuy ? (entryPrice + riskDist * (m_minRiskReward + 1.5))
                           : (entryPrice - riskDist * (m_minRiskReward + 1.5));

      double tp = minTP;
      double liqTarget = 0.0;
      if(FindOpposingLiquidityTarget(triggerData, isBuy, minTP, maxTP, liqTarget) ||
         FindOpposingLiquidityTarget(macroData, isBuy, minTP, maxTP, liqTarget))
      {
         tp = liqTarget;
      }

      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      if(digits <= 0) digits = 5;
      sl = NormalizeDouble(sl, digits);
      tp = NormalizeDouble(tp, digits);

      double normRisk   = isBuy ? (entryPrice - sl) : (sl - entryPrice);
      double normReward = isBuy ? (tp - entryPrice) : (entryPrice - tp);
      if(normRisk <= 0.0 || normReward <= 0.0)
         return false;

      double rr = normReward / normRisk;
      if(rr < (m_minRiskReward - 0.05))
         return false;

      // Build Validated Signal Setup
      outSignal.direction          = isBuy ? SIGNAL_BUY : SIGNAL_SELL;
      outSignal.entryPrice         = entryPrice;
      outSignal.stopLoss           = sl;
      outSignal.takeProfit         = tp;
      outSignal.riskReward         = rr;
      outSignal.confluenceScore    = setupScore;
      outSignal.signalTime         = latestTriggerSwing.Time();
      outSignal.id                 = (ulong)outSignal.signalTime;
      outSignal.hasHTFAlignment    = (macroBias == targetBias && setupBias != oppBias);
      outSignal.hasHTFZoneOrOB     = hasHTFZoneOrOB;
      outSignal.hasLTFConfirmation = hasLTFConfirm;
      outSignal.hasFVGMitigation   = hasFVGMitigation;
      outSignal.reason             = StringFormat("%s | Score=%d | RR=%.2f | HTF_POI=%s | Sweep=%s | CHoCH=%s | FVG=%s",
                                                  (isBuy ? "BUY" : "SELL"),
                                                  setupScore,
                                                  rr,
                                                  (hasHTFZoneOrOB ? "Y" : "N"),
                                                  (sweepAligned ? "Y" : "N"),
                                                  (chochAligned ? "Y" : "N"),
                                                  (hasFVGMitigation ? "Y" : "N"));
      return true;
   }

   //+------------------------------------------------------------------+
   //| Evaluates High-Confluence Setup directly from CTimeframeManager  |
   //+------------------------------------------------------------------+
   bool EvaluateBestSetup(const string symbol,
                          CTimeframeManager &mtf,
                          const double triggerAtr,
                          SSignalSetup &outSignal) const
   {
      outSignal = SSignalSetup();

      CMarketData* macroData   = mtf.GetMacroData();
      CMarketData* setupData   = mtf.GetSetupData();
      CMarketData* triggerData = mtf.GetTriggerData();
      if(macroData == NULL || setupData == NULL || triggerData == NULL)
         return false;

      MqlTick tick;
      if(!SymbolInfoTick(symbol, tick) || tick.bid <= 0.0 || tick.ask <= 0.0)
         return false;

      double atr = triggerAtr;
      if(atr <= 0.0)
         atr = CUtilities::CalculateATR(symbol, mtf.TriggerTimeframe(), InpATRPeriod, 1);
      if(atr <= 0.0)
         return false;

      int baseScore = mtf.GetConfluenceScore();
      bool hasSweep = mtf.HasActiveTriggerSweep();
      SLiquiditySweep sweep = mtf.GetLatestTriggerSweep();
      bool hasCHoCH = mtf.HasTriggerCHoCH();
      ENUM_TREND_BIAS chochDir = mtf.GetTriggerCHoCHDirection();

      SSignalSetup buySig, sellSig;
      bool hasBuy  = EvaluateSetupFromData(symbol, true,  *macroData, *setupData, *triggerData,
                                           tick.bid, tick.ask, atr, baseScore, hasSweep, sweep, hasCHoCH, chochDir, buySig);
      bool hasSell = EvaluateSetupFromData(symbol, false, *macroData, *setupData, *triggerData,
                                           tick.bid, tick.ask, atr, baseScore, hasSweep, sweep, hasCHoCH, chochDir, sellSig);

      // Avoid entering counter to closing bar or chasing over-extended impulse candles (IMP-02)
      if((m_requireRejectionCandle || m_maxTriggerBodyAtr > 0.0) && (hasBuy || hasSell))
      {
         MqlRates bar1[];
         ArraySetAsSeries(bar1, true);
         if(CopyRates(symbol, mtf.TriggerTimeframe(), 1, 1, bar1) == 1)
         {
            if(IsCandleExhausted(bar1[0].open, bar1[0].close, atr, m_maxTriggerBodyAtr))
            {
               hasBuy  = false;
               hasSell = false;
            }
            if(m_requireRejectionCandle)
            {
               if(hasBuy  && bar1[0].close <= bar1[0].open)
                  hasBuy = false;
               if(hasSell && bar1[0].close >= bar1[0].open)
                  hasSell = false;
            }
         }
      }

      if(hasBuy && hasSell)
      {
         outSignal = (buySig.confluenceScore >= sellSig.confluenceScore) ? buySig : sellSig;
         return true;
      }
      if(hasBuy)
      {
         outSignal = buySig;
         return true;
      }
      if(hasSell)
      {
         outSignal = sellSig;
         return true;
      }

      return false;
   }
};

#endif // __IMSF_SIGNALGENERATOR_MQH__
