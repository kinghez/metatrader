//+------------------------------------------------------------------+
//|                                                   NewsFilter.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_NEWSFILTER_MQH__
#define __IMSF_NEWSFILTER_MQH__

#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"

//+------------------------------------------------------------------+
//| Class CNewsFilter                                                |
//| Interfaces with MT5 native Economic Calendar to halt trading     |
//| before and after high-impact macroeconomic events (CPI, NFP, etc)|
//+------------------------------------------------------------------+
class CNewsFilter
{
private:
   bool                 m_enabled;
   int                  m_pauseBeforeMinutes;
   int                  m_pauseAfterMinutes;
   bool                 m_highImpactOnly;
   bool                 m_bypassOnSynthetics;

   void ResolveCurrencies(const string symbol, string &outBase, string &outQuote) const
   {
      ResolveSymbolCurrencies(symbol, outBase, outQuote);
   }

public:
   static void ResolveSymbolCurrencies(const string symbol, string &outBase, string &outQuote)
   {
      if(CUtilities::IsSynthetic24x7Symbol(symbol))
      {
         outBase  = "";
         outQuote = "";
         return;
      }

      outBase  = SymbolInfoString(symbol, SYMBOL_CURRENCY_BASE);
      outQuote = SymbolInfoString(symbol, SYMBOL_CURRENCY_PROFIT);

      string symUpper = symbol;
      StringToUpper(symUpper);

      if(outBase == "" && StringLen(symUpper) >= 6)
         outBase = StringSubstr(symUpper, 0, 3);
      if(outQuote == "" && StringLen(symUpper) >= 6)
         outQuote = StringSubstr(symUpper, 3, 3);

      // Map precious metals and major US/EU/UK/JP equity indices to macro calendar currencies
      if(outBase == "XAU" || outBase == "XAG" || outBase == "XPT" || outBase == "XPD" ||
         StringFind(symUpper, "GOLD") >= 0 || StringFind(symUpper, "SILVER") >= 0)
      {
         outBase = "USD";
      }
      if(StringFind(symUpper, "US30") >= 0 || StringFind(symUpper, "US500") >= 0 ||
         StringFind(symUpper, "US100") >= 0 || StringFind(symUpper, "USTEC") >= 0 ||
         StringFind(symUpper, "US TECH") >= 0 || StringFind(symUpper, "US SP") >= 0 ||
         StringFind(symUpper, "US MID") >= 0 || StringFind(symUpper, "US SMALL") >= 0 ||
         StringFind(symUpper, "WALL STREET") >= 0 || StringFind(symUpper, "NAS100") >= 0 ||
         StringFind(symUpper, "NASDAQ") >= 0 || StringFind(symUpper, "SPX") >= 0)
      {
         outBase  = "USD";
         outQuote = "USD";
      }
      else if(StringFind(symUpper, "GERMANY") >= 0 || StringFind(symUpper, "DE40") >= 0 ||
              StringFind(symUpper, "GER40") >= 0 || StringFind(symUpper, "EUROPE 50") >= 0 ||
              StringFind(symUpper, "FRANCE 40") >= 0)
      {
         outBase  = "EUR";
         outQuote = "EUR";
      }
      else if(StringFind(symUpper, "UK 100") >= 0 || StringFind(symUpper, "UK100") >= 0)
      {
         outBase  = "GBP";
         outQuote = "GBP";
      }
      else if(StringFind(symUpper, "JAPAN 225") >= 0 || StringFind(symUpper, "JP225") >= 0)
      {
         outBase  = "JPY";
         outQuote = "JPY";
      }
   }

private:

   bool IsRelevantCurrency(const string countryCurrency, const string baseCurr, const string quoteCurr) const
   {
      if(countryCurrency == "")
         return false;
      return (countryCurrency == baseCurr || countryCurrency == quoteCurr);
   }

public:
   // Default Constructor
   CNewsFilter() :
      m_enabled(true),
      m_pauseBeforeMinutes(30),
      m_pauseAfterMinutes(30),
      m_highImpactOnly(true),
      m_bypassOnSynthetics(true)
   {
   }

   // Parameterized Constructor
   CNewsFilter(const bool enabled,
               const int beforeMins = 30,
               const int afterMins = 30,
               const bool highImpactOnly = true) :
      m_enabled(enabled),
      m_pauseBeforeMinutes(beforeMins),
      m_pauseAfterMinutes(afterMins),
      m_highImpactOnly(highImpactOnly),
      m_bypassOnSynthetics(true)
   {
   }

   ~CNewsFilter()
   {
   }

   void SetEnabled(const bool enabled)             { m_enabled = enabled; }
   bool IsEnabled() const                          { return m_enabled; }
   void SetBypassOnSynthetics(const bool bypass)   { m_bypassOnSynthetics = bypass; }
   bool IsBypassOnSynthetics() const               { return m_bypassOnSynthetics; }
   void SetPauseWindow(const int before, const int after)
   {
      m_pauseBeforeMinutes = before;
      m_pauseAfterMinutes  = after;
   }

   // Detects if current time is within high-impact news blackout window
   bool IsNewsBlackoutActive(const string symbol)
   {
      if(!m_enabled)
         return false;
      if(m_bypassOnSynthetics && CUtilities::IsSynthetic24x7Symbol(symbol))
         return false;

      datetime now = TimeCurrent();
      datetime fromTime = now - (m_pauseAfterMinutes * 60);
      datetime toTime   = now + (m_pauseBeforeMinutes * 60);

      string baseCurr  = "";
      string quoteCurr = "";
      ResolveCurrencies(symbol, baseCurr, quoteCurr);

      MqlCalendarValue values[];
      int count = CalendarValueHistory(values, fromTime, toTime);

      if(count > 0)
      {
         for(int i = 0; i < count; i++)
         {
            MqlCalendarEvent event;
            if(CalendarEventById(values[i].event_id, event))
            {
               MqlCalendarCountry country;
               if(CalendarCountryById(event.country_id, country))
               {
                  if(IsRelevantCurrency(country.currency, baseCurr, quoteCurr))
                  {
                     if(!m_highImpactOnly || event.importance >= CALENDAR_IMPORTANCE_HIGH)
                     {
                        return true; // Blackout active
                     }
                  }
               }
            }
         }
      }

      return false;
   }

   bool IsNewsClear(const string symbol)
   {
      return !IsNewsBlackoutActive(symbol);
   }

   // Diagnostic: Queries if any major event is coming up in next lookahead window
   bool GetUpcomingMajorEvent(const string symbol, string &outEventName, datetime &outEventTime)
   {
      if(m_bypassOnSynthetics && CUtilities::IsSynthetic24x7Symbol(symbol))
         return false;

      datetime now = TimeCurrent();
      datetime toTime = now + (m_pauseBeforeMinutes * 60);

      string baseCurr  = "";
      string quoteCurr = "";
      ResolveCurrencies(symbol, baseCurr, quoteCurr);

      MqlCalendarValue values[];
      int count = CalendarValueHistory(values, now, toTime);

      if(count > 0)
      {
         for(int i = 0; i < count; i++)
         {
            MqlCalendarEvent event;
            if(CalendarEventById(values[i].event_id, event))
            {
               MqlCalendarCountry country;
               if(CalendarCountryById(event.country_id, country) &&
                  IsRelevantCurrency(country.currency, baseCurr, quoteCurr) &&
                  event.importance >= CALENDAR_IMPORTANCE_HIGH)
               {
                  outEventName = event.name;
                  outEventTime = values[i].time;
                  return true;
               }
            }
         }
      }
      return false;
   }
};

#endif // __IMSF_NEWSFILTER_MQH__
