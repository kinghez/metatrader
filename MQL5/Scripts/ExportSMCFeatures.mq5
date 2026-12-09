//+------------------------------------------------------------------+
//|                                          ExportSMCFeatures.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "2.00"
#property description "Phase 13: Point-in-Time 3-Tier SMC Feature Exporter Aligned with SignalGenerator"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>
#include <SMC/MarketData.mqh>
#include <SMC/MarketStructure.mqh>
#include <SMC/ZoneEngine.mqh>
#include <SMC/LiquidityEngine.mqh>
#include <SMC/SignalGenerator.mqh>
#include <SMC/RiskManager.mqh>

//--- Exporter Configuration Inputs
input group "=== Phase 13: ML Feature Export Configuration ==="
input ENUM_TIMEFRAMES InpExportTimeframe      = PERIOD_CURRENT; // Tier 3: Trigger Timeframe to Export
input ENUM_TIMEFRAMES InpSetupTimeframe       = PERIOD_H1;      // Tier 2: Setup Reference Timeframe
input ENUM_TIMEFRAMES InpMacroTimeframe       = PERIOD_H4;      // Tier 1: Macro Reference Timeframe
input int             InpBarsToExport         = 1500;           // Number of Closed Bars to Export
input int             InpWarmupBars           = 250;            // Warmup History Bars Prior to Start
input int             InpForwardLookahead     = 72;             // Forward Bars for Exact SL/TP Outcome Labeling
input bool            InpUseCommonFolder      = false;          // Save in Terminal Common\Files Folder
input string          InpFilePrefix           = "smc_features"; // Output CSV Filename Prefix

input group "=== SignalGenerator Parity Parameters ==="
input int             InpExpMinConfluence     = 70;             // Minimum Setup Confluence Score (0-100)
input double          InpExpMinRiskReward     = 2.0;            // Minimum Risk:Reward Ratio
input bool            InpExpRequireHTFPOI     = false;          // Require Macro/Setup Zone or OB Context
input bool            InpExpRequireSetupHarm  = true;           // Require Tier 2 Setup aligned with Macro bias
input bool            InpExpRequireFVGMit     = true;           // Require Active FVG or Trigger OB Mitigation
input bool            InpExpRequireSweepCHoCH = false;          // Require Liquidity Sweep or CHoCH
input bool            InpExpRequireCandleConf = true;           // Require Closed Trigger Bar Momentum Confirmation
input double          InpExpFvgProximityAtr   = 0.5;            // FVG / OB Proximity Tolerance (ATR)
input double          InpExpMinStopAtrMult    = 1.2;            // Minimum Structural Stop Distance (ATR Multiple)
input double          InpExpSlAtrBuffer       = 0.5;            // Stop Loss Structural ATR Buffer
input double          InpExpMaxTriggerBodyAtr = 0.0;            // Max Trigger Candle Body ATR (<=0 disables)
input bool            InpExpPersistBiasOnRange= false;          // Keep Trend Bias on Inside LH+HL Pullbacks
input bool            InpExpUseLimitEntry     = false;          // Simulate FVG/OB Limit Retest Entry Fill
input int             InpExpLimitExpiryBars   = 4;              // Limit Order Expiry (Trigger Bars)
input bool            InpExpEnablePartialTP   = false;          // Simulate Partial TP Scaling in Labels
input double          InpExpPartialTriggerR   = 1.1;            // Partial Close Trigger (R-Multiple)
input double          InpExpPartialFraction   = 0.50;           // Fraction Closed at Partial TP
input bool            InpExpEnableBreakEven   = false;          // Simulate Delayed Break-Even in Labels
input double          InpExpBreakEvenTriggerR = 1.5;            // Break-Even Trigger (R-Multiple)
input double          InpExpBreakEvenLockR    = 0.15;           // Break-Even Lock (R-Multiple)
input double          InpExpBreakEvenAtrMult  = 1.5;            // Break-Even Trigger ATR Floor

// Causal helper record tracking zone creation bar & formation ATR alongside SZone
struct SCausalZoneTrack
{
   SZone  zone;
   int    originBar;
   double formAtr;
   double maxDisp;
};

struct SCausalSwingRef
{
   datetime        time;
   double          price;
   int             barPos;
   ENUM_SWING_TYPE type;
   double          atr;
};

//+------------------------------------------------------------------+
//| Helper: Maps broker server barTime to UTC Session_Phase label    |
//+------------------------------------------------------------------+
string GetSessionPhaseUTC(const datetime barTime)
{
   long gmtOffset = TimeCurrent() - TimeGMT();
   datetime utcTime = (datetime)(barTime - gmtOffset);

   MqlDateTime dt;
   TimeToStruct(utcTime, dt);
   int h = dt.hour;

   if(h >= 8 && h < 13)
      return "London";
   if(h >= 13 && h <= 21)
      return "NY";
   return "Asian";
}

//+------------------------------------------------------------------+
//| Class CCausalTierState                                           |
//| Maintains strictly point-in-time CMarketData state for one MTF   |
//| tier using closed historical bars <= current evaluation time.    |
//+------------------------------------------------------------------+
class CCausalTierState
{
public:
   string           symbol;
   ENUM_TIMEFRAMES  tf;
   int              periodSec;
   MqlRates         chronRates[];
   double           chronAtr[];
   int              totalBars;
   int              cursor;

   CMarketData      data;
   CMarketStructure structure;

   SCausalSwingRef  swings[];
   int              swingCount;

   SCausalZoneTrack activeZones[];
   int              zoneCount;

   SOrderBlock      activeOBs[];
   int              obCount;

   SFairValueGap    activeFVGs[];
   int              fvgCount;

   SLiquidityPool   activePools[];
   int              poolCount;

   bool             hasRecentSweep;
   SLiquiditySweep  latestSweep;
   int              latestSweepBar;

   bool             hasFreshCHoCH;
   ENUM_TREND_BIAS  lastChochDir;

   int              lastSweepHighSwingIdx;
   int              lastSweepLowSwingIdx;

   CCausalTierState() :
      symbol(""),
      tf(PERIOD_CURRENT),
      periodSec(900),
      totalBars(0),
      cursor(-1),
      swingCount(0),
      zoneCount(0),
      obCount(0),
      fvgCount(0),
      poolCount(0),
      hasRecentSweep(false),
      latestSweepBar(-100),
      hasFreshCHoCH(false),
      lastChochDir(BIAS_NEUTRAL),
      lastSweepHighSwingIdx(-1),
      lastSweepLowSwingIdx(-1)
   {
   }

   ~CCausalTierState()
   {
      data.ClearAll();
   }

   bool LoadHistory(const string sym, const ENUM_TIMEFRAMES timeframe, const int neededBars)
   {
      symbol    = sym;
      tf        = timeframe;
      periodSec = PeriodSeconds(tf);
      if(periodSec <= 0) periodSec = 900;

      structure.Init(symbol, tf);
      structure.SetPersistBiasOnRange(InpExpPersistBiasOnRange);
      data.ClearAll();
      cursor = -1;
      swingCount = 0;
      zoneCount  = 0;
      obCount    = 0;
      fvgCount   = 0;
      poolCount  = 0;
      hasRecentSweep = false;
      latestSweepBar = -100;
      hasFreshCHoCH  = false;
      lastChochDir   = BIAS_NEUTRAL;
      lastSweepHighSwingIdx = -1;
      lastSweepLowSwingIdx  = -1;

      MqlRates series[];
      ArraySetAsSeries(series, true);
      int copied = CopyRates(symbol, tf, 1, neededBars, series);
      if(copied < 40)
         return false;

      int atrHandle = iATR(symbol, tf, InpATRPeriod);
      double atrSeries[];
      CUtilities::FillATRSeries(atrHandle, series, copied, InpATRPeriod, atrSeries);
      if(atrHandle != INVALID_HANDLE)
         IndicatorRelease(atrHandle);

      totalBars = copied;
      ArrayResize(chronRates, totalBars);
      ArrayResize(chronAtr, totalBars);
      for(int k = 0; k < totalBars; k++)
      {
         int src = totalBars - 1 - k;
         chronRates[k] = series[src];
         chronAtr[k]   = (atrSeries[src] > 0.0) ? atrSeries[src] : MathMax(0.00001, series[src].high - series[src].low);
      }

      return true;
   }

   // Advances causal state through every bar whose close time <= evalCloseTime
   bool AdvanceToCloseTime(const datetime evalCloseTime)
   {
      bool advanced = false;
      hasFreshCHoCH = false;

      while((cursor + 1) < totalBars &&
            (datetime)(chronRates[cursor + 1].time + periodSec) <= evalCloseTime)
      {
         cursor++;
         StepBar(cursor);
         advanced = true;
      }

      return advanced;
   }

   SLiquiditySweep GetSweepForEval() const
   {
      SLiquiditySweep s = latestSweep;
      if(hasRecentSweep && latestSweepBar >= 0)
         s.barIndex = (cursor - latestSweepBar) + 1;
      return s;
   }

   bool HasActiveSweep() const
   {
      return (hasRecentSweep && latestSweepBar >= 0 && (cursor - latestSweepBar) <= 10);
   }

private:
   void RebuildZones(const int currentBar)
   {
      data.ClearZones();
      zoneCount = 0;
      ArrayResize(activeZones, 0);

      if(swingCount < 2)
         return;

      int minBar = MathMax(0, currentBar - 400);
      SCausalZoneTrack raw[];
      int rawCnt = 0;

      for(int i = 0; i < swingCount; i++)
      {
         if(swings[i].barPos < minBar)
            continue;

         double zAtr = (swings[i].atr > 0.0) ? swings[i].atr : chronAtr[swings[i].barPos];
         double zWidth = zAtr * 0.5;

         SCausalZoneTrack t;
         t.zone.id              = (ulong)swings[i].time;
         t.zone.creationTime    = swings[i].time;
         t.zone.timeframe       = tf;
         t.zone.touchCount      = 1;
         t.zone.mitigationState = STATE_UNMITIGATED;
         if(swings[i].type == SWING_HIGH)
         {
            t.zone.type        = ZONE_SUPPLY;
            t.zone.topPrice    = swings[i].price;
            t.zone.bottomPrice = swings[i].price - zWidth;
         }
         else
         {
            t.zone.type        = ZONE_DEMAND;
            t.zone.bottomPrice = swings[i].price;
            t.zone.topPrice    = swings[i].price + zWidth;
         }
         t.zone.meanPrice = (t.zone.topPrice + t.zone.bottomPrice) * 0.5;
         t.originBar = swings[i].barPos;
         t.formAtr   = zAtr;
         t.maxDisp   = 0.0;

         rawCnt++;
         ArrayResize(raw, rawCnt);
         raw[rawCnt - 1] = t;
      }

      if(rawCnt == 0)
         return;

      bool merged[];
      ArrayResize(merged, rawCnt);
      ArrayInitialize(merged, false);

      for(int i = 0; i < rawCnt; i++)
      {
         if(merged[i])
            continue;

         SCausalZoneTrack primary = raw[i];
         double tol = primary.formAtr * 1.0;

         for(int j = i + 1; j < rawCnt; j++)
         {
            if(merged[j] || raw[j].zone.type != primary.zone.type)
               continue;

            if(MathAbs(raw[j].zone.meanPrice - primary.zone.meanPrice) <= tol)
            {
               primary.zone.topPrice     = MathMax(primary.zone.topPrice, raw[j].zone.topPrice);
               primary.zone.bottomPrice  = MathMin(primary.zone.bottomPrice, raw[j].zone.bottomPrice);
               primary.zone.meanPrice    = (primary.zone.topPrice + primary.zone.bottomPrice) * 0.5;
               primary.zone.touchCount  += raw[j].zone.touchCount;
               primary.zone.creationTime = MathMin(primary.zone.creationTime, raw[j].zone.creationTime);
               primary.originBar         = MathMin(primary.originBar, raw[j].originBar);
               primary.formAtr           = MathMax(primary.formAtr, raw[j].formAtr);
               merged[j] = true;
            }
         }

         bool isMit = false;
         int touches = primary.zone.touchCount;
         double maxDisp = 0.0;
         for(int b = primary.originBar + 1; b <= currentBar; b++)
         {
            if(primary.zone.type == ZONE_DEMAND)
            {
               if(chronRates[b].close < primary.zone.bottomPrice)
               {
                  isMit = true;
                  break;
               }
               if(chronRates[b].low <= primary.zone.topPrice && chronRates[b].low >= primary.zone.bottomPrice)
               {
                  touches++;
                  if(primary.zone.mitigationState == STATE_UNMITIGATED)
                     primary.zone.mitigationState = STATE_PARTIAL;
                  double d = chronRates[b].high - primary.zone.topPrice;
                  if(d > maxDisp) maxDisp = d;
               }
            }
            else
            {
               if(chronRates[b].close > primary.zone.topPrice)
               {
                  isMit = true;
                  break;
               }
               if(chronRates[b].high >= primary.zone.bottomPrice && chronRates[b].high <= primary.zone.topPrice)
               {
                  touches++;
                  if(primary.zone.mitigationState == STATE_UNMITIGATED)
                     primary.zone.mitigationState = STATE_PARTIAL;
                  double d = primary.zone.bottomPrice - chronRates[b].low;
                  if(d > maxDisp) maxDisp = d;
               }
            }
         }

         if(isMit)
            continue;

         primary.zone.touchCount = MathMin(touches, 6);
         primary.maxDisp = maxDisp;
         int score = CZoneEngine::GetTimeframeScore(tf) +
                     CZoneEngine::GetRecencyScore(currentBar - primary.originBar) +
                     CZoneEngine::GetTouchScore(primary.zone.touchCount) +
                     CZoneEngine::GetReactionScore(primary.maxDisp, primary.formAtr);
         primary.zone.strengthScore = MathMin(100, MathMax(0, score));

         if(primary.zone.strengthScore >= 30)
         {
            zoneCount++;
            ArrayResize(activeZones, zoneCount);
            activeZones[zoneCount - 1] = primary;
         }
      }

      SyncZonesToMarketData();
   }

   void SyncZonesToMarketData()
   {
      data.ClearZones();
      for(int i = 0; i < zoneCount; i++)
      {
         if(activeZones[i].zone.mitigationState != STATE_MITIGATED)
            data.AddZone(activeZones[i].zone);
      }
   }

   void RebuildPools(const int currentBar)
   {
      poolCount = 0;
      ArrayResize(activePools, 0);
      data.ClearLiquidityPools();

      if(swingCount < 2)
         return;

      int minBar = MathMax(0, currentBar - 300);
      for(int tPass = 0; tPass < 2; tPass++)
      {
         ENUM_SWING_TYPE st = (tPass == 0) ? SWING_HIGH : SWING_LOW;
         bool isHigh = (st == SWING_HIGH);

         int idx[];
         int cnt = 0;
         for(int i = 0; i < swingCount; i++)
         {
            if(swings[i].type == st && swings[i].barPos >= minBar)
            {
               cnt++;
               ArrayResize(idx, cnt);
               idx[cnt - 1] = i;
            }
         }
         if(cnt < 2)
            continue;

         bool used[];
         ArrayResize(used, cnt);
         ArrayInitialize(used, false);

         for(int a = 0; a < cnt; a++)
         {
            if(used[a]) continue;
            double sumP = swings[idx[a]].price;
            double hiP  = sumP;
            double loP  = sumP;
            datetime fT = swings[idx[a]].time;
            datetime lT = fT;
            int lastPos = swings[idx[a]].barPos;
            int touches = 1;
            double tol  = swings[idx[a]].atr * 0.20;
            if(tol <= 0.0) continue;

            for(int b = a + 1; b < cnt; b++)
            {
               if(used[b]) continue;
               double meanP = sumP / touches;
               if(MathAbs(swings[idx[b]].price - meanP) <= tol)
               {
                  used[b] = true;
                  touches++;
                  sumP += swings[idx[b]].price;
                  hiP   = MathMax(hiP, swings[idx[b]].price);
                  loP   = MathMin(loP, swings[idx[b]].price);
                  if(swings[idx[b]].time > lT)
                  {
                     lT      = swings[idx[b]].time;
                     lastPos = swings[idx[b]].barPos;
                  }
               }
            }

            if(touches < 2) continue;
            used[a] = true;

            double trigLvl = isHigh ? hiP : loP;
            bool broken = false;
            for(int bar = lastPos + 1; bar <= currentBar; bar++)
            {
               bool bodyBreak = isHigh ? (chronRates[bar].close > trigLvl) : (chronRates[bar].close < trigLvl);
               bool oldWick   = ((currentBar - bar) > 10) &&
                                (isHigh ? (chronRates[bar].high > trigLvl) : (chronRates[bar].low < trigLvl));
               if(bodyBreak || oldWick)
               {
                  broken = true;
                  break;
               }
            }

            if(!broken)
            {
               SLiquidityPool pool;
               pool.id         = (ulong)lT;
               pool.type       = isHigh ? LIQ_EQH : LIQ_EQL;
               pool.price      = sumP / touches;
               pool.upperPrice = hiP;
               pool.lowerPrice = loP;
               pool.firstTime  = fT;
               pool.lastTime   = lT;
               pool.touchCount = touches;
               pool.isSwept    = false;
               pool.timeframe  = tf;

               poolCount++;
               ArrayResize(activePools, poolCount);
               activePools[poolCount - 1] = pool;
               data.AddLiquidityPool(pool);
            }
         }
      }
   }

   void StepBar(const int k)
   {
      double atr = chronAtr[k];
      bool swingUpdated = false;

      // 1. Causal swing pivot confirmation (strictly closed right bars)
      int candIdx = k - InpSwingRightBars;
      if(candIdx >= InpSwingLeftBars)
      {
         bool isHigh = true;
         bool isLow  = true;
         for(int l = 1; l <= InpSwingLeftBars; l++)
         {
            if(chronRates[candIdx].high <= chronRates[candIdx - l].high) isHigh = false;
            if(chronRates[candIdx].low  >= chronRates[candIdx - l].low)  isLow  = false;
            if(!isHigh && !isLow) break;
         }
         if(isHigh || isLow)
         {
            for(int r = 1; r <= InpSwingRightBars; r++)
            {
               if(chronRates[candIdx].high < chronRates[candIdx + r].high) isHigh = false;
               if(chronRates[candIdx].low  > chronRates[candIdx + r].low)  isLow  = false;
               if(!isHigh && !isLow) break;
            }
         }

         if(isHigh != isLow)
         {
            ENUM_SWING_TYPE st = isHigh ? SWING_HIGH : SWING_LOW;
            double swPrice = isHigh ? chronRates[candIdx].high : chronRates[candIdx].low;
            double candAtr = chronAtr[candIdx];

            if(swingCount == 0)
            {
               ArrayResize(swings, 1);
               swings[0].time   = chronRates[candIdx].time;
               swings[0].price  = swPrice;
               swings[0].barPos = candIdx;
               swings[0].type   = st;
               swings[0].atr    = candAtr;
               swingCount = 1;

               CSwingPoint* pt = new CSwingPoint(swings[0].time, swPrice, candIdx, st, candAtr);
               pt.SetConfirmed(true);
               pt.SetStrengthScore(50);
               data.AddSwing(pt);
               swingUpdated = true;
            }
            else if(swings[swingCount - 1].type == st)
            {
               if((st == SWING_HIGH && swPrice > swings[swingCount - 1].price) ||
                  (st == SWING_LOW  && swPrice < swings[swingCount - 1].price))
               {
                  swings[swingCount - 1].price  = swPrice;
                  swings[swingCount - 1].time   = chronRates[candIdx].time;
                  swings[swingCount - 1].barPos = candIdx;
                  swings[swingCount - 1].atr    = candAtr;

                  CSwingPoint* latest = data.GetLatestSwing();
                  if(latest != NULL)
                  {
                     latest.SetPrice(swPrice);
                     latest.SetTime(swings[swingCount - 1].time);
                     latest.SetBarIndex(candIdx);
                     latest.SetAtr(candAtr);
                  }
                  swingUpdated = true;
               }
            }
            else if((candIdx - swings[swingCount - 1].barPos) >= InpMinBarsBetweenSwings &&
                    (!InpFilterNoiseWithATR || candAtr <= 0.0 ||
                     MathAbs(swPrice - swings[swingCount - 1].price) >= (InpATRMultiplier * candAtr)))
            {
               swingCount++;
               ArrayResize(swings, swingCount);
               swings[swingCount - 1].time   = chronRates[candIdx].time;
               swings[swingCount - 1].price  = swPrice;
               swings[swingCount - 1].barPos = candIdx;
               swings[swingCount - 1].type   = st;
               swings[swingCount - 1].atr    = candAtr;

               CSwingPoint* pt = new CSwingPoint(swings[swingCount - 1].time, swPrice, candIdx, st, candAtr);
               pt.SetConfirmed(true);
               pt.SetStrengthScore(60);
               data.AddSwing(pt);
               swingUpdated = true;
            }
         }
      }

      if(swingUpdated)
      {
         structure.Analyze(data);
         if(structure.HasConfirmedCHoCH())
         {
            hasFreshCHoCH = true;
            lastChochDir  = structure.LastChochDirection();
         }
         RebuildZones(k);
         RebuildPools(k);
      }

      // 2. Causal FVG & Order Block Detection completed at bar k (impulse bar k-1)
      if(k >= 3)
      {
         double impAtr = chronAtr[k - 1];
         bool bullFvg = (chronRates[k].low  > chronRates[k - 2].high) && ((chronRates[k].low - chronRates[k - 2].high) >= (0.35 * impAtr));
         bool bearFvg = (chronRates[k].high < chronRates[k - 2].low)  && ((chronRates[k - 2].low - chronRates[k].high) >= (0.35 * impAtr));

         if(bullFvg || bearFvg)
         {
            SFairValueGap fvg;
            fvg.id          = (ulong)chronRates[k - 1].time;
            fvg.isBullish   = bullFvg;
            fvg.time        = chronRates[k - 1].time;
            fvg.topPrice    = bullFvg ? chronRates[k].low : chronRates[k - 2].low;
            fvg.bottomPrice = bullFvg ? chronRates[k - 2].high : chronRates[k].high;
            fvg.midPrice    = (fvg.topPrice + fvg.bottomPrice) * 0.5;
            fvg.state       = STATE_UNMITIGATED;
            fvg.fillPercentage = 0.0;

            fvgCount++;
            ArrayResize(activeFVGs, fvgCount);
            activeFVGs[fvgCount - 1] = fvg;

            double impBody = bullFvg ? (chronRates[k - 1].close - chronRates[k - 1].open)
                                     : (chronRates[k - 1].open  - chronRates[k - 1].close);
            if(impBody >= (0.8 * impAtr))
            {
               int obIdx = k - 2;
               if(bullFvg  && chronRates[obIdx].close >= chronRates[obIdx].open && obIdx > 0) obIdx--;
               if(!bullFvg && chronRates[obIdx].close <= chronRates[obIdx].open && obIdx > 0) obIdx--;

               // Check whether bars between obIdx+1 and k already closed past OB invalidation
               bool alreadyBroken = false;
               for(int b = obIdx + 1; b <= k; b++)
               {
                  if((bullFvg  && chronRates[b].close < chronRates[obIdx].low) ||
                     (!bullFvg && chronRates[b].close > chronRates[obIdx].high))
                  {
                     alreadyBroken = true;
                     break;
                  }
               }

               if(!alreadyBroken)
               {
                  SOrderBlock ob;
                  ob.id          = (ulong)chronRates[obIdx].time;
                  ob.isBullish   = bullFvg;
                  ob.time        = chronRates[obIdx].time;
                  ob.openPrice   = chronRates[obIdx].open;
                  ob.closePrice  = chronRates[obIdx].close;
                  ob.highPrice   = chronRates[obIdx].high;
                  ob.lowPrice    = chronRates[obIdx].low;
                  ob.fvgGapSize  = fvg.topPrice - fvg.bottomPrice;
                  ob.isMitigated = false;

                  obCount++;
                  ArrayResize(activeOBs, obCount);
                  activeOBs[obCount - 1] = ob;
               }
            }
         }
      }

      // 3. Incremental Mitigation Updates on Bar k
      // Zones
      bool zoneChanged = false;
      for(int z = zoneCount - 1; z >= 0; z--)
      {
         if(k <= activeZones[z].originBar)
            continue;

         if(activeZones[z].zone.type == ZONE_DEMAND)
         {
            if(chronRates[k].close < activeZones[z].zone.bottomPrice)
            {
               for(int m = z; m < zoneCount - 1; m++) activeZones[m] = activeZones[m + 1];
               zoneCount--;
               ArrayResize(activeZones, zoneCount);
               zoneChanged = true;
               continue;
            }
            if(chronRates[k].low <= activeZones[z].zone.topPrice && chronRates[k].low >= activeZones[z].zone.bottomPrice)
            {
               activeZones[z].zone.touchCount = MathMin(6, activeZones[z].zone.touchCount + 1);
               if(activeZones[z].zone.mitigationState == STATE_UNMITIGATED)
                  activeZones[z].zone.mitigationState = STATE_PARTIAL;
               double d = chronRates[k].high - activeZones[z].zone.topPrice;
               if(d > activeZones[z].maxDisp) activeZones[z].maxDisp = d;
               zoneChanged = true;
            }
         }
         else
         {
            if(chronRates[k].close > activeZones[z].zone.topPrice)
            {
               for(int m = z; m < zoneCount - 1; m++) activeZones[m] = activeZones[m + 1];
               zoneCount--;
               ArrayResize(activeZones, zoneCount);
               zoneChanged = true;
               continue;
            }
            if(chronRates[k].high >= activeZones[z].zone.bottomPrice && chronRates[k].high <= activeZones[z].zone.topPrice)
            {
               activeZones[z].zone.touchCount = MathMin(6, activeZones[z].zone.touchCount + 1);
               if(activeZones[z].zone.mitigationState == STATE_UNMITIGATED)
                  activeZones[z].zone.mitigationState = STATE_PARTIAL;
               double d = activeZones[z].zone.bottomPrice - chronRates[k].low;
               if(d > activeZones[z].maxDisp) activeZones[z].maxDisp = d;
               zoneChanged = true;
            }
         }

         if(zoneChanged)
         {
            int score = CZoneEngine::GetTimeframeScore(tf) +
                        CZoneEngine::GetRecencyScore(k - activeZones[z].originBar) +
                        CZoneEngine::GetTouchScore(activeZones[z].zone.touchCount) +
                        CZoneEngine::GetReactionScore(activeZones[z].maxDisp, activeZones[z].formAtr);
            activeZones[z].zone.strengthScore = MathMin(100, MathMax(0, score));
         }
      }
      if(zoneChanged)
         SyncZonesToMarketData();

      // Order Blocks (skip newly created OB on bar k whose candle was <= k-2)
      data.ClearOrderBlocks();
      for(int o = obCount - 1; o >= 0; o--)
      {
         bool mit = (activeOBs[o].isBullish  && chronRates[k].close < activeOBs[o].lowPrice) ||
                    (!activeOBs[o].isBullish && chronRates[k].close > activeOBs[o].highPrice);
         if(mit)
         {
            for(int m = o; m < obCount - 1; m++) activeOBs[m] = activeOBs[m + 1];
            obCount--;
            ArrayResize(activeOBs, obCount);
            continue;
         }
      }
      for(int o = 0; o < obCount; o++)
         data.AddOrderBlock(activeOBs[o]);

      // FVGs
      data.ClearFVGs();
      for(int f = fvgCount - 1; f >= 0; f--)
      {
         // Only check mitigation on bars strictly after creation bar k
         if(chronRates[k].time > activeFVGs[f].time && k >= 3 && activeFVGs[f].time < chronRates[k - 1].time)
         {
            if(activeFVGs[f].isBullish)
            {
               if(chronRates[k].low <= activeFVGs[f].bottomPrice)
               {
                  for(int m = f; m < fvgCount - 1; m++) activeFVGs[m] = activeFVGs[m + 1];
                  fvgCount--;
                  ArrayResize(activeFVGs, fvgCount);
                  continue;
               }
               if(chronRates[k].low <= activeFVGs[f].midPrice)
               {
                  activeFVGs[f].state = STATE_PARTIAL;
                  activeFVGs[f].fillPercentage = 50.0;
               }
            }
            else
            {
               if(chronRates[k].high >= activeFVGs[f].topPrice)
               {
                  for(int m = f; m < fvgCount - 1; m++) activeFVGs[m] = activeFVGs[m + 1];
                  fvgCount--;
                  ArrayResize(activeFVGs, fvgCount);
                  continue;
               }
               if(chronRates[k].high >= activeFVGs[f].midPrice)
               {
                  activeFVGs[f].state = STATE_PARTIAL;
                  activeFVGs[f].fillPercentage = 50.0;
               }
            }
         }
      }
      for(int f = 0; f < fvgCount; f++)
         data.AddFVG(activeFVGs[f]);

      // 4. Liquidity Pool Consumption & Wick Sweep Detection on bar k
      bool matchedHigh = false;
      bool matchedLow  = false;

      for(int p = poolCount - 1; p >= 0; p--)
      {
         if(chronRates[k].time <= activePools[p].lastTime)
            continue;

         bool isHighLvl = (activePools[p].type == LIQ_EQH);
         double lvl = isHighLvl ? activePools[p].upperPrice : activePools[p].lowerPrice;
         bool wickSweep = CLiquidityEngine::IsWickSweep(chronRates[k], lvl, isHighLvl);
         bool bodyBreak = isHighLvl ? (chronRates[k].close > lvl) : (chronRates[k].close < lvl);

         if(wickSweep && ((isHighLvl && !matchedHigh) || (!isHighLvl && !matchedLow)))
         {
            SLiquiditySweep sw;
            sw.id               = (ulong)chronRates[k].time;
            sw.isBullishSweep   = !isHighLvl;
            sw.sweepPrice       = activePools[p].price;
            sw.extremeWickPrice = isHighLvl ? chronRates[k].high : chronRates[k].low;
            sw.time             = chronRates[k].time;
            sw.barIndex         = 1;
            sw.isPoolSweep      = true;
            sw.poolType         = activePools[p].type;

            latestSweep    = sw;
            latestSweepBar = k;
            hasRecentSweep = true;
            if(isHighLvl) matchedHigh = true; else matchedLow = true;

            for(int m = p; m < poolCount - 1; m++) activePools[m] = activePools[m + 1];
            poolCount--;
            ArrayResize(activePools, poolCount);
         }
         else if(bodyBreak)
         {
            for(int m = p; m < poolCount - 1; m++) activePools[m] = activePools[m + 1];
            poolCount--;
            ArrayResize(activePools, poolCount);
         }
      }
      data.ClearLiquidityPools();
      for(int p = 0; p < poolCount; p++)
         data.AddLiquidityPool(activePools[p]);

      // Also check intact recent confirmed swings for stop-run sweeps
      int minSwCheck = MathMax(0, swingCount - 20);
      for(int s = swingCount - 1; s >= minSwCheck; s--)
      {
         if(matchedHigh && matchedLow)
            break;

         bool isHighLvl = (swings[s].type == SWING_HIGH);
         if((isHighLvl && matchedHigh) || (!isHighLvl && matchedLow))
            continue;
         if(isHighLvl  && s == lastSweepHighSwingIdx) continue;
         if(!isHighLvl && s == lastSweepLowSwingIdx)  continue;
         if(chronRates[k].time <= swings[s].time)
            continue;

         double lvl = swings[s].price;
         bool wickSweep = CLiquidityEngine::IsWickSweep(chronRates[k], lvl, isHighLvl);
         if(!wickSweep)
            continue;

         bool brokenPrior = false;
         for(int b = swings[s].barPos + 1; b < k; b++)
         {
            if((isHighLvl && chronRates[b].close > lvl) || (!isHighLvl && chronRates[b].close < lvl))
            {
               brokenPrior = true;
               break;
            }
         }
         if(brokenPrior)
            continue;

         SLiquiditySweep sw;
         sw.id               = (ulong)chronRates[k].time;
         sw.isBullishSweep   = !isHighLvl;
         sw.sweepPrice       = lvl;
         sw.extremeWickPrice = isHighLvl ? chronRates[k].high : chronRates[k].low;
         sw.time             = chronRates[k].time;
         sw.barIndex         = 1;
         sw.isPoolSweep      = false;
         sw.poolType         = LIQ_NONE;

         latestSweep    = sw;
         latestSweepBar = k;
         hasRecentSweep = true;
         if(isHighLvl) { matchedHigh = true; lastSweepHighSwingIdx = s; }
         else          { matchedLow  = true; lastSweepLowSwingIdx  = s; }
      }
   }
};

// Computes exact base MTF Confluence Score matching CTimeframeManager::CalculateConfluence()
int ComputeCausalConfluenceScore(const CCausalTierState &macro,
                                 const CCausalTierState &setup,
                                 const CCausalTierState &trig,
                                 const double price)
{
   ENUM_TREND_BIAS macroBias   = macro.data.GetTrendBias();
   ENUM_TREND_BIAS setupBias   = setup.data.GetTrendBias();
   ENUM_TREND_BIAS triggerBias = trig.data.GetTrendBias();

   int score = 40;
   if(macroBias == setupBias && macroBias != BIAS_NEUTRAL)
   {
      score += 35;
      if(triggerBias == macroBias)
         score += 15;
   }
   else if(macroBias != BIAS_NEUTRAL && setupBias == BIAS_NEUTRAL)
   {
      score += 15;
   }
   else if(macroBias != setupBias && macroBias != BIAS_NEUTRAL && setupBias != BIAS_NEUTRAL)
   {
      score -= 25;
   }

   if(setup.HasActiveSweep() || trig.HasActiveSweep())
      score += 10;

   if(price > 0.0 && macroBias != BIAS_NEUTRAL)
   {
      bool isBull = (macroBias == BIAS_BULLISH);
      ENUM_ZONE_TYPE alignedZone = isBull ? ZONE_DEMAND : ZONE_SUPPLY;
      bool inPOI = false;

      for(int z = 0; z < macro.data.TotalZones(); z++)
      {
         SZone zn;
         if(macro.data.GetZone(z, zn) && zn.mitigationState != STATE_MITIGATED && zn.type == alignedZone)
         {
            if(price >= zn.bottomPrice && price <= zn.topPrice) { inPOI = true; break; }
         }
      }
      if(!inPOI)
      {
         for(int o = 0; o < macro.data.TotalOrderBlocks(); o++)
         {
            SOrderBlock ob;
            if(macro.data.GetOrderBlock(o, ob) && !ob.isMitigated && ob.isBullish == isBull)
            {
               if(price >= ob.lowPrice && price <= ob.highPrice) { inPOI = true; break; }
            }
         }
      }
      if(inPOI)
         score += 10;
   }

   return MathMin(100, MathMax(0, score));
}

int BiasToInt(const ENUM_TREND_BIAS b)
{
   if(b == BIAS_BULLISH) return 1;
   if(b == BIAS_BEARISH) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   ENUM_TIMEFRAMES trigTF  = (InpExportTimeframe == PERIOD_CURRENT) ? _Period : InpExportTimeframe;
   ENUM_TIMEFRAMES setupTF = InpSetupTimeframe;
   ENUM_TIMEFRAMES macroTF = InpMacroTimeframe;

   int trigNeeded  = InpBarsToExport + InpWarmupBars + InpForwardLookahead + 20;
   int trigSec     = PeriodSeconds(trigTF);  if(trigSec  <= 0) trigSec  = 900;
   int setupSec    = PeriodSeconds(setupTF); if(setupSec <= 0) setupSec = 3600;
   int macroSec    = PeriodSeconds(macroTF); if(macroSec <= 0) macroSec = 14400;

   int setupNeeded = MathMax(600, (int)MathCeil((double)trigNeeded * trigSec / setupSec) + 250);
   int macroNeeded = MathMax(600, (int)MathCeil((double)trigNeeded * trigSec / macroSec) + 250);

   CCausalTierState trigState, setupState, macroState;
   if(!trigState.LoadHistory(_Symbol, trigTF, trigNeeded))
   {
      Print(StringFormat("[EXPORT ERROR] Insufficient trigger bars for %s %s.", _Symbol, CUtilities::PeriodToString(trigTF)));
      return;
   }
   if(!setupState.LoadHistory(_Symbol, setupTF, setupNeeded))
   {
      Print(StringFormat("[EXPORT ERROR] Insufficient setup bars for %s %s.", _Symbol, CUtilities::PeriodToString(setupTF)));
      return;
   }
   if(!macroState.LoadHistory(_Symbol, macroTF, macroNeeded))
   {
      Print(StringFormat("[EXPORT ERROR] Insufficient macro bars for %s %s.", _Symbol, CUtilities::PeriodToString(macroTF)));
      return;
   }

   // Configure exact CSignalGenerator matching InstitutionalSMC_EA
   CSignalGenerator sigGen;
   sigGen.SetMinRiskReward(InpExpMinRiskReward);
   sigGen.SetMinConfluenceScore(InpExpMinConfluence);
   sigGen.SetSlAtrBuffer(InpExpSlAtrBuffer);
   sigGen.SetFvgProximityAtr(InpExpFvgProximityAtr);
   sigGen.SetStopAtrBounds(InpExpMinStopAtrMult, 5.0);
   sigGen.SetRequireHTFPOI(InpExpRequireHTFPOI);
   sigGen.SetRequireSetupAlignment(InpExpRequireSetupHarm);
   sigGen.SetRequireFVGOnly(InpExpRequireFVGMit);
   sigGen.SetRequireFVGOrSweep(true);
   sigGen.SetRequireSweepOrCHoCH(InpExpRequireSweepCHoCH);
   sigGen.SetRequireRejectionCandle(InpExpRequireCandleConf);
   sigGen.SetMaxTriggerBodyAtr(InpExpMaxTriggerBodyAtr);

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point <= 0.0) point = 0.00001;
   long spreadPts = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   double spreadPrice = (double)MathMax(0, spreadPts) * point;

   string fileName = StringFormat("%s_%s_%s.csv",
                                  InpFilePrefix,
                                  _Symbol,
                                  CUtilities::PeriodToString(trigTF));
   int flags = FILE_WRITE | FILE_CSV | FILE_ANSI | (InpUseCommonFolder ? FILE_COMMON : 0);
   int handle = FileOpen(fileName, flags, ',');
   if(handle == INVALID_HANDLE)
   {
      Print(StringFormat("[EXPORT ERROR] Cannot open %s for writing (Error=%d).", fileName, GetLastError()));
      return;
   }

   // Canonical 21 columns + SignalGenerator diagnostic metadata
   FileWrite(handle,
             "Timestamp",
             "Epoch",
             "Open",
             "High",
             "Low",
             "Close",
             "Tick_Volume",
             "ATR",
             "Distance_To_Nearest_OB_ATR",
             "HTF_Bias",
             "Trigger_Bias",
             "Active_Zone_Strength_Score",
             "Is_Sweep_Forming",
             "In_FVG",
             "Distance_To_Nearest_FVG_ATR",
             "Body_ATR_Ratio",
             "Upper_Wick_Ratio",
             "Lower_Wick_Ratio",
             "Session_Phase",
             "Setup_Direction",
             "Target_Win_2R",
             "Setup_Score",
             "Risk_Reward",
             "SL_ATR_Dist",
             "Has_HTF_POI",
             "Has_CHoCH",
             "Realized_R");

   int minWarmup = InpSwingLeftBars + InpSwingRightBars + 20;
   int effectiveWarmup = MathMin(InpWarmupBars, MathMax(minWarmup, trigState.totalBars - InpForwardLookahead - 10));
   int startExportIdx  = MathMax(effectiveWarmup, InpSwingLeftBars + InpSwingRightBars + 10);
   int endExportIdx    = trigState.totalBars - InpForwardLookahead - 1;
   int exportedRows    = 0;
   datetime lastSigTime = 0;

   for(int i = 0; i <= endExportIdx; i++)
   {
      datetime barCloseTime = (datetime)(trigState.chronRates[i].time + trigSec);

      macroState.AdvanceToCloseTime(barCloseTime);
      setupState.AdvanceToCloseTime(barCloseTime);
      trigState.AdvanceToCloseTime(barCloseTime);

      if(i < startExportIdx)
         continue;

      double atr    = trigState.chronAtr[i];
      double closeP = trigState.chronRates[i].close;
      double bid    = closeP;
      double ask    = closeP + spreadPrice;

      // 1. Extract Point-in-Time Structural Features from Real Tier Repositories
      double minObDistAtr = 99.0;
      for(int o = 0; o < trigState.data.TotalOrderBlocks(); o++)
      {
         SOrderBlock ob;
         if(trigState.data.GetOrderBlock(o, ob) && !ob.isMitigated)
         {
            double mid = (ob.highPrice + ob.lowPrice) * 0.5;
            double d = MathAbs(closeP - mid) / atr;
            if(d < minObDistAtr) minObDistAtr = d;
         }
      }

      double minFvgDistAtr = 99.0;
      int inFvg = 0;
      for(int f = 0; f < trigState.data.TotalFVGs(); f++)
      {
         SFairValueGap fvg;
         if(trigState.data.GetFVG(f, fvg) && fvg.state != STATE_MITIGATED)
         {
            if(closeP >= fvg.bottomPrice && closeP <= fvg.topPrice)
               inFvg = 1;
            double d = MathAbs(closeP - fvg.midPrice) / atr;
            if(d < minFvgDistAtr) minFvgDistAtr = d;
         }
      }

      int activeZoneScore = 0;
      for(int z = 0; z < trigState.data.TotalZones(); z++)
      {
         SZone zn;
         if(trigState.data.GetZone(z, zn) && zn.mitigationState != STATE_MITIGATED)
         {
            if(closeP >= (zn.bottomPrice - atr) && closeP <= (zn.topPrice + atr))
            {
               if(zn.strengthScore > activeZoneScore)
                  activeZoneScore = zn.strengthScore;
            }
         }
      }

      SLiquiditySweep trigSweep = trigState.GetSweepForEval();
      bool hasTrigSweep = trigState.HasActiveSweep();
      int isSweepForming = (hasTrigSweep && trigSweep.barIndex == 1) ? 1 : 0;

      int htfBias  = BiasToInt(macroState.data.GetTrendBias());
      int trigBias = BiasToInt(trigState.data.GetTrendBias());

      double range     = trigState.chronRates[i].high - trigState.chronRates[i].low;
      double bodyRatio = MathAbs(trigState.chronRates[i].close - trigState.chronRates[i].open) / atr;
      double upperWick = (range > 0.0) ? (trigState.chronRates[i].high - MathMax(trigState.chronRates[i].open, trigState.chronRates[i].close)) / range : 0.0;
      double lowerWick = (range > 0.0) ? (MathMin(trigState.chronRates[i].open, trigState.chronRates[i].close) - trigState.chronRates[i].low) / range : 0.0;

      // 2. Evaluate Exact SignalGenerator Setup Parity
      int baseMtfScore = ComputeCausalConfluenceScore(macroState, setupState, trigState, bid);
      SSignalSetup buySig, sellSig, chosenSig;
      bool hasBuy  = sigGen.EvaluateSetupFromData(_Symbol, true,  macroState.data, setupState.data, trigState.data,
                                                  bid, ask, atr, baseMtfScore,
                                                  hasTrigSweep, trigSweep, trigState.hasFreshCHoCH, trigState.lastChochDir, buySig);
      bool hasSell = sigGen.EvaluateSetupFromData(_Symbol, false, macroState.data, setupState.data, trigState.data,
                                                  bid, ask, atr, baseMtfScore,
                                                  hasTrigSweep, trigSweep, trigState.hasFreshCHoCH, trigState.lastChochDir, sellSig);

      if(InpExpRequireCandleConf || InpExpMaxTriggerBodyAtr > 0.0)
      {
         if(CSignalGenerator::IsCandleExhausted(trigState.chronRates[i].open, trigState.chronRates[i].close, atr, InpExpMaxTriggerBodyAtr))
         {
            hasBuy  = false;
            hasSell = false;
         }
         if(InpExpRequireCandleConf)
         {
            if(hasBuy  && trigState.chronRates[i].close <= trigState.chronRates[i].open) hasBuy  = false;
            if(hasSell && trigState.chronRates[i].close >= trigState.chronRates[i].open) hasSell = false;
         }
      }

      int setupDir = 0;
      if(hasBuy && hasSell)
         chosenSig = (buySig.confluenceScore >= sellSig.confluenceScore) ? buySig : sellSig;
      else if(hasBuy)
         chosenSig = buySig;
      else if(hasSell)
         chosenSig = sellSig;

      if(chosenSig.direction != SIGNAL_NONE && chosenSig.signalTime != lastSigTime)
      {
         setupDir = (chosenSig.direction == SIGNAL_BUY) ? 1 : -1;
         lastSigTime = chosenSig.signalTime;
      }

      // 3. Conservative Forward Outcome Labeling (Parity with Limit Retest, Partial TP & Delayed BE)
      int targetWin = 0;
      int setupScore = 0;
      double riskReward = 0.0;
      double slAtrDist = 0.0;
      double realizedR = 0.0;
      int hasHtfPoi = 0;
      int hasChoch = trigState.hasFreshCHoCH ? 1 : 0;

      if(setupDir != 0)
      {
         bool   isBuySig  = (setupDir == 1);
         setupScore = chosenSig.confluenceScore;
         hasHtfPoi  = chosenSig.hasHTFZoneOrOB ? 1 : 0;

         double entryP = trigState.chronRates[i + 1].open + (isBuySig ? spreadPrice : 0.0);
         double slP    = chosenSig.stopLoss;
         double tpP    = chosenSig.takeProfit;
         int    fillBar = i + 1;
         bool   filled  = true;

         if(InpExpUseLimitEntry)
         {
            double limP = 0.0;
            if(sigGen.SuggestLimitEntryPriceFromData(trigState.data, &setupState.data, _Symbol, isBuySig,
                                                     chosenSig.entryPrice, atr, 1.5, limP))
            {
               double limRisk = isBuySig ? (limP - slP) : (slP - limP);
               if(limRisk >= (atr * InpExpMinStopAtrMult))
               {
                  filled = false;
                  int expEnd = MathMin(trigState.totalBars - InpForwardLookahead - 1, i + MathMax(1, InpExpLimitExpiryBars));
                  for(int b = i + 1; b <= expEnd; b++)
                  {
                     bool slFirst = isBuySig ? (trigState.chronRates[b].low <= slP) : (trigState.chronRates[b].high >= slP);
                     bool touched = isBuySig ? (trigState.chronRates[b].low <= (limP - spreadPrice))
                                             : (trigState.chronRates[b].high >= limP);
                     if(touched && !slFirst)
                     {
                        entryP  = limP;
                        fillBar = b;
                        filled  = true;
                        break;
                     }
                     if(slFirst)
                        break;
                  }
               }
            }
         }

         double normRisk = isBuySig ? (entryP - slP) : (slP - entryP);
         double normRew  = isBuySig ? (tpP - entryP) : (entryP - tpP);
         bool validFill = filled && (normRisk > 0.0) && (normRew > 0.0);

         if(validFill)
         {
            riskReward = normRew / normRisk;
            slAtrDist  = normRisk / atr;

            double activeSL = slP;
            double remFrac  = 1.0;
            bool   partDone = false;
            bool   beDone   = false;
            double bankedR  = 0.0;
            bool   closed   = false;

            int endFwd = MathMin(trigState.totalBars - 1, fillBar + InpForwardLookahead);
            for(int fwd = fillBar; fwd <= endFwd; fwd++)
            {
               double barHi = trigState.chronRates[fwd].high;
               double barLo = trigState.chronRates[fwd].low;
               bool hitSL = isBuySig ? (barLo <= activeSL) : (barHi >= activeSL);
               bool hitTP = isBuySig ? (barHi >= tpP)      : (barLo <= tpP);

               // Conservative intra-bar tie-breaker: SL evaluates before TP/scaling
               if(hitSL)
               {
                  double slR = isBuySig ? ((activeSL - entryP) / normRisk) : ((entryP - activeSL) / normRisk);
                  realizedR = bankedR + remFrac * slR;
                  closed    = true;
                  break;
               }
               if(hitTP)
               {
                  realizedR = bankedR + remFrac * riskReward;
                  closed    = true;
                  break;
               }

               double favDist = isBuySig ? (barHi - entryP) : (entryP - barLo);
               if(InpExpEnablePartialTP && !partDone && InpExpPartialTriggerR > 0.0)
               {
                  double partArm = MathMax(atr * 1.0, normRisk * InpExpPartialTriggerR);
                  if(favDist >= partArm)
                  {
                     double bankTrigR = partArm / normRisk;
                     bankedR += InpExpPartialFraction * bankTrigR;
                     remFrac -= InpExpPartialFraction;
                     partDone = true;
                  }
               }
               if(InpExpEnableBreakEven && !beDone)
               {
                  double beTrig = MathMax(InpExpBreakEvenAtrMult * atr, normRisk * MathMax(1.0, InpExpBreakEvenTriggerR));
                  if(favDist >= beTrig)
                  {
                     activeSL = CRiskManager::ComputeBreakEvenPrice(_Symbol, isBuySig, entryP, normRisk, atr, InpExpBreakEvenLockR);
                     beDone   = true;
                  }
               }
            }

            if(!closed)
            {
               double lastClose = trigState.chronRates[endFwd].close;
               double openR     = isBuySig ? ((lastClose - entryP) / normRisk) : ((entryP - lastClose) / normRisk);
               realizedR        = bankedR + remFrac * openR;
            }
            targetWin = (realizedR >= 0.80) ? 1 : 0;
         }
         else
         {
            setupDir   = 0;
            setupScore = 0;
            riskReward = 0.0;
            slAtrDist  = 0.0;
            realizedR  = 0.0;
            hasHtfPoi  = 0;
         }
      }

      FileWrite(handle,
                TimeToString(trigState.chronRates[i].time, TIME_DATE | TIME_MINUTES),
                (long)trigState.chronRates[i].time,
                DoubleToString(trigState.chronRates[i].open,  _Digits),
                DoubleToString(trigState.chronRates[i].high,  _Digits),
                DoubleToString(trigState.chronRates[i].low,   _Digits),
                DoubleToString(trigState.chronRates[i].close, _Digits),
                (long)trigState.chronRates[i].tick_volume,
                DoubleToString(atr, _Digits),
                DoubleToString(minObDistAtr, 4),
                htfBias,
                trigBias,
                activeZoneScore,
                isSweepForming,
                inFvg,
                DoubleToString(minFvgDistAtr, 4),
                DoubleToString(bodyRatio, 4),
                DoubleToString(upperWick, 4),
                DoubleToString(lowerWick, 4),
                GetSessionPhaseUTC(trigState.chronRates[i].time),
                setupDir,
                targetWin,
                setupScore,
                DoubleToString(riskReward, 2),
                DoubleToString(slAtrDist, 4),
                hasHtfPoi,
                hasChoch,
                DoubleToString(realizedR, 4));

      exportedRows++;
   }

   FileClose(handle);
   Print(StringFormat("[IMSF EXPORT v2.0] Exported %d rows (%s/%s/%s) for %s -> %s",
                      exportedRows,
                      CUtilities::PeriodToString(macroTF),
                      CUtilities::PeriodToString(setupTF),
                      CUtilities::PeriodToString(trigTF),
                      _Symbol,
                      fileName));
}
//+------------------------------------------------------------------+
