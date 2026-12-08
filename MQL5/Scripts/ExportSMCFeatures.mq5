//+------------------------------------------------------------------+
//|                                          ExportSMCFeatures.mq5 |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, InstitutionalSMC"
#property link        "https://github.com/institutional-smc"
#property version     "1.00"
#property description "Phase 13: Point-in-Time Institutional SMC Feature Exporter for Python & ML"
#property script_show_inputs
#property strict

#include <SMC/Types.mqh>
#include <SMC/Settings.mqh>
#include <SMC/Utilities.mqh>

//--- Exporter Configuration Inputs
input group "=== Phase 13: ML Feature Export Configuration ==="
input ENUM_TIMEFRAMES InpExportTimeframe   = PERIOD_CURRENT; // Trigger Timeframe to Export
input ENUM_TIMEFRAMES InpMacroTimeframe    = PERIOD_H4;      // HTF Macro Reference Timeframe
input int             InpBarsToExport      = 1500;           // Number of Closed Bars to Export
input int             InpWarmupBars        = 250;            // Warmup History Bars Prior to Start
input int             InpForwardLookahead  = 24;             // Forward Bars for 2R Outcome Labeling
input double          InpLabelRiskReward   = 2.0;            // Target R:R Multiple for Trade Label
input bool            InpUseCommonFolder   = false;          // Save in Terminal Common\Files Folder
input string          InpFilePrefix        = "smc_features"; // Output CSV Filename Prefix

// Lightweight causal structure/zone record for point-in-time historical scan
struct SCausalSwing
{
   datetime        time;
   double          price;
   int             barPos; // chronological index (0 = oldest)
   ENUM_SWING_TYPE type;
};

struct SCausalOB
{
   bool     isBullish;
   double   highPrice;
   double   lowPrice;
   double   midPrice;
   bool     mitigated;
};

struct SCausalZone
{
   ENUM_ZONE_TYPE type;
   double         topPrice;
   double         bottomPrice;
   int            strengthScore;
   bool           mitigated;
};

struct SCausalFVG
{
   bool   isBullish;
   double topPrice;
   double bottomPrice;
   double midPrice;
   bool   mitigated;
};

//+------------------------------------------------------------------+
//| Helper: Maps UTC hour to Phase 13 Session_Phase label            |
//+------------------------------------------------------------------+
string GetSessionPhaseUTC(const datetime barTime)
{
   // Convert server barTime to approximate GMT using broker server-GMT offset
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
//| Helper: Computes causal HTF bias from confirmed swings <= time   |
//+------------------------------------------------------------------+
int ComputeCausalHTFBias(const MqlRates &htfChron[],
                         const double &htfAtrChron[],
                         const int htfCount,
                         const datetime currentTime,
                         const int leftBars,
                         const int rightBars,
                         const int minBarsBetween,
                         const double atrMult,
                         const double epsilon)
{
   // Only use HTF bars whose right-confirmation bars have closed at or before currentTime
   int maxValidIdx = -1;
   for(int k = htfCount - 1; k >= 0; k--)
   {
      if(htfChron[k].time <= currentTime)
      {
         maxValidIdx = k;
         break;
      }
   }

   if(maxValidIdx < (leftBars + rightBars + 5))
      return 0;

   SCausalSwing swings[];
   int swCount = 0;

   for(int i = leftBars; i <= maxValidIdx - rightBars; i++)
   {
      bool isHigh = true;
      bool isLow  = true;

      for(int l = 1; l <= leftBars; l++)
      {
         if(htfChron[i].high <= htfChron[i - l].high) isHigh = false;
         if(htfChron[i].low  >= htfChron[i - l].low)  isLow  = false;
         if(!isHigh && !isLow) break;
      }
      if(isHigh || isLow)
      {
         for(int r = 1; r <= rightBars; r++)
         {
            if(htfChron[i].high < htfChron[i + r].high) isHigh = false;
            if(htfChron[i].low  > htfChron[i + r].low)  isLow  = false;
            if(!isHigh && !isLow) break;
         }
      }

      if(!isHigh && !isLow)
         continue;

      ENUM_SWING_TYPE st = isHigh ? SWING_HIGH : SWING_LOW;
      double price = isHigh ? htfChron[i].high : htfChron[i].low;
      double atr   = (htfAtrChron[i] > 0.0 && htfAtrChron[i] != EMPTY_VALUE) ? htfAtrChron[i] : (htfChron[i].high - htfChron[i].low);

      if(swCount == 0)
      {
         ArrayResize(swings, 1);
         swings[0].time   = htfChron[i].time;
         swings[0].price  = price;
         swings[0].barPos = i;
         swings[0].type   = st;
         swCount = 1;
         continue;
      }

      if(swings[swCount - 1].type == st)
      {
         if((st == SWING_HIGH && price > swings[swCount - 1].price) ||
            (st == SWING_LOW  && price < swings[swCount - 1].price))
         {
            swings[swCount - 1].price  = price;
            swings[swCount - 1].time   = htfChron[i].time;
            swings[swCount - 1].barPos = i;
         }
         continue;
      }

      if((i - swings[swCount - 1].barPos) < minBarsBetween)
         continue;
      if(atr > 0.0 && MathAbs(price - swings[swCount - 1].price) < (atrMult * atr))
         continue;

      swCount++;
      ArrayResize(swings, swCount);
      swings[swCount - 1].time   = htfChron[i].time;
      swings[swCount - 1].price  = price;
      swings[swCount - 1].barPos = i;
      swings[swCount - 1].type   = st;
   }

   if(swCount < 4)
      return 0;

   // Classify last two highs & last two lows
   double lastH = 0.0, prevH = 0.0, lastL = 0.0, prevL = 0.0;
   int hSeen = 0, lSeen = 0;

   for(int s = swCount - 1; s >= 0 && (hSeen < 2 || lSeen < 2); s--)
   {
      if(swings[s].type == SWING_HIGH && hSeen < 2)
      {
         if(hSeen == 0) lastH = swings[s].price;
         else           prevH = swings[s].price;
         hSeen++;
      }
      else if(swings[s].type == SWING_LOW && lSeen < 2)
      {
         if(lSeen == 0) lastL = swings[s].price;
         else           prevL = swings[s].price;
         lSeen++;
      }
   }

   if(hSeen < 2 || lSeen < 2)
      return 0;

   bool hh = (lastH > prevH + epsilon);
   bool lh = !hh;
   bool hl = (lastL > prevL + epsilon);
   bool ll = !hl;

   if(hh && hl) return 1;
   if(lh && ll) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   ENUM_TIMEFRAMES trigTF = (InpExportTimeframe == PERIOD_CURRENT) ? _Period : InpExportTimeframe;
   ENUM_TIMEFRAMES htfTF  = InpMacroTimeframe;

   int totalNeeded = InpBarsToExport + InpWarmupBars + InpForwardLookahead + 10;

   int minWarmup = InpSwingLeftBars + InpSwingRightBars + 20;
   MqlRates trigSeries[];
   ArraySetAsSeries(trigSeries, true);
   int trigCopied = CopyRates(_Symbol, trigTF, 1, totalNeeded, trigSeries);
   if(trigCopied < (minWarmup + InpForwardLookahead + 10))
   {
      Print(StringFormat("[EXPORT ERROR] Insufficient trigger bars for %s %s (Copied=%d).",
                         _Symbol, CUtilities::PeriodToString(trigTF), trigCopied));
      return;
   }

   MqlRates htfSeries[];
   ArraySetAsSeries(htfSeries, true);
   int htfNeeded = MathMax(600, totalNeeded / 2);
   int htfCopied = CopyRates(_Symbol, htfTF, 1, htfNeeded, htfSeries);
   if(htfCopied < 40)
   {
      Print(StringFormat("[EXPORT ERROR] Insufficient HTF bars for %s %s (Copied=%d).",
                         _Symbol, CUtilities::PeriodToString(htfTF), htfCopied));
      return;
   }

   // Prepare ATR buffers
   int trigAtrHandle = iATR(_Symbol, trigTF, InpATRPeriod);
   int htfAtrHandle  = iATR(_Symbol, htfTF, InpATRPeriod);

   double trigAtrSeries[];
   double htfAtrSeries[];
   ArraySetAsSeries(trigAtrSeries, true);
   ArraySetAsSeries(htfAtrSeries, true);

   bool hasTrigAtr = (trigAtrHandle != INVALID_HANDLE && CopyBuffer(trigAtrHandle, 0, 1, trigCopied, trigAtrSeries) == trigCopied);
   bool hasHtfAtr  = (htfAtrHandle  != INVALID_HANDLE && CopyBuffer(htfAtrHandle,  0, 1, htfCopied,  htfAtrSeries)  == htfCopied);

   // Reverse to chronological order (index 0 = oldest, count-1 = newest closed bar)
   MqlRates trigChron[];
   double   trigAtrChron[];
   ArrayResize(trigChron, trigCopied);
   ArrayResize(trigAtrChron, trigCopied);
   for(int k = 0; k < trigCopied; k++)
   {
      int src = trigCopied - 1 - k;
      trigChron[k]    = trigSeries[src];
      trigAtrChron[k] = (hasTrigAtr && trigAtrSeries[src] != EMPTY_VALUE && MathIsValidNumber(trigAtrSeries[src]))
                        ? trigAtrSeries[src]
                        : (trigSeries[src].high - trigSeries[src].low);
   }

   MqlRates htfChron[];
   double   htfAtrChron[];
   ArrayResize(htfChron, htfCopied);
   ArrayResize(htfAtrChron, htfCopied);
   for(int k = 0; k < htfCopied; k++)
   {
      int src = htfCopied - 1 - k;
      htfChron[k]    = htfSeries[src];
      htfAtrChron[k] = (hasHtfAtr && htfAtrSeries[src] != EMPTY_VALUE && MathIsValidNumber(htfAtrSeries[src]))
                       ? htfAtrSeries[src]
                       : (htfSeries[src].high - htfSeries[src].low);
   }

   if(trigAtrHandle != INVALID_HANDLE) IndicatorRelease(trigAtrHandle);
   if(htfAtrHandle  != INVALID_HANDLE) IndicatorRelease(htfAtrHandle);

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double epsilon = (point > 0.0) ? (point * 0.5) : 0.00001;

   // Build filename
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

   // Standardized CSV Header matching Python/smc_schema.py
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
             "Target_Win_2R");

   // Causal incremental state across trigger bars
   SCausalSwing trigSwings[];
   int trigSwCount = 0;

   SCausalOB obs[];
   int obCount = 0;

   SCausalZone zones[];
   int zoneCount = 0;

   SCausalFVG fvgs[];
   int fvgCount = 0;

   int lastSweepHighIdx = -1;
   int lastSweepLowIdx  = -1;

   int effectiveWarmup = MathMin(InpWarmupBars, MathMax(minWarmup, trigCopied - InpForwardLookahead - 10));
   int startExportIdx  = MathMax(effectiveWarmup, InpSwingLeftBars + InpSwingRightBars + 10);
   int endExportIdx    = trigCopied - InpForwardLookahead - 1;
   int exportedRows    = 0;

   int htfCursor       = -1;
   int prevHtfCursor   = -2;
   int cachedHtfBias   = 0;

   for(int i = InpSwingLeftBars; i <= endExportIdx; i++)
   {
      double atr = trigAtrChron[i];
      if(atr <= 0.0) atr = MathMax(point * 10.0, trigChron[i].high - trigChron[i].low);

      // 1. Confirm Swing Pivot strictly at bar (i - InpSwingRightBars) using only bars <= i
      int candIdx = i - InpSwingRightBars;
      if(candIdx >= InpSwingLeftBars)
      {
         bool isHigh = true;
         bool isLow  = true;
         for(int l = 1; l <= InpSwingLeftBars; l++)
         {
            if(trigChron[candIdx].high <= trigChron[candIdx - l].high) isHigh = false;
            if(trigChron[candIdx].low  >= trigChron[candIdx - l].low)  isLow  = false;
         }
         for(int r = 1; r <= InpSwingRightBars; r++)
         {
            if(trigChron[candIdx].high < trigChron[candIdx + r].high) isHigh = false;
            if(trigChron[candIdx].low  > trigChron[candIdx + r].low)  isLow  = false;
         }

         if(isHigh != isLow)
         {
            ENUM_SWING_TYPE st = isHigh ? SWING_HIGH : SWING_LOW;
            double swPrice = isHigh ? trigChron[candIdx].high : trigChron[candIdx].low;
            double candAtr = trigAtrChron[candIdx];

            bool accepted = false;
            if(trigSwCount == 0)
            {
               ArrayResize(trigSwings, 1);
               trigSwings[0].time   = trigChron[candIdx].time;
               trigSwings[0].price  = swPrice;
               trigSwings[0].barPos = candIdx;
               trigSwings[0].type   = st;
               trigSwCount = 1;
               accepted = true;
            }
            else if(trigSwings[trigSwCount - 1].type == st)
            {
               if((st == SWING_HIGH && swPrice > trigSwings[trigSwCount - 1].price) ||
                  (st == SWING_LOW  && swPrice < trigSwings[trigSwCount - 1].price))
               {
                  trigSwings[trigSwCount - 1].price  = swPrice;
                  trigSwings[trigSwCount - 1].time   = trigChron[candIdx].time;
                  trigSwings[trigSwCount - 1].barPos = candIdx;
                  accepted = true;
               }
            }
            else if((candIdx - trigSwings[trigSwCount - 1].barPos) >= InpMinBarsBetweenSwings &&
                    (!InpFilterNoiseWithATR || candAtr <= 0.0 || MathAbs(swPrice - trigSwings[trigSwCount - 1].price) >= (InpATRMultiplier * candAtr)))
            {
               trigSwCount++;
               ArrayResize(trigSwings, trigSwCount);
               trigSwings[trigSwCount - 1].time   = trigChron[candIdx].time;
               trigSwings[trigSwCount - 1].price  = swPrice;
               trigSwings[trigSwCount - 1].barPos = candIdx;
               trigSwings[trigSwCount - 1].type   = st;
               accepted = true;
            }

            if(accepted)
            {
               SCausalZone z;
               z.type          = isHigh ? ZONE_SUPPLY : ZONE_DEMAND;
               z.topPrice      = isHigh ? swPrice : (swPrice + atr * 0.5);
               z.bottomPrice   = isHigh ? (swPrice - atr * 0.5) : swPrice;
               z.strengthScore = 65;
               z.mitigated     = false;
               zoneCount++;
               ArrayResize(zones, zoneCount);
               zones[zoneCount - 1] = z;
            }
         }
      }

      // 2. Detect Causal 3-Candle FVG & Order Block completed on bar i
      if(i >= 3)
      {
         bool bullFvg = (trigChron[i].low > trigChron[i - 2].high) && ((trigChron[i].low - trigChron[i - 2].high) >= (0.35 * atr));
         bool bearFvg = (trigChron[i].high < trigChron[i - 2].low) && ((trigChron[i - 2].low - trigChron[i].high) >= (0.35 * atr));

         if(bullFvg || bearFvg)
         {
            SCausalFVG f;
            f.isBullish   = bullFvg;
            f.topPrice    = bullFvg ? trigChron[i].low : trigChron[i - 2].low;
            f.bottomPrice = bullFvg ? trigChron[i - 2].high : trigChron[i].high;
            f.midPrice    = (f.topPrice + f.bottomPrice) * 0.5;
            f.mitigated   = false;
            fvgCount++;
            ArrayResize(fvgs, fvgCount);
            fvgs[fvgCount - 1] = f;

            double impBody = bullFvg ? (trigChron[i - 1].close - trigChron[i - 1].open)
                                     : (trigChron[i - 1].open  - trigChron[i - 1].close);
            if(impBody >= (0.8 * atr))
            {
               int obIdx = i - 2;
               if(bullFvg && trigChron[obIdx].close >= trigChron[obIdx].open && obIdx > 0) obIdx--;
               if(!bullFvg && trigChron[obIdx].close <= trigChron[obIdx].open && obIdx > 0) obIdx--;

               SCausalOB ob;
               ob.isBullish = bullFvg;
               ob.highPrice = trigChron[obIdx].high;
               ob.lowPrice  = trigChron[obIdx].low;
               ob.midPrice  = (ob.highPrice + ob.lowPrice) * 0.5;
               ob.mitigated = false;
               obCount++;
               ArrayResize(obs, obCount);
               obs[obCount - 1] = ob;
            }
         }
      }

      // 3. Update Mitigation on bar i Close
      for(int z = 0; z < zoneCount; z++)
      {
         if(zones[z].mitigated) continue;
         if((zones[z].type == ZONE_DEMAND && trigChron[i].close < zones[z].bottomPrice) ||
            (zones[z].type == ZONE_SUPPLY && trigChron[i].close > zones[z].topPrice))
            zones[z].mitigated = true;
      }
      for(int o = 0; o < obCount; o++)
      {
         if(obs[o].mitigated) continue;
         if((obs[o].isBullish && trigChron[i].close < obs[o].lowPrice) ||
            (!obs[o].isBullish && trigChron[i].close > obs[o].highPrice))
            obs[o].mitigated = true;
      }
      for(int f = 0; f < fvgCount; f++)
      {
         if(fvgs[f].mitigated) continue;
         if((fvgs[f].isBullish && trigChron[i].low <= fvgs[f].bottomPrice) ||
            (!fvgs[f].isBullish && trigChron[i].high >= fvgs[f].topPrice))
            fvgs[f].mitigated = true;
      }

      if(i < startExportIdx)
         continue;

      // 4. Extract Point-in-Time Features for Bar i
      double closeP = trigChron[i].close;

      // Nearest active OB distance in ATR
      double minObDistAtr = 99.0;
      for(int o = 0; o < obCount; o++)
      {
         if(obs[o].mitigated) continue;
         double d = MathAbs(closeP - obs[o].midPrice) / atr;
         if(d < minObDistAtr) minObDistAtr = d;
      }

      // Nearest active FVG & Inside FVG check
      double minFvgDistAtr = 99.0;
      int inFvg = 0;
      for(int f = 0; f < fvgCount; f++)
      {
         if(fvgs[f].mitigated) continue;
         if(closeP >= fvgs[f].bottomPrice && closeP <= fvgs[f].topPrice)
            inFvg = 1;
         double d = MathAbs(closeP - fvgs[f].midPrice) / atr;
         if(d < minFvgDistAtr) minFvgDistAtr = d;
      }

      // Active Zone Strength Score (0-100) for zone containing or within 1 ATR of closeP
      int activeZoneScore = 0;
      for(int z = zoneCount - 1; z >= 0; z--)
      {
         if(zones[z].mitigated) continue;
         if(closeP >= (zones[z].bottomPrice - atr) && closeP <= (zones[z].topPrice + atr))
         {
            activeZoneScore = zones[z].strengthScore;
            break;
         }
      }

      // Sweep Forming (0 or 1)
      int isSweepForming = 0;
      double latestHighP = 0.0, latestLowP = 0.0;
      int latestHighIdx = -1, latestLowIdx = -1;
      for(int s = trigSwCount - 1; s >= 0 && (latestHighIdx < 0 || latestLowIdx < 0); s--)
      {
         if(trigSwings[s].type == SWING_HIGH && latestHighIdx < 0)
         {
            latestHighP   = trigSwings[s].price;
            latestHighIdx = trigSwings[s].barPos;
         }
         if(trigSwings[s].type == SWING_LOW && latestLowIdx < 0)
         {
            latestLowP   = trigSwings[s].price;
            latestLowIdx = trigSwings[s].barPos;
         }
      }
      int sweepDir = 0;
      if(latestHighIdx >= 0 && latestHighIdx != lastSweepHighIdx &&
         trigChron[i].high > latestHighP && trigChron[i].close < latestHighP && trigChron[i].open < latestHighP)
      {
         isSweepForming   = 1;
         sweepDir         = -1;
         lastSweepHighIdx = latestHighIdx;
      }
      else if(latestLowIdx >= 0 && latestLowIdx != lastSweepLowIdx &&
              trigChron[i].low < latestLowP && trigChron[i].close > latestLowP && trigChron[i].open > latestLowP)
      {
         isSweepForming  = 1;
         sweepDir        = 1;
         lastSweepLowIdx = latestLowIdx;
      }

      // Trigger Bias (-1, 0, 1)
      int trigBias = 0;
      if(trigSwCount >= 4)
      {
         double h0 = 0.0, h1 = 0.0, l0 = 0.0, l1 = 0.0;
         int hs = 0, ls = 0;
         for(int s = trigSwCount - 1; s >= 0 && (hs < 2 || ls < 2); s--)
         {
            if(trigSwings[s].type == SWING_HIGH && hs < 2) { if(hs == 0) h0 = trigSwings[s].price; else h1 = trigSwings[s].price; hs++; }
            if(trigSwings[s].type == SWING_LOW  && ls < 2) { if(ls == 0) l0 = trigSwings[s].price; else l1 = trigSwings[s].price; ls++; }
         }
         if(hs == 2 && ls == 2)
         {
            if(h0 > h1 + epsilon && l0 > l1 + epsilon) trigBias = 1;
            else if(h0 <= h1 + epsilon && l0 <= l1 + epsilon) trigBias = -1;
         }
      }

      // Causal HTF Bias (-1, 0, 1) - recompute only when new HTF bar closes
      while((htfCursor + 1) < htfCopied && htfChron[htfCursor + 1].time <= trigChron[i].time)
         htfCursor++;

      if(htfCursor != prevHtfCursor)
      {
         cachedHtfBias = ComputeCausalHTFBias(htfChron, htfAtrChron, htfCopied, trigChron[i].time,
                                              InpSwingLeftBars, InpSwingRightBars, InpMinBarsBetweenSwings,
                                              InpATRMultiplier, epsilon);
         prevHtfCursor = htfCursor;
      }
      int htfBias = cachedHtfBias;

      // Candle anatomy ratios
      double range = trigChron[i].high - trigChron[i].low;
      double bodyRatio = MathAbs(trigChron[i].close - trigChron[i].open) / atr;
      double upperWick = (range > 0.0) ? (trigChron[i].high - MathMax(trigChron[i].open, trigChron[i].close)) / range : 0.0;
      double lowerWick = (range > 0.0) ? (MathMin(trigChron[i].open, trigChron[i].close) - trigChron[i].low)  / range : 0.0;

      // Setup Direction (-1, 0, 1) & Conservative Forward 2R Outcome Label
      int setupDir = 0;
      if(htfBias == 1 && (trigBias == 1 || sweepDir == 1 || inFvg == 1))
         setupDir = 1;
      else if(htfBias == -1 && (trigBias == -1 || sweepDir == -1 || inFvg == 1))
         setupDir = -1;

      int targetWin = 0;
      if(setupDir != 0)
      {
         double entryP = trigChron[i + 1].open;
         double slDist = MathMax(atr * 1.25, point * 10.0);
         double slP    = (setupDir == 1) ? (entryP - slDist) : (entryP + slDist);
         double tpP    = (setupDir == 1) ? (entryP + slDist * InpLabelRiskReward) : (entryP - slDist * InpLabelRiskReward);

         for(int fwd = i + 1; fwd <= i + InpForwardLookahead; fwd++)
         {
            bool hitSL = (setupDir == 1) ? (trigChron[fwd].low  <= slP) : (trigChron[fwd].high >= slP);
            bool hitTP = (setupDir == 1) ? (trigChron[fwd].high >= tpP) : (trigChron[fwd].low  <= tpP);
            if(hitSL)
            {
               targetWin = 0; // Conservative: SL wins ties within same bar
               break;
            }
            if(hitTP)
            {
               targetWin = 1;
               break;
            }
         }
      }

      FileWrite(handle,
                TimeToString(trigChron[i].time, TIME_DATE | TIME_MINUTES),
                (long)trigChron[i].time,
                DoubleToString(trigChron[i].open, _Digits),
                DoubleToString(trigChron[i].high, _Digits),
                DoubleToString(trigChron[i].low,  _Digits),
                DoubleToString(trigChron[i].close,_Digits),
                (long)trigChron[i].tick_volume,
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
                GetSessionPhaseUTC(trigChron[i].time),
                setupDir,
                targetWin);

      exportedRows++;
   }

   FileClose(handle);
   Print(StringFormat("[IMSF EXPORT] Successfully exported %d rows for %s (%s) -> %s",
                      exportedRows, _Symbol, CUtilities::PeriodToString(trigTF), fileName));
}
//+------------------------------------------------------------------+
