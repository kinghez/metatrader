//+------------------------------------------------------------------+
//|                                              MarketStructure.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_MARKETSTRUCTURE_MQH__
#define __IMSF_MARKETSTRUCTURE_MQH__

#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"
#include "MarketData.mqh"

//+------------------------------------------------------------------+
//| Class CMarketStructure                                           |
//| Classifies confirmed swings into HH, HL, LH, LL and computes     |
//| systemic trend bias and structural reversal events.              |
//+------------------------------------------------------------------+
class CMarketStructure
{
private:
   string               m_symbol;
   ENUM_TIMEFRAMES      m_timeframe;
   double               m_epsilon;
   ENUM_TREND_BIAS      m_currentBias;
   ENUM_TREND_BIAS      m_previousBias;
   ENUM_TREND_BIAS      m_lastDirectionalBias;
   bool                 m_hasBullishReversal;
   bool                 m_hasBearishReversal;
   ENUM_TREND_BIAS      m_lastChochDirection;
   datetime             m_lastChochTime;
   bool                 m_persistBiasOnRange;

public:
   // Default Constructor
   CMarketStructure() :
      m_symbol(_Symbol),
      m_timeframe(PERIOD_CURRENT),
      m_currentBias(BIAS_NEUTRAL),
      m_previousBias(BIAS_NEUTRAL),
      m_lastDirectionalBias(BIAS_NEUTRAL),
      m_hasBullishReversal(false),
      m_hasBearishReversal(false),
      m_lastChochDirection(BIAS_NEUTRAL),
      m_lastChochTime(0),
      m_persistBiasOnRange(true)
   {
      double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      m_epsilon = (point > 0.0) ? (point * 0.5) : 0.00001;
   }

   // Parameterized Constructor
   CMarketStructure(const string symbol, const ENUM_TIMEFRAMES timeframe) :
      m_symbol(symbol),
      m_timeframe(timeframe),
      m_currentBias(BIAS_NEUTRAL),
      m_previousBias(BIAS_NEUTRAL),
      m_lastDirectionalBias(BIAS_NEUTRAL),
      m_hasBullishReversal(false),
      m_hasBearishReversal(false),
      m_lastChochDirection(BIAS_NEUTRAL),
      m_lastChochTime(0),
      m_persistBiasOnRange(true)
   {
      double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      m_epsilon = (point > 0.0) ? (point * 0.5) : 0.00001;
   }

   // Destructor
   ~CMarketStructure()
   {
   }

   // Explicitly binds analyzer to symbol and timeframe and updates price epsilon
   void Init(const string symbol, const ENUM_TIMEFRAMES timeframe)
   {
      if(symbol != "")
         m_symbol = symbol;
      m_timeframe = timeframe;
      double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      m_epsilon = (point > 0.0) ? (point * 0.5) : 0.00001;
   }

   void SetPersistBiasOnRange(const bool enabled) { m_persistBiasOnRange = enabled; }

   //+------------------------------------------------------------------+
   //| Core Analysis: Evaluates all swings in MarketData                |
   //| Classifies HH, HL, LH, LL and sets trend bias (BOS-persistent)   |
   //+------------------------------------------------------------------+
   bool Analyze(CMarketData &marketData)
   {
      int total = marketData.TotalSwings();
      if(total < 2)
      {
         m_currentBias = BIAS_NEUTRAL;
         marketData.SetTrendBias(m_currentBias);
         return false;
      }

      CSwingPoint* prevHigh = NULL;
      CSwingPoint* prevLow  = NULL;

      m_hasBullishReversal = false;
      m_hasBearishReversal = false;

      ENUM_STRUCTURE_TYPE lastHighStruct = STRUCTURE_NONE;
      ENUM_STRUCTURE_TYPE lastLowStruct  = STRUCTURE_NONE;
      ENUM_TREND_BIAS     chronBias      = BIAS_NEUTRAL;

      // Chronological pass through all swings (preserves confirmed BOS across inside LH+HL consolidations)
      for(int i = 0; i < total; i++)
      {
         CSwingPoint* curr = marketData.GetSwing(i);
         if(CheckPointer(curr) == POINTER_INVALID || !curr.IsConfirmed())
            continue;

         if(curr.SwingType() == SWING_HIGH)
         {
            if(prevHigh == NULL)
            {
               lastHighStruct = STRUCTURE_NONE;
               curr.SetStructureType(STRUCTURE_NONE);
            }
            else
            {
               lastHighStruct = (curr.Price() > (prevHigh.Price() + m_epsilon)) ? STRUCTURE_HH : STRUCTURE_LH;
               curr.SetStructureType(lastHighStruct);
            }
            prevHigh = curr;
         }
         else if(curr.SwingType() == SWING_LOW)
         {
            if(prevLow == NULL)
            {
               lastLowStruct = STRUCTURE_NONE;
               curr.SetStructureType(STRUCTURE_NONE);
            }
            else
            {
               lastLowStruct = (curr.Price() > (prevLow.Price() + m_epsilon)) ? STRUCTURE_HL : STRUCTURE_LL;
               curr.SetStructureType(lastLowStruct);
            }
            prevLow = curr;
         }

         if(prevHigh != NULL && prevLow != NULL)
         {
            bool isBullH = (lastHighStruct == STRUCTURE_HH);
            bool isBearH = (lastHighStruct == STRUCTURE_LH);
            bool isBullL = (lastLowStruct  == STRUCTURE_HL);
            bool isBearL = (lastLowStruct  == STRUCTURE_LL);

            if(isBullH && isBullL)
               chronBias = BIAS_BULLISH;
            else if(isBearH && isBearL)
               chronBias = BIAS_BEARISH;
            else if(isBullH && isBearL)
               chronBias = BIAS_NEUTRAL; // Expanding swing breaks both sides -> await 2-step confirmation
            else if(isBearH && isBullL)
            {
               // Inside consolidation (LH + HL): retain verified BOS trend if enabled
               if(!m_persistBiasOnRange)
                  chronBias = BIAS_NEUTRAL;
            }
            else if(isBullH)
               chronBias = BIAS_BULLISH;
            else if(isBearL)
               chronBias = BIAS_BEARISH;
            else if(!m_persistBiasOnRange)
               chronBias = BIAS_NEUTRAL;
         }
      }

      ENUM_TREND_BIAS newBias = chronBias;

      // Detect Structural Shift / CHoCH Reversal Events (supports direct and two-step regime flips)
      CSwingPoint* latestConfirmed = marketData.GetLatestSwing();
      datetime latestSwingTime = (latestConfirmed != NULL) ? latestConfirmed.Time() : 0;

      if(m_lastDirectionalBias == BIAS_BEARISH && newBias == BIAS_BULLISH)
      {
         m_hasBullishReversal = true;
         m_lastChochDirection = BIAS_BULLISH;
         m_lastChochTime      = latestSwingTime;
      }
      else if(m_lastDirectionalBias == BIAS_BULLISH && newBias == BIAS_BEARISH)
      {
         m_hasBearishReversal = true;
         m_lastChochDirection = BIAS_BEARISH;
         m_lastChochTime      = latestSwingTime;
      }

      if(newBias == BIAS_BULLISH || newBias == BIAS_BEARISH)
         m_lastDirectionalBias = newBias;

      m_previousBias = m_currentBias;
      m_currentBias  = newBias;
      marketData.SetTrendBias(m_currentBias);

      return true;
   }

   //+------------------------------------------------------------------+
   //| Status & Query Methods                                           |
   //+------------------------------------------------------------------+
   ENUM_TREND_BIAS CurrentBias() const          { return m_currentBias; }
   ENUM_TREND_BIAS PreviousBias() const         { return m_previousBias; }
   bool IsBullish() const                       { return (m_currentBias == BIAS_BULLISH); }
   bool IsBearish() const                       { return (m_currentBias == BIAS_BEARISH); }
   bool IsNeutral() const                       { return (m_currentBias == BIAS_NEUTRAL); }
   bool HasBullishReversal() const              { return m_hasBullishReversal; }
   bool HasBearishReversal() const              { return m_hasBearishReversal; }
   bool HasConfirmedCHoCH() const               { return (m_hasBullishReversal || m_hasBearishReversal); }
   ENUM_TREND_BIAS LastChochDirection() const   { return m_lastChochDirection; }
   datetime        LastChochTime() const        { return m_lastChochTime; }

   string BiasToString() const
   {
      switch(m_currentBias)
      {
         case BIAS_BULLISH: return "BULLISH";
         case BIAS_BEARISH: return "BEARISH";
         default:           return "NEUTRAL";
      }
   }

   //+------------------------------------------------------------------+
   //| Formats recent structural sequence into a readable string        |
   //+------------------------------------------------------------------+
   string GetSequenceString(const CMarketData &marketData, const int maxItems = 6) const
   {
      string result = "";
      int count = 0;
      int total = marketData.TotalSwings();

      for(int i = total - 1; i >= 0 && count < maxItems; i--)
      {
         CSwingPoint* pt = marketData.GetSwing(i);
         if(CheckPointer(pt) != POINTER_INVALID && pt.IsConfirmed())
         {
            string label = CUtilities::StructureToString(pt.StructureType());
            if(label == "NONE")
               label = pt.IsHigh() ? "H" : "L";

            if(result == "")
               result = label;
            else
               result = label + " -> " + result;
            count++;
         }
      }
      return (result == "") ? "NO_STRUCTURE" : result;
   }
};

#endif // __IMSF_MARKETSTRUCTURE_MQH__

