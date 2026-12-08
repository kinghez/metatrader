//+------------------------------------------------------------------+
//|                                                  RiskManager.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_RISKMANAGER_MQH__
#define __IMSF_RISKMANAGER_MQH__

#include <Trade\Trade.mqh>
#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"

//+------------------------------------------------------------------+
//| Class CRiskManager                                               |
//| Hardened institutional risk management: dynamic lot sizing,      |
//| daily drawdown circuit breaker, Break-Even & Trailing Stop engine|
//| and emergency position liquidation.                              |
//+------------------------------------------------------------------+
class CRiskManager
{
private:
   double               m_startingDailyBalance;
   datetime             m_currentDay;
   bool                 m_dailyLocked;
   ulong                m_persistenceMagic;
   bool                 m_usePersistence;

   string BuildVarName(const string suffix) const
   {
      return StringFormat("IMSF_RM_%I64u_%s", m_persistenceMagic, suffix);
   }

   void PersistDailyState()
   {
      if(!m_usePersistence)
         return;
      GlobalVariableSet(BuildVarName("DAY"),  (double)m_currentDay);
      GlobalVariableSet(BuildVarName("BAL"),  m_startingDailyBalance);
      GlobalVariableSet(BuildVarName("LOCK"), m_dailyLocked ? 1.0 : 0.0);
   }

   void CheckAndResetDailyBaseline()
   {
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      dt.hour = 0;
      dt.min  = 0;
      dt.sec  = 0;
      datetime today = StructToTime(dt);

      if(today != m_currentDay)
      {
         m_currentDay           = today;
         m_startingDailyBalance = AccountInfoDouble(ACCOUNT_BALANCE);
         m_dailyLocked          = false;
         PersistDailyState();
      }
   }

public:
   CRiskManager() :
      m_startingDailyBalance(0.0),
      m_currentDay(0),
      m_dailyLocked(false),
      m_persistenceMagic(0),
      m_usePersistence(false)
   {
      m_startingDailyBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   }

   ~CRiskManager()
   {
   }

   // Restores or initializes persistent daily baseline & circuit-breaker lock across restarts
   void InitPersistence(const ulong magicNumber)
   {
      m_persistenceMagic = magicNumber;
      m_usePersistence   = true;

      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      dt.hour = 0;
      dt.min  = 0;
      dt.sec  = 0;
      datetime today = StructToTime(dt);

      string dayVar  = BuildVarName("DAY");
      string balVar  = BuildVarName("BAL");
      string lockVar = BuildVarName("LOCK");

      if(GlobalVariableCheck(dayVar) && (datetime)GlobalVariableGet(dayVar) == today)
      {
         m_currentDay = today;
         if(GlobalVariableCheck(balVar) && GlobalVariableGet(balVar) > 0.0)
            m_startingDailyBalance = GlobalVariableGet(balVar);
         if(GlobalVariableCheck(lockVar))
            m_dailyLocked = (GlobalVariableGet(lockVar) > 0.5);
      }
      else
      {
         m_currentDay           = today;
         m_startingDailyBalance = AccountInfoDouble(ACCOUNT_BALANCE);
         m_dailyLocked          = false;
         PersistDailyState();
      }
   }

   bool IsDailyLocked() const { return m_dailyLocked; }

   //+------------------------------------------------------------------+
   //| Calculates dynamic lot size strictly from risk % and SL distance  |
   //+------------------------------------------------------------------+
   double CalculateLotSize(const string symbol,
                          const double entryPrice,
                          const double stopLossPrice,
                          const double riskPercent = 1.0,
                          const bool isBuy = true)
   {
      double stopLossDistance = MathAbs(entryPrice - stopLossPrice);
      if(stopLossDistance <= 0.0)
         return 0.0;

      double balance = AccountInfoDouble(ACCOUNT_BALANCE);
      if(balance <= 0.0)
         balance = AccountInfoDouble(ACCOUNT_EQUITY);

      if(balance <= 0.0)
         return 0.0;

      double riskAmount = balance * (MathMax(0.1, riskPercent) / 100.0);

      double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);

      if(tickValue <= 0.0 || tickSize <= 0.0)
      {
         double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
         tickSize  = (point > 0.0) ? point : 0.00001;
         tickValue = 1.0;
      }

      double lossPerLot = (stopLossDistance / tickSize) * tickValue;
      if(lossPerLot <= 0.0)
         return 0.0;

      double rawLots = riskAmount / lossPerLot;

      double minLot  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
      double maxLot  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
      double stepLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);

      if(minLot <= 0.0) minLot = 0.01;
      if(maxLot <= 0.0) maxLot = 100.0;
      if(stepLot <= 0.0) stepLot = 0.01;

      double normalizedLots = MathFloor(rawLots / stepLot) * stepLot;

      if(normalizedLots < minLot)
         return 0.0;

      if(normalizedLots > maxLot)
         normalizedLots = maxLot;

      // Free margin check
      double marginRequired = 0.0;
      ENUM_ORDER_TYPE orderType = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(OrderCalcMargin(orderType, symbol, normalizedLots, entryPrice, marginRequired))
      {
         double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
         if(marginRequired > (freeMargin * 0.85))
         {
            double safeRatio = (freeMargin * 0.80) / marginRequired;
            normalizedLots = MathFloor((normalizedLots * safeRatio) / stepLot) * stepLot;
            if(normalizedLots < minLot)
               return 0.0;
         }
      }

      int volDigits = CUtilities::VolumeDigits(stepLot);
      return NormalizeDouble(normalizedLots, volDigits);
   }

   //+------------------------------------------------------------------+
   //| Computes Stop Loss price with ATR buffer                         |
   //+------------------------------------------------------------------+
   double CalculateStopLoss(const string symbol,
                            const bool isBuy,
                            const double swingPrice,
                            const double atr,
                            const double bufferMultiplier = 0.5)
   {
      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      double buffer = (atr > 0.0) ? (atr * bufferMultiplier) : (CUtilities::GetPipSize(symbol) * 10.0);

      double sl = isBuy ? (swingPrice - buffer) : (swingPrice + buffer);
      return NormalizeDouble(sl, digits);
   }

   //+------------------------------------------------------------------+
   //| Computes Take Profit based on minimum Risk:Reward ratio           |
   //+------------------------------------------------------------------+
   double CalculateTakeProfit(const string symbol,
                              const bool isBuy,
                              const double entryPrice,
                              const double stopLossPrice,
                              const double riskRewardRatio = 2.0)
   {
      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      double riskDistance = MathAbs(entryPrice - stopLossPrice);
      double rewardDistance = riskDistance * MathMax(1.0, riskRewardRatio);

      double tp = isBuy ? (entryPrice + rewardDistance) : (entryPrice - rewardDistance);
      return NormalizeDouble(tp, digits);
   }

   //+------------------------------------------------------------------+
   //| Evaluates daily drawdown circuit-breaker limits                  |
   //+------------------------------------------------------------------+
   bool IsTradingPermitted(const string symbol,
                           const double maxSpreadPips = 3.0,
                           const double maxDailyDrawdownPct = 3.0)
   {
      CheckAndResetDailyBaseline();

      // Daily Drawdown Circuit Breaker (remains locked until next calendar day once tripped)
      if(m_dailyLocked)
         return false;

      if(m_startingDailyBalance > 0.0)
      {
         double currentEquity = AccountInfoDouble(ACCOUNT_EQUITY);
         double dailyDrawdownPct = ((m_startingDailyBalance - currentEquity) / m_startingDailyBalance) * 100.0;

         if(dailyDrawdownPct >= maxDailyDrawdownPct)
         {
            m_dailyLocked = true;
            PersistDailyState();
            Print(StringFormat("[RISK ALERT] Daily loss circuit breaker breached: %.2f%% (Max: %.2f%%). Trading halted until next day.",
                               dailyDrawdownPct, maxDailyDrawdownPct));
            return false;
         }
      }

      return true;
   }

   double GetCurrentDailyLossPct()
   {
      CheckAndResetDailyBaseline();
      if(m_startingDailyBalance <= 0.0)
         return 0.0;
      double currentEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      if(currentEquity >= m_startingDailyBalance)
         return 0.0;
      return ((m_startingDailyBalance - currentEquity) / m_startingDailyBalance) * 100.0;
   }

   //+------------------------------------------------------------------+
   //| Production Hardening: Break-Even and Trailing Stop Engine        |
   //+------------------------------------------------------------------+
   void ManageOpenPositions(const string symbol,
                            const ulong magicNumber,
                            CTrade &trade,
                            const double atr,
                            const double breakEvenAtrMultiplier = 1.0,
                            const double trailAtrMultiplier = 1.5,
                            const bool enableBreakEven = true,
                            const bool enableTrailing = true)
   {
      if(atr <= 0.0 || (!enableBreakEven && !enableTrailing)) return;

      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      double pipSize = CUtilities::GetPipSize(symbol);
      long stopsLvl = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double minStopDist = MathMax((double)stopsLvl * point, point * 5.0);
      double beOffset = MathMax(pipSize * 1.0, atr * 0.05);

      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(PositionGetSymbol(i) == symbol && PositionGetInteger(POSITION_MAGIC) == (long)magicNumber)
         {
            ulong ticket        = PositionGetInteger(POSITION_TICKET);
            long  posType       = PositionGetInteger(POSITION_TYPE);
            double openPrice    = PositionGetDouble(POSITION_PRICE_OPEN);
            double currentSL    = PositionGetDouble(POSITION_SL);
            double currentTP    = PositionGetDouble(POSITION_TP);
            double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);

            double initialRisk = (currentSL > 0.0) ? MathAbs(openPrice - currentSL) : 0.0;

            //--- 1. BUY Position Management
            if(posType == POSITION_TYPE_BUY)
            {
               double profitDistance = currentPrice - openPrice;
               double breakEvenSL = NormalizeDouble(openPrice + beOffset, digits);
               double beThreshold = MathMax(breakEvenAtrMultiplier * atr, (currentSL < openPrice) ? initialRisk : 0.0);

               // Break-Even Condition: Profit covers >= max(ATR mult, 1.0R initial stop distance)
               if(enableBreakEven && currentSL < breakEvenSL && profitDistance >= beThreshold &&
                  breakEvenSL <= (currentPrice - minStopDist))
               {
                  if(trade.PositionModify(ticket, breakEvenSL, currentTP))
                     Print(StringFormat("[RISK MANAGER] Ticket #%I64u moved to Break-Even (SL: %.5f)", ticket, breakEvenSL));
                  continue;
               }

               // Trailing Stop Condition: only activate well beyond 1.5R to let 2R+ setups breathe
               double tpDist = (currentTP > openPrice) ? (currentTP - openPrice) : 0.0;
               double trailArm = MathMax(trailAtrMultiplier * atr * 1.5, tpDist * 0.70);
               if(enableTrailing && profitDistance >= trailArm)
               {
                  double newSL = NormalizeDouble(currentPrice - (trailAtrMultiplier * atr), digits);
                  if(newSL > currentSL + (point * 10) && newSL <= (currentPrice - minStopDist))
                  {
                     if(trade.PositionModify(ticket, newSL, currentTP))
                        Print(StringFormat("[RISK MANAGER] Ticket #%I64u Trailing Stop updated to %.5f", ticket, newSL));
                  }
               }
            }
            //--- 2. SELL Position Management
            else if(posType == POSITION_TYPE_SELL)
            {
               double profitDistance = openPrice - currentPrice;
               double breakEvenSL = NormalizeDouble(openPrice - beOffset, digits);
               double beThreshold = MathMax(breakEvenAtrMultiplier * atr, (currentSL > openPrice) ? initialRisk : 0.0);

               // Break-Even Condition
               if(enableBreakEven && (currentSL == 0.0 || currentSL > breakEvenSL) && profitDistance >= beThreshold &&
                  breakEvenSL >= (currentPrice + minStopDist))
               {
                  if(trade.PositionModify(ticket, breakEvenSL, currentTP))
                     Print(StringFormat("[RISK MANAGER] Ticket #%I64u moved to Break-Even (SL: %.5f)", ticket, breakEvenSL));
                  continue;
               }

               // Trailing Stop Condition
               double tpDist = (currentTP > 0.0 && currentTP < openPrice) ? (openPrice - currentTP) : 0.0;
               double trailArm = MathMax(trailAtrMultiplier * atr * 1.5, tpDist * 0.70);
               if(enableTrailing && profitDistance >= trailArm)
               {
                  double newSL = NormalizeDouble(currentPrice + (trailAtrMultiplier * atr), digits);
                  if((currentSL == 0.0 || newSL < currentSL - (point * 10)) && newSL >= (currentPrice + minStopDist))
                  {
                     if(trade.PositionModify(ticket, newSL, currentTP))
                        Print(StringFormat("[RISK MANAGER] Ticket #%I64u Trailing Stop updated to %.5f", ticket, newSL));
                  }
               }
            }
         }
      }
   }

   //+------------------------------------------------------------------+
   //| Validates SL/TP against broker StopsLevel & normalizes precision |
   //+------------------------------------------------------------------+
   bool ValidateTradeStops(const string symbol,
                           const bool isBuy,
                           const double entryPrice,
                           double &sl,
                           double &tp) const
   {
      int digits     = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      double point   = SymbolInfoDouble(symbol, SYMBOL_POINT);
      long stopsLvl  = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double minDist = MathMax((double)stopsLvl * point, point * 5.0);

      sl = NormalizeDouble(sl, digits);
      tp = NormalizeDouble(tp, digits);

      if(isBuy)
      {
         if(sl >= (entryPrice - minDist) || tp <= (entryPrice + minDist))
            return false;
      }
      else
      {
         if(sl <= (entryPrice + minDist) || tp >= (entryPrice - minDist))
            return false;
      }

      return true;
   }

   //+------------------------------------------------------------------+
   //| Resilient Order Execution with Requote / Slippage Retry Loop     |
   //+------------------------------------------------------------------+
   bool ExecuteOrderWithRetry(CTrade &trade,
                              const string symbol,
                              const bool isBuy,
                              const double lots,
                              const double sl,
                              const double tp,
                              const string comment,
                              const int maxRetries = 3,
                              const int slippagePoints = 15) const
   {
      if(lots <= 0.0)
         return false;

      trade.SetDeviationInPoints((ulong)MathMax(1, slippagePoints));
      bool isTester = (MQLInfoInteger(MQL_TESTER) != 0 || MQLInfoInteger(MQL_OPTIMIZATION) != 0);

      for(int attempt = 1; attempt <= MathMax(1, maxRetries); attempt++)
      {
         MqlTick tick;
         if(!SymbolInfoTick(symbol, tick))
            continue;

         double execPrice = isBuy ? tick.ask : tick.bid;
         double normSL = sl;
         double normTP = tp;
         if(!ValidateTradeStops(symbol, isBuy, execPrice, normSL, normTP))
         {
            Print(StringFormat("[EXECUTION SKIP] Invalid broker stop distances (Price=%.5f, SL=%.5f, TP=%.5f).",
                               execPrice, normSL, normTP));
            return false;
         }

         bool ok = isBuy ? trade.Buy(lots, symbol, execPrice, normSL, normTP, comment)
                         : trade.Sell(lots, symbol, execPrice, normSL, normTP, comment);

         if(ok)
            return true;

         uint retcode = trade.ResultRetcode();
         bool transient = (retcode == TRADE_RETCODE_REQUOTE ||
                           retcode == TRADE_RETCODE_PRICE_CHANGED ||
                           retcode == TRADE_RETCODE_PRICE_OFF ||
                           retcode == TRADE_RETCODE_TIMEOUT ||
                           retcode == TRADE_RETCODE_CONNECTION);

         Print(StringFormat("[EXECUTION RETRY %d/%d] Retcode=%u (%s)",
                            attempt, maxRetries, retcode, trade.ResultRetcodeDescription()));

         if(!transient)
            return false;

         if(!isTester && attempt < maxRetries)
            Sleep(100);
      }

      return false;
   }

   //+------------------------------------------------------------------+
   //| Emergency Liquidation: Closes all positions if hard stop reached |
   //+------------------------------------------------------------------+
   void CloseAllPositions(const string symbol, const ulong magicNumber, CTrade &trade)
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(PositionGetSymbol(i) == symbol && PositionGetInteger(POSITION_MAGIC) == (long)magicNumber)
         {
            ulong ticket = PositionGetInteger(POSITION_TICKET);
            trade.PositionClose(ticket);
            Print(StringFormat("[CIRCUIT BREAKER] Emergency close for ticket #%I64u", ticket));
         }
      }
   }
};

#endif // __IMSF_RISKMANAGER_MQH__
