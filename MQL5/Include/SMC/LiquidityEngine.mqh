//+------------------------------------------------------------------+
//|                                              LiquidityEngine.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_LIQUIDITYENGINE_MQH__
#define __IMSF_LIQUIDITYENGINE_MQH__

#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"
#include "MarketData.mqh"

//+------------------------------------------------------------------+
//| Class CLiquidityEngine                                           |
//| Detects Equal Highs (EQH), Equal Lows (EQL), and captures        |
//| Stop-Run Liquidity Sweeps of confirmed swing points.             |
//+------------------------------------------------------------------+
class CLiquidityEngine
{
private:
   string               m_symbol;
   ENUM_TIMEFRAMES      m_timeframe;
   double               m_eqlTolerancePips;
   double               m_eqlToleranceAtr;
   int                  m_atrHandle;
   SLiquiditySweep      m_latestSweep;
   bool                 m_hasActiveSweep;

public:
   // Evaluates whether a candle wicked past a liquidity level and closed strictly inside
   static bool IsWickSweep(const MqlRates &bar, const double level, const bool isHighLevel)
   {
      if(isHighLevel)
         return (bar.high > level && bar.close < level && bar.open < level);
      return (bar.low < level && bar.close > level && bar.open > level);
   }

private:
   // Checks if any closed bar strictly between levelTime and sweepBarIdx already closed beyond the level
   bool WasLevelBrokenPrior(const MqlRates &rates[],
                            const int copied,
                            const int sweepBarIdx,
                            const datetime levelTime,
                            const double level,
                            const bool isHighLevel) const
   {
      for(int k = copied - 1; k > sweepBarIdx; k--)
      {
         if(rates[k].time <= levelTime)
            continue;

         if(isHighLevel && rates[k].close > level)
            return true;
         if(!isHighLevel && rates[k].close < level)
            return true;
      }
      return false;
   }

   // Shared detector for Equal Highs (EQH) and Equal Lows (EQL) liquidity pools
   void DetectEqualSwings(CMarketData &marketData,
                          const MqlRates &rates[],
                          const int copied,
                          const ENUM_SWING_TYPE swingType,
                          const double pipTolerancePrice,
                          const double fallbackAtr,
                          const int recentSweepWindow)
   {
      int totalSwings = marketData.TotalSwings();
      if(totalSwings < 2 || (pipTolerancePrice <= 0.0 && fallbackAtr <= 0.0))
         return;

      // Collect indices of confirmed swings matching swingType
      int swingIndices[];
      int count = 0;
      for(int i = 0; i < totalSwings; i++)
      {
         CSwingPoint* pt = marketData.GetSwing(i);
         if(CheckPointer(pt) != POINTER_INVALID && pt.IsConfirmed() && pt.SwingType() == swingType)
         {
            count++;
            ArrayResize(swingIndices, count);
            swingIndices[count - 1] = i;
         }
      }

      if(count < 2)
         return;

      bool used[];
      ArrayResize(used, count);
      ArrayInitialize(used, false);

      bool isHighLevel = (swingType == SWING_HIGH);

      for(int a = 0; a < count; a++)
      {
         if(used[a])
            continue;

         CSwingPoint* anchor = marketData.GetSwing(swingIndices[a]);
         if(CheckPointer(anchor) == POINTER_INVALID)
            continue;

         double anchorAtr = (anchor.AtrAtFormation() > 0.0) ? anchor.AtrAtFormation() : fallbackAtr;
         double tolerancePrice = (anchorAtr > 0.0 && m_eqlToleranceAtr > 0.0)
                                 ? (anchorAtr * m_eqlToleranceAtr)
                                 : pipTolerancePrice;
         if(tolerancePrice <= 0.0)
            tolerancePrice = pipTolerancePrice;

         double sumPrice   = anchor.Price();
         double upperPrice = anchor.Price();
         double lowerPrice = anchor.Price();
         datetime firstT   = anchor.Time();
         datetime lastT    = anchor.Time();
         int touches       = 1;

         for(int b = a + 1; b < count; b++)
         {
            if(used[b])
               continue;

            CSwingPoint* cand = marketData.GetSwing(swingIndices[b]);
            if(CheckPointer(cand) == POINTER_INVALID)
               continue;

            double meanPrice = sumPrice / touches;
            if(MathAbs(cand.Price() - meanPrice) <= tolerancePrice)
            {
               used[b]     = true;
               touches++;
               sumPrice   += cand.Price();
               upperPrice  = MathMax(upperPrice, cand.Price());
               lowerPrice  = MathMin(lowerPrice, cand.Price());
               if(cand.Time() < firstT) firstT = cand.Time();
               if(cand.Time() > lastT)  lastT  = cand.Time();
            }
         }

         if(touches < 2)
            continue;

         used[a] = true;

         SLiquidityPool pool;
         pool.id         = (ulong)lastT;
         pool.type       = isHighLevel ? LIQ_EQH : LIQ_EQL;
         pool.price      = sumPrice / touches;
         pool.upperPrice = upperPrice;
         pool.lowerPrice = lowerPrice;
         pool.firstTime  = firstT;
         pool.lastTime   = lastT;
         pool.touchCount = touches;
         pool.isSwept    = false;
         pool.sweptTime  = 0;
         pool.timeframe  = m_timeframe;

         // Check bars formed after pool completion to determine if already consumed/broken
         double triggerLevel = isHighLevel ? pool.upperPrice : pool.lowerPrice;
         for(int bar = copied - 1; bar >= 1; bar--)
         {
            if(rates[bar].time <= pool.lastTime)
               continue;

            bool bodyBreak = isHighLevel ? (rates[bar].close > triggerLevel) : (rates[bar].close < triggerLevel);
            bool oldWick   = (bar > recentSweepWindow) &&
                             (isHighLevel ? (rates[bar].high > triggerLevel) : (rates[bar].low < triggerLevel));

            if(bodyBreak || oldWick)
            {
               pool.isSwept   = true;
               pool.sweptTime = rates[bar].time;
               break;
            }
         }

         if(!pool.isSwept)
            marketData.AddLiquidityPool(pool);
      }
   }

public:
   CLiquidityEngine() :
      m_symbol(_Symbol),
      m_timeframe(PERIOD_CURRENT),
      m_eqlTolerancePips(3.0),
      m_eqlToleranceAtr(0.20),
      m_atrHandle(INVALID_HANDLE),
      m_hasActiveSweep(false)
   {
   }

   CLiquidityEngine(const string symbol, const ENUM_TIMEFRAMES timeframe, const double tolerancePips = 3.0) :
      m_symbol(symbol),
      m_timeframe(timeframe),
      m_eqlTolerancePips(tolerancePips),
      m_eqlToleranceAtr(0.20),
      m_atrHandle(INVALID_HANDLE),
      m_hasActiveSweep(false)
   {
   }

   ~CLiquidityEngine()
   {
      Release();
   }

   void Release()
   {
      if(m_atrHandle != INVALID_HANDLE)
      {
         IndicatorRelease(m_atrHandle);
         m_atrHandle = INVALID_HANDLE;
      }
   }

   // Explicitly binds engine to target symbol and timeframe
   void Init(const string symbol, const ENUM_TIMEFRAMES timeframe)
   {
      if(symbol != "")
         m_symbol = symbol;
      m_timeframe = timeframe;
      Release();
      m_atrHandle = iATR(m_symbol, m_timeframe, InpATRPeriod);
   }

   void SetEqualTolerancePips(const double pips)   { m_eqlTolerancePips = MathMax(0.1, pips); }
   void SetEqualToleranceAtr(const double atrMult) { m_eqlToleranceAtr = MathMax(0.05, atrMult); }
   ENUM_TIMEFRAMES GetTimeframe() const            { return m_timeframe; }

   bool HasActiveSweep() const                     { return m_hasActiveSweep; }
   SLiquiditySweep GetLatestSweep() const          { return m_latestSweep; }

   //+------------------------------------------------------------------+
   //| Detects Equal Highs (EQH) and Equal Lows (EQL) liquidity pools   |
   //+------------------------------------------------------------------+
   bool DetectEqualLevels(CMarketData &marketData, const int maxBars = 300, const int recentSweepWindow = 10)
   {
      marketData.ClearLiquidityPools();

      if(marketData.TotalSwings() < 2)
         return false;

      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      int copied = CopyRates(m_symbol, m_timeframe, 0, MathMax(maxBars, 50), rates);
      if(copied < 10)
         return false;

      if(m_atrHandle == INVALID_HANDLE)
         m_atrHandle = iATR(m_symbol, m_timeframe, InpATRPeriod);
      double fallbackAtr = CUtilities::ReadATRFromHandle(m_atrHandle, rates, copied, InpATRPeriod);

      double pipSize = CUtilities::GetPipSize(m_symbol);
      if(pipSize <= 0.0)
         pipSize = 0.0001;

      double pipTolerancePrice = pipSize * m_eqlTolerancePips;

      DetectEqualSwings(marketData, rates, copied, SWING_HIGH, pipTolerancePrice, fallbackAtr, recentSweepWindow);
      DetectEqualSwings(marketData, rates, copied, SWING_LOW,  pipTolerancePrice, fallbackAtr, recentSweepWindow);

      return (marketData.TotalLiquidityPools() > 0);
   }

   //+------------------------------------------------------------------+
   //| Scans recent bars for Liquidity Sweeps of EQH/EQL pools and      |
   //| confirmed swings (wick pierces extreme, body closes inside)      |
   //+------------------------------------------------------------------+
   bool DetectSweeps(CMarketData &marketData, const int lookbackBars = 10)
   {
      marketData.ClearSweeps();
      m_hasActiveSweep = false;
      m_latestSweep = SLiquiditySweep();

      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      int fetchBars = MathMax(lookbackBars + 60, 150);
      int copied = CopyRates(m_symbol, m_timeframe, 0, fetchBars, rates);
      if(copied <= 2)
         return false;

      int maxLookback = MathMin(lookbackBars, copied - 1);
      int totalPools  = marketData.TotalLiquidityPools();
      int totalSwings = marketData.TotalSwings();

      for(int b = 1; b <= maxLookback; b++)
      {
         bool matchedHighOnBar = false;
         bool matchedLowOnBar  = false;

         // 1. Prioritize Equal High / Equal Low Liquidity Pool sweeps
         for(int p = 0; p < totalPools; p++)
         {
            SLiquidityPool pool;
            if(!marketData.GetLiquidityPool(p, pool) || pool.isSwept)
               continue;
            if(rates[b].time <= pool.lastTime)
               continue;

            bool isHighLevel = (pool.type == LIQ_EQH);
            if((isHighLevel && matchedHighOnBar) || (!isHighLevel && matchedLowOnBar))
               continue;

            double triggerLevel = isHighLevel ? pool.upperPrice : pool.lowerPrice;
            if(IsWickSweep(rates[b], triggerLevel, isHighLevel) &&
               !WasLevelBrokenPrior(rates, copied, b, pool.lastTime, triggerLevel, isHighLevel))
            {
               SLiquiditySweep sweep;
               sweep.id               = (ulong)rates[b].time;
               sweep.isBullishSweep   = !isHighLevel;
               sweep.sweepPrice       = pool.price;
               sweep.extremeWickPrice = isHighLevel ? rates[b].high : rates[b].low;
               sweep.time             = rates[b].time;
               sweep.barIndex         = b;
               sweep.isPoolSweep      = true;
               sweep.poolType         = pool.type;

               marketData.AddSweep(sweep);
               pool.isSwept   = true;
               pool.sweptTime = rates[b].time;
               marketData.SetLiquidityPool(p, pool);

               if(!m_hasActiveSweep)
               {
                  m_latestSweep    = sweep;
                  m_hasActiveSweep = true;
               }

               if(isHighLevel) matchedHighOnBar = true;
               else            matchedLowOnBar  = true;
            }
         }

         // 2. Check confirmed Swing High / Swing Low sweeps (most recent intact swings first)
         for(int s = totalSwings - 1; s >= 0; s--)
         {
            if(matchedHighOnBar && matchedLowOnBar)
               break;

            CSwingPoint* sw = marketData.GetSwing(s);
            if(CheckPointer(sw) == POINTER_INVALID || !sw.IsConfirmed())
               continue;
            if(rates[b].time <= sw.Time())
               continue;

            bool isHighLevel = sw.IsHigh();
            if((isHighLevel && matchedHighOnBar) || (!isHighLevel && matchedLowOnBar))
               continue;

            if(IsWickSweep(rates[b], sw.Price(), isHighLevel) &&
               !WasLevelBrokenPrior(rates, copied, b, sw.Time(), sw.Price(), isHighLevel))
            {
               SLiquiditySweep sweep;
               sweep.id               = (ulong)rates[b].time;
               sweep.isBullishSweep   = !isHighLevel;
               sweep.sweepPrice       = sw.Price();
               sweep.extremeWickPrice = isHighLevel ? rates[b].high : rates[b].low;
               sweep.time             = rates[b].time;
               sweep.barIndex         = b;
               sweep.isPoolSweep      = false;
               sweep.poolType         = LIQ_NONE;

               marketData.AddSweep(sweep);

               if(!m_hasActiveSweep)
               {
                  m_latestSweep    = sweep;
                  m_hasActiveSweep = true;
               }

               if(isHighLevel) matchedHighOnBar = true;
               else            matchedLowOnBar  = true;
            }
         }
      }

      return m_hasActiveSweep;
   }

   //+------------------------------------------------------------------+
   //| Full Liquidity Pipeline: Detects EQH/EQL pools then sweeps       |
   //+------------------------------------------------------------------+
   bool ScanLiquidity(CMarketData &marketData, const int maxBars = 300, const int lookbackBars = 10)
   {
      DetectEqualLevels(marketData, maxBars, lookbackBars);
      return DetectSweeps(marketData, lookbackBars);
   }
};

#endif // __IMSF_LIQUIDITYENGINE_MQH__

