//+------------------------------------------------------------------+
//|                                                    Utilities.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_UTILITIES_MQH__
#define __IMSF_UTILITIES_MQH__

#include "Types.mqh"

class CUtilities
{
public:
   //+------------------------------------------------------------------+
   //| Detects when a new bar has opened on a given symbol & timeframe  |
   //+------------------------------------------------------------------+
   static bool IsNewBar(const string symbol, const ENUM_TIMEFRAMES timeframe, datetime &lastBarTime)
   {
      datetime currentBarTime = (datetime)SeriesInfoInteger(symbol, timeframe, SERIES_LASTBAR_DATE);
      if(currentBarTime == 0)
      {
         datetime tempTimes[];
         ArraySetAsSeries(tempTimes, true);
         if(CopyTime(symbol, timeframe, 0, 1, tempTimes) > 0)
            currentBarTime = tempTimes[0];
      }

      if(currentBarTime != 0 && currentBarTime != lastBarTime)
      {
         lastBarTime = currentBarTime;
         return true;
      }
      return false;
   }

   //+------------------------------------------------------------------+
   //| Returns accurate pip size accounting for 3/5 digits and metals   |
   //+------------------------------------------------------------------+
   static double GetPipSize(const string symbol)
   {
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      int digits   = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);

      if(digits == 3 || digits == 5)
         return (point * 10.0);
      return point;
   }

   //+------------------------------------------------------------------+
   //| Converts points to pips                                          |
   //+------------------------------------------------------------------+
   static double PointsToPips(const double points, const string symbol)
   {
      double pipSize = GetPipSize(symbol);
      double point   = SymbolInfoDouble(symbol, SYMBOL_POINT);
      if(pipSize <= 0.0 || point <= 0.0)
         return 0.0;
      return (points * point) / pipSize;
   }

   //+------------------------------------------------------------------+
   //| Converts pips to points                                          |
   //+------------------------------------------------------------------+
   static double PipsToPoints(const double pips, const string symbol)
   {
      double pipSize = GetPipSize(symbol);
      double point   = SymbolInfoDouble(symbol, SYMBOL_POINT);
      if(point <= 0.0)
         return 0.0;
      return (pips * pipSize) / point;
   }

   //+------------------------------------------------------------------+
   //| Converts absolute price difference into pips                     |
   //+------------------------------------------------------------------+
   static double PriceToPips(const double priceDiff, const string symbol)
   {
      double pipSize = GetPipSize(symbol);
      if(pipSize <= 0.0)
         return 0.0;
      return MathAbs(priceDiff) / pipSize;
   }

   //+------------------------------------------------------------------+
   //| Normalized double equality comparison                            |
   //+------------------------------------------------------------------+
   static bool PriceEquals(const double price1, const double price2, const string symbol)
   {
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      return (MathAbs(price1 - price2) < (point * 0.5));
   }

   //+------------------------------------------------------------------+
   //| Calculates ATR for any symbol, timeframe and shift               |
   //+------------------------------------------------------------------+
   static double CalculateATR(const string symbol, const ENUM_TIMEFRAMES timeframe, const int period, const int shift = 0)
   {
      int handle = iATR(symbol, timeframe, period);
      if(handle == INVALID_HANDLE)
         return 0.0;

      double atrValues[];
      ArraySetAsSeries(atrValues, true);
      double result = 0.0;
      if(BarsCalculated(handle) > shift && CopyBuffer(handle, 0, shift, 1, atrValues) > 0)
      {
         if(atrValues[0] > 0.0 && atrValues[0] != EMPTY_VALUE && MathIsValidNumber(atrValues[0]))
            result = atrValues[0];
      }

      IndicatorRelease(handle);
      return result;
   }

   //+------------------------------------------------------------------+
   //| Computes fallback ATR directly from a series-indexed rates array |
   //+------------------------------------------------------------------+
   static double CalculateATRFromRates(const MqlRates &rates[], const int copied, const int period = 14)
   {
      if(copied < 3 || period <= 0)
         return 0.0;

      int maxBar = MathMin(period, copied - 2);
      double trSum = 0.0;
      int samples = 0;

      for(int i = 1; i <= maxBar; i++)
      {
         double hl = rates[i].high - rates[i].low;
         double hc = MathAbs(rates[i].high - rates[i + 1].close);
         double lc = MathAbs(rates[i].low  - rates[i + 1].close);
         trSum += MathMax(hl, MathMax(hc, lc));
         samples++;
      }

      return (samples > 0) ? (trSum / samples) : 0.0;
   }

   //+------------------------------------------------------------------+
   //| Returns decimal precision derived from broker volume step        |
   //+------------------------------------------------------------------+
   static int VolumeDigits(const double stepLot)
   {
      if(stepLot <= 0.0 || stepLot >= 1.0)
         return 0;

      int digits = 0;
      double scaled = stepLot;
      while(digits < 8 && MathAbs(scaled - MathRound(scaled)) > 1e-7)
      {
         scaled *= 10.0;
         digits++;
      }
      return digits;
   }

   //+------------------------------------------------------------------+
   //| Reads ATR from a persistent handle with MqlRates TR fallback     |
   //+------------------------------------------------------------------+
   static double ReadATRFromHandle(const int handle, const MqlRates &rates[], const int copied, const int period = 14)
   {
      if(handle != INVALID_HANDLE && BarsCalculated(handle) > 1)
      {
         double atrBuf[];
         ArraySetAsSeries(atrBuf, true);
         if(CopyBuffer(handle, 0, 1, 1, atrBuf) > 0 &&
            atrBuf[0] > 0.0 && atrBuf[0] != EMPTY_VALUE && MathIsValidNumber(atrBuf[0]))
         {
            return atrBuf[0];
         }
      }
      return CalculateATRFromRates(rates, copied, period);
   }

   //+------------------------------------------------------------------+
   //| Fills series-indexed per-bar historical ATR array (O(N) fallback)|
   //+------------------------------------------------------------------+
   static void FillATRSeries(const int handle,
                             const MqlRates &rates[],
                             const int copied,
                             const int period,
                             double &outAtr[])
   {
      if(copied <= 0)
      {
         ArrayResize(outAtr, 0);
         return;
      }

      ArrayResize(outAtr, copied);
      ArraySetAsSeries(outAtr, true);
      ArrayInitialize(outAtr, 0.0);

      int effectivePeriod = MathMax(1, period);

      if(handle != INVALID_HANDLE)
      {
         int calcBars = BarsCalculated(handle);
         int toCopy = MathMin(copied, calcBars);
         if(toCopy > 0)
         {
            double buf[];
            ArraySetAsSeries(buf, true);
            int got = CopyBuffer(handle, 0, 0, toCopy, buf);
            for(int i = 0; i < got && i < copied; i++)
            {
               if(buf[i] > 0.0 && buf[i] != EMPTY_VALUE && MathIsValidNumber(buf[i]))
                  outAtr[i] = buf[i];
            }
         }
      }

      // Causal O(N) True Range SMA fallback for any missing/invalid historical bars
      double tr[];
      ArrayResize(tr, copied);
      ArraySetAsSeries(tr, true);

      double rollingSum = 0.0;
      for(int i = copied - 1; i >= 0; i--)
      {
         double hl = rates[i].high - rates[i].low;
         double barTr = hl;
         if(i < copied - 1)
         {
            double prevClose = rates[i + 1].close;
            double hc = MathAbs(rates[i].high - prevClose);
            double lc = MathAbs(rates[i].low  - prevClose);
            barTr = MathMax(hl, MathMax(hc, lc));
         }
         tr[i] = barTr;
         rollingSum += barTr;

         int countFromOldest = copied - i;
         if(countFromOldest > effectivePeriod)
            rollingSum -= tr[i + effectivePeriod];

         if(outAtr[i] <= 0.0)
         {
            int denom = MathMin(effectivePeriod, countFromOldest);
            outAtr[i] = (denom > 0) ? (rollingSum / denom) : barTr;
         }
      }
   }

   //+------------------------------------------------------------------+
   //| Creates unique, deterministic object name                        |
   //+------------------------------------------------------------------+
   static string CreateObjectName(const string prefix, const string tag, const datetime time, const double price)
   {
      return StringFormat("%s%s_%I64d_%.5f", prefix, tag, (long)time, price);
   }

   //+------------------------------------------------------------------+
   //| Converts Structure enum to string                                |
   //+------------------------------------------------------------------+
   static string StructureToString(const ENUM_STRUCTURE_TYPE type)
   {
      switch(type)
      {
         case STRUCTURE_HH: return "HH";
         case STRUCTURE_HL: return "HL";
         case STRUCTURE_LH: return "LH";
         case STRUCTURE_LL: return "LL";
         default:           return "NONE";
      }
   }

   //+------------------------------------------------------------------+
   //| Converts Swing type enum to string                               |
   //+------------------------------------------------------------------+
   static string SwingToString(const ENUM_SWING_TYPE type)
   {
      switch(type)
      {
         case SWING_HIGH: return "HIGH";
         case SWING_LOW:  return "LOW";
         default:         return "NONE";
      }
   }

   //+------------------------------------------------------------------+
   //| Converts Trend Bias enum to string                               |
   //+------------------------------------------------------------------+
   static string BiasToString(const ENUM_TREND_BIAS bias)
   {
      switch(bias)
      {
         case BIAS_BULLISH: return "BULLISH";
         case BIAS_BEARISH: return "BEARISH";
         default:           return "NEUTRAL";
      }
   }

   //+------------------------------------------------------------------+
   //| Converts Timeframe enum to compact string                        |
   //+------------------------------------------------------------------+
   static string PeriodToString(const ENUM_TIMEFRAMES tf)
   {
      switch(tf)
      {
         case PERIOD_M1:  return "M1";
         case PERIOD_M5:  return "M5";
         case PERIOD_M15: return "M15";
         case PERIOD_M30: return "M30";
         case PERIOD_H1:  return "H1";
         case PERIOD_H4:  return "H4";
         case PERIOD_D1:  return "D1";
         case PERIOD_W1:  return "W1";
         case PERIOD_MN1: return "MN1";
         default:         return EnumToString(tf);
      }
   }

   //+------------------------------------------------------------------+
   //| Detects 24/7 synthetic index symbols (Deriv Volatility/DEX/Jump) |
   //+------------------------------------------------------------------+
   static bool IsSynthetic24x7Symbol(const string symbol)
   {
      string u = symbol;
      StringTrimLeft(u);
      StringTrimRight(u);
      StringToUpper(u);
      if(u == "")
         return false;

      // Trailing-space prefixes prevent false positives on words like "INDEX" containing "DEX"
      if(StringFind(u, "VOLATILITY") >= 0 ||
         StringFind(u, "DEX ") == 0 || StringFind(u, " DEX ") >= 0 ||
         StringFind(u, "JUMP ") == 0 || StringFind(u, " JUMP ") >= 0 ||
         StringFind(u, "STEP ") == 0 || StringFind(u, " STEP ") >= 0 ||
         StringFind(u, "RANGE BREAK") >= 0 ||
         StringFind(u, "DRIFT SWITCH") >= 0 ||
         StringFind(u, "BOOM ") == 0 || StringFind(u, " BOOM ") >= 0 ||
         StringFind(u, "CRASH ") == 0 || StringFind(u, " CRASH ") >= 0 ||
         StringFind(u, "R_") == 0 || StringFind(u, "1HZ") == 0)
      {
         return true;
      }

      return false;
   }
};

#endif // __IMSF_UTILITIES_MQH__

