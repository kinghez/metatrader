//+------------------------------------------------------------------+
//|                                                 SpreadFilter.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_SPREADFILTER_MQH__
#define __IMSF_SPREADFILTER_MQH__

#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"

//+------------------------------------------------------------------+
//| Class CSpreadFilter                                              |
//| Enforces protection against spread spikes, daily bank rollover   |
//| illiquidity windows (23:45-00:30 server), and Friday night closes|
//+------------------------------------------------------------------+
class CSpreadFilter
{
private:
   double               m_maxSpreadPips;
   bool                 m_useRolloverFilter;
   int                  m_rolloverStartHour;
   int                  m_rolloverStartMin;
   int                  m_rolloverEndHour;
   int                  m_rolloverEndMin;
   bool                 m_closeOnFridayNight;
   int                  m_fridayCloseHour;
   int                  m_sundayOpenHour;
   bool                 m_useGmtTime;
   bool                 m_bypassScheduleOnSynthetics;

   bool ShouldBypassSchedule(const string symbol) const
   {
      return (m_bypassScheduleOnSynthetics && symbol != "" && CUtilities::IsSynthetic24x7Symbol(symbol));
   }

public:
   // Default Constructor
   CSpreadFilter() :
      m_maxSpreadPips(InpMaxSpreadPips),
      m_useRolloverFilter(InpRolloverFilter),
      m_rolloverStartHour(23),
      m_rolloverStartMin(45),
      m_rolloverEndHour(0),
      m_rolloverEndMin(30),
      m_closeOnFridayNight(true),
      m_fridayCloseHour(18),
      m_sundayOpenHour(23),
      m_useGmtTime(false),
      m_bypassScheduleOnSynthetics(true)
   {
   }

   // Parameterized Constructor
   CSpreadFilter(const double maxSpreadPips,
                 const bool useRollover,
                 const int startHour = 23,
                 const int startMin = 45,
                 const int endHour = 0,
                 const int endMin = 30) :
      m_maxSpreadPips(maxSpreadPips),
      m_useRolloverFilter(useRollover),
      m_rolloverStartHour(startHour),
      m_rolloverStartMin(startMin),
      m_rolloverEndHour(endHour),
      m_rolloverEndMin(endMin),
      m_closeOnFridayNight(true),
      m_fridayCloseHour(18),
      m_sundayOpenHour(23),
      m_useGmtTime(false),
      m_bypassScheduleOnSynthetics(true)
   {
   }

   ~CSpreadFilter()
   {
   }

   void SetMaxSpreadPips(const double pips)             { m_maxSpreadPips = pips; }
   void SetRolloverFilter(const bool enabled)           { m_useRolloverFilter = enabled; }
   void SetUseGMT(const bool useGmt)                    { m_useGmtTime = useGmt; }
   void SetBypassScheduleOnSynthetics(const bool bypass){ m_bypassScheduleOnSynthetics = bypass; }
   bool IsBypassScheduleOnSynthetics() const            { return m_bypassScheduleOnSynthetics; }
   void SetWeekendGuard(const bool enabled, const int fridayCloseHour = 18, const int sundayOpenHour = 23)
   {
      m_closeOnFridayNight = enabled;
      m_fridayCloseHour    = fridayCloseHour;
      m_sundayOpenHour     = sundayOpenHour;
   }
   void SetRolloverWindow(const int startHour, const int startMin, const int endHour, const int endMin)
   {
      m_rolloverStartHour = startHour;
      m_rolloverStartMin  = startMin;
      m_rolloverEndHour   = endHour;
      m_rolloverEndMin    = endMin;
   }

   // Check if current spread exceeds maximum allowable threshold (fixed pips or ATR-scaled)
   bool IsSpreadAcceptable(const string symbol, const double atr = 0.0, const double maxSpreadAtrRatio = 0.0) const
   {
      long spreadPoints = SymbolInfoInteger(symbol, SYMBOL_SPREAD);
      double currentSpreadPips = CUtilities::PointsToPips((double)spreadPoints, symbol);
      if(currentSpreadPips <= m_maxSpreadPips)
         return true;

      if(maxSpreadAtrRatio > 0.0 && atr > 0.0)
      {
         double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
         double spreadPrice = (double)spreadPoints * point;
         if(spreadPrice <= (atr * maxSpreadAtrRatio))
            return true;
      }

      return false;
   }

   bool IsSpreadPermissible(const string symbol) const
   {
      return IsSpreadAcceptable(symbol);
   }

   bool IsRolloverWindow(const string symbol = "") const
   {
      return IsInRolloverWindow(symbol);
   }

   double GetCurrentSpreadPips(const string symbol) const
   {
      long spreadPoints = SymbolInfoInteger(symbol, SYMBOL_SPREAD);
      return CUtilities::PointsToPips((double)spreadPoints, symbol);
   }

   // Deterministic rollover check at explicit timestamp (respects 24/7 synthetic bypass)
   bool IsInRolloverWindowAt(const datetime nowTime, const string symbol = "") const
   {
      if(!m_useRolloverFilter || ShouldBypassSchedule(symbol))
         return false;

      MqlDateTime dt;
      TimeToStruct(nowTime, dt);
      int currentMinutes = dt.hour * 60 + dt.min;
      int startMinutes   = m_rolloverStartHour * 60 + m_rolloverStartMin;
      int endMinutes     = m_rolloverEndHour * 60 + m_rolloverEndMin;

      // Rollover window crossing midnight
      if(startMinutes > endMinutes)
      {
         if(currentMinutes >= startMinutes || currentMinutes <= endMinutes)
            return true;
      }
      else
      {
         if(currentMinutes >= startMinutes && currentMinutes <= endMinutes)
            return true;
      }

      return false;
   }

   // Check if currently inside the daily bank rollover blackout window (23:45 - 00:30)
   bool IsInRolloverWindow(const string symbol = "") const
   {
      return IsInRolloverWindowAt(m_useGmtTime ? TimeGMT() : TimeCurrent(), symbol);
   }

   // Deterministic weekend close check at explicit timestamp
   bool IsWeekendCloseWindowAt(const datetime nowTime, const string symbol = "") const
   {
      if(!m_closeOnFridayNight || ShouldBypassSchedule(symbol))
         return false;

      MqlDateTime dt;
      TimeToStruct(nowTime, dt);
      // 5 = Friday late session, 0 = Sunday thin liquidity open
      if(dt.day_of_week == 5 && dt.hour >= m_fridayCloseHour)
         return true;
      if(dt.day_of_week == 0 && dt.hour < m_sundayOpenHour)
         return true;

      return false;
   }

   // Check if approaching Friday market close or initial Sunday open rollover
   bool IsWeekendCloseWindow(const string symbol = "") const
   {
      return IsWeekendCloseWindowAt(m_useGmtTime ? TimeGMT() : TimeCurrent(), symbol);
   }

   // Deterministic weekend flatten check at explicit timestamp
   bool IsWeekendFlattenWindowAt(const datetime nowTime, const string symbol = "") const
   {
      if(!m_closeOnFridayNight || ShouldBypassSchedule(symbol))
         return false;

      MqlDateTime dt;
      TimeToStruct(nowTime, dt);
      return (dt.day_of_week == 5 && (dt.hour > 20 || (dt.hour == 20 && dt.min >= 45)));
   }

   // True when open trades should be flattened ahead of the weekend gap
   bool IsWeekendFlattenWindow(const string symbol = "") const
   {
      return IsWeekendFlattenWindowAt(m_useGmtTime ? TimeGMT() : TimeCurrent(), symbol);
   }

   // Combined execution safety evaluator
   bool IsExecutionSafe(const string symbol, const double atr = 0.0, const double maxSpreadAtrRatio = 0.0) const
   {
      if(!IsSpreadAcceptable(symbol, atr, maxSpreadAtrRatio))
         return false;

      if(IsInRolloverWindow(symbol))
         return false;

      if(IsWeekendCloseWindow(symbol))
         return false;

      return true;
   }
};

#endif // __IMSF_SPREADFILTER_MQH__
