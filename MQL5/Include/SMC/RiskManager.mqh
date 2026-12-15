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
   ulong                m_trackedPosIds[];
   double               m_trackedInitRisk[];
   ulong                m_partialDoneIds[];

   int FindTrackedIndex(const ulong &arr[], const ulong posId) const
   {
      int n = ArraySize(arr);
      for(int i = 0; i < n; i++)
      {
         if(arr[i] == posId)
            return i;
      }
      return -1;
   }

   bool HasPartialExecuted(const ulong posId) const
   {
      if(FindTrackedIndex(m_partialDoneIds, posId) >= 0)
         return true;
      if(m_usePersistence)
      {
         string v = StringFormat("IMSF_PT_%I64u_%I64u", m_persistenceMagic, posId);
         if(GlobalVariableCheck(v) && GlobalVariableGet(v) > 0.5)
            return true;
      }
      return false;
   }

   void MarkPartialExecuted(const ulong posId)
   {
      if(FindTrackedIndex(m_partialDoneIds, posId) < 0)
      {
         int n = ArraySize(m_partialDoneIds);
         ArrayResize(m_partialDoneIds, n + 1);
         m_partialDoneIds[n] = posId;
      }
      if(m_usePersistence)
      {
         string v = StringFormat("IMSF_PT_%I64u_%I64u", m_persistenceMagic, posId);
         GlobalVariableSet(v, 1.0);
      }
   }

   double ResolveInitialRisk(const ulong posId, const bool isBuy, const double openPrice, const double currentSL)
   {
      int idx = FindTrackedIndex(m_trackedPosIds, posId);
      if(idx >= 0 && m_trackedInitRisk[idx] > 0.0)
         return m_trackedInitRisk[idx];

      if(m_usePersistence)
      {
         string v = StringFormat("IMSF_IR_%I64u_%I64u", m_persistenceMagic, posId);
         if(GlobalVariableCheck(v))
         {
            double saved = GlobalVariableGet(v);
            if(saved > 0.0)
               return saved;
         }
      }

      // Only latch initial risk while SL sits strictly on the protective side of entry
      double risk = 0.0;
      if(currentSL > 0.0)
      {
         if(isBuy && currentSL < openPrice)
            risk = openPrice - currentSL;
         else if(!isBuy && currentSL > openPrice)
            risk = currentSL - openPrice;
      }

      if(risk > 0.0)
      {
         int n = ArraySize(m_trackedPosIds);
         ArrayResize(m_trackedPosIds, n + 1);
         ArrayResize(m_trackedInitRisk, n + 1);
         m_trackedPosIds[n]   = posId;
         m_trackedInitRisk[n] = risk;
         if(m_usePersistence)
         {
            string v = StringFormat("IMSF_IR_%I64u_%I64u", m_persistenceMagic, posId);
            GlobalVariableSet(v, risk);
         }
      }
      return risk;
   }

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
   //| Helper: Normalizes partial-close volume respecting min/step lots |
   //+------------------------------------------------------------------+
   static double CalculatePartialVolume(const double currentVolume,
                                        const double closeFraction,
                                        const double minLot,
                                        const double maxLot,
                                        const double stepLot)
   {
      if(currentVolume <= minLot || closeFraction <= 0.0 || closeFraction >= 1.0 || stepLot <= 0.0)
         return 0.0;

      double rawClose = currentVolume * closeFraction;
      double closeVol = MathFloor((rawClose / stepLot) + 1e-9) * stepLot;
      if(closeVol < minLot)
         return 0.0;

      if(maxLot > 0.0 && closeVol > maxLot)
         closeVol = MathFloor((maxLot / stepLot) + 1e-9) * stepLot;

      // Keep at least minLot open for the runner leg
      if((currentVolume - closeVol) < (minLot - 1e-9))
      {
         closeVol = MathFloor(((currentVolume - minLot) / stepLot) + 1e-9) * stepLot;
         if(closeVol < minLot)
            return 0.0;
      }

      int volDigits = CUtilities::VolumeDigits(stepLot);
      return NormalizeDouble(closeVol, volDigits);
   }

   //+------------------------------------------------------------------+
   //| Helper: Computes Break-Even SL with optional R-based profit lock |
   //+------------------------------------------------------------------+
   static double ComputeBreakEvenPrice(const string symbol,
                                       const bool isBuy,
                                       const double openPrice,
                                       const double initialRisk,
                                       const double atr,
                                       const double lockR = 0.0)
   {
      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      if(digits <= 0) digits = 5;
      double pipSize = CUtilities::GetPipSize(symbol);
      double offset  = MathMax(pipSize * 1.0, atr * 0.05);
      if(lockR > 0.0 && initialRisk > 0.0)
         offset = MathMax(offset, initialRisk * lockR);

      return NormalizeDouble(isBuy ? (openPrice + offset) : (openPrice - offset), digits);
   }

   //+------------------------------------------------------------------+
   //| Production Hardening: Partial TP, Delayed BE & Trailing Engine   |
   //+------------------------------------------------------------------+
   void ManageOpenPositions(const string symbol,
                            const ulong magicNumber,
                            CTrade &trade,
                            const double atr,
                            const double breakEvenAtrMultiplier = 1.5,
                            const double trailAtrMultiplier = 1.5,
                            const bool enableBreakEven = true,
                            const bool enableTrailing = true,
                            const double breakEvenTriggerR = 1.5,
                            const double breakEvenLockR = 0.15,
                            const bool enablePartialTP = false,
                            const double partialTriggerR = 1.1,
                            const double partialFraction = 0.50)
   {
      if(atr <= 0.0 || (!enableBreakEven && !enableTrailing && !enablePartialTP))
         return;

      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      if(digits <= 0) digits = 5;
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      long stopsLvl = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double minStopDist = MathMax((double)stopsLvl * point, point * 5.0);
      double minLot  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
      double maxLot  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
      double stepLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
      if(minLot <= 0.0)  minLot  = 0.01;
      if(maxLot <= 0.0)  maxLot  = 100.0;
      if(stepLot <= 0.0) stepLot = 0.01;

      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(PositionGetSymbol(i) != symbol || PositionGetInteger(POSITION_MAGIC) != (long)magicNumber)
            continue;

         ulong ticket        = PositionGetInteger(POSITION_TICKET);
         ulong posId         = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
         if(posId == 0) posId = ticket;
         long  posType       = PositionGetInteger(POSITION_TYPE);
         if(posType != POSITION_TYPE_BUY && posType != POSITION_TYPE_SELL)
            continue;

         bool   isBuy        = (posType == POSITION_TYPE_BUY);
         double openPrice    = PositionGetDouble(POSITION_PRICE_OPEN);
         double currentSL    = PositionGetDouble(POSITION_SL);
         double currentTP    = PositionGetDouble(POSITION_TP);
         double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
         double currentVol   = PositionGetDouble(POSITION_VOLUME);

         double initialRisk    = ResolveInitialRisk(posId, isBuy, openPrice, currentSL);
         double profitDistance = isBuy ? (currentPrice - openPrice) : (openPrice - currentPrice);
         if(profitDistance <= 0.0)
            continue;

         //--- 1. Partial Take-Profit Scaling (banks partial gain, lets runner breathe)
         if(enablePartialTP && partialTriggerR > 0.0 && initialRisk > 0.0 && !HasPartialExecuted(posId))
         {
            double partialArm = MathMax(atr * 1.0, initialRisk * partialTriggerR);
            if(profitDistance >= partialArm)
            {
               double closeVol = CalculatePartialVolume(currentVol, partialFraction, minLot, maxLot, stepLot);
               if(closeVol > 0.0)
               {
                  if(trade.PositionClosePartial(ticket, closeVol))
                  {
                     MarkPartialExecuted(posId);
                     Print(StringFormat("[RISK MANAGER] Ticket #%I64u Partial TP closed %.2f of %.2f lots at +%.2fR",
                                        ticket, closeVol, currentVol, profitDistance / initialRisk));
                     continue;
                  }
               }
               else
               {
                  // Cannot split minimum volume; avoid re-evaluating on every tick
                  MarkPartialExecuted(posId);
               }
            }
         }

         //--- 2. Delayed R-Safe Break-Even Condition
         if(enableBreakEven)
         {
            double breakEvenSL = ComputeBreakEvenPrice(symbol, isBuy, openPrice, initialRisk, atr, breakEvenLockR);
            double beRMult     = (breakEvenTriggerR > 0.0) ? breakEvenTriggerR : 1.0;
            double beThreshold = MathMax(breakEvenAtrMultiplier * atr, (initialRisk > 0.0) ? (initialRisk * beRMult) : 0.0);

            bool slNeedsMove = isBuy ? (currentSL < breakEvenSL - (point * 1.0))
                                     : (currentSL == 0.0 || currentSL > breakEvenSL + (point * 1.0));
            bool slBrokerOk  = isBuy ? (breakEvenSL <= (currentPrice - minStopDist))
                                     : (breakEvenSL >= (currentPrice + minStopDist));

            if(slNeedsMove && profitDistance >= beThreshold && slBrokerOk)
            {
               if(trade.PositionModify(ticket, breakEvenSL, currentTP))
                  Print(StringFormat("[RISK MANAGER] Ticket #%I64u moved to Break-Even (SL: %.5f | Lock=%.2fR)",
                                     ticket, breakEvenSL, breakEvenLockR));
               continue;
            }
         }

         //--- 3. Trailing Stop Condition (arms beyond 1.5R / 70% TP so 2R runners finish cleanly)
         if(enableTrailing)
         {
            double tpDist = isBuy ? ((currentTP > openPrice) ? (currentTP - openPrice) : 0.0)
                                  : ((currentTP > 0.0 && currentTP < openPrice) ? (openPrice - currentTP) : 0.0);
            double trailArm = MathMax(trailAtrMultiplier * atr * 1.5, tpDist * 0.70);
            if(profitDistance >= trailArm)
            {
               double newSL = NormalizeDouble(isBuy ? (currentPrice - (trailAtrMultiplier * atr))
                                                    : (currentPrice + (trailAtrMultiplier * atr)), digits);
               bool improves = isBuy ? (newSL > currentSL + (point * 10.0) && newSL <= (currentPrice - minStopDist))
                                     : ((currentSL == 0.0 || newSL < currentSL - (point * 10.0)) && newSL >= (currentPrice + minStopDist));
               if(improves)
               {
                  if(trade.PositionModify(ticket, newSL, currentTP))
                     Print(StringFormat("[RISK MANAGER] Ticket #%I64u Trailing Stop updated to %.5f", ticket, newSL));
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

   static bool IsTransientRetcode(const uint retcode)
   {
      return (retcode == TRADE_RETCODE_REQUOTE ||
              retcode == TRADE_RETCODE_PRICE_CHANGED ||
              retcode == TRADE_RETCODE_PRICE_OFF ||
              retcode == TRADE_RETCODE_TIMEOUT ||
              retcode == TRADE_RETCODE_CONNECTION);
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
         Print(StringFormat("[EXECUTION RETRY %d/%d] Retcode=%u (%s)",
                            attempt, maxRetries, retcode, trade.ResultRetcodeDescription()));

         if(!IsTransientRetcode(retcode))
            return false;

         if(!isTester && attempt < maxRetries)
            Sleep(100);
      }

      return false;
   }

   //+------------------------------------------------------------------+
   //| Resilient Pending Limit Order Placement (IMP-02 Retest Entry)    |
   //+------------------------------------------------------------------+
   bool ExecuteLimitOrderWithRetry(CTrade &trade,
                                   const string symbol,
                                   const bool isBuy,
                                   const double lots,
                                   const double limitPrice,
                                   const double sl,
                                   const double tp,
                                   const datetime expiration,
                                   const string comment,
                                   const int maxRetries = 3,
                                   const int slippagePoints = 15) const
   {
      if(lots <= 0.0 || limitPrice <= 0.0)
         return false;

      int    digits  = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      if(digits <= 0) digits = 5;
      double point   = SymbolInfoDouble(symbol, SYMBOL_POINT);
      long   stops   = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double minDist = MathMax((double)stops * point, point * 5.0);

      trade.SetDeviationInPoints((ulong)MathMax(1, slippagePoints));
      bool isTester = (MQLInfoInteger(MQL_TESTER) != 0 || MQLInfoInteger(MQL_OPTIMIZATION) != 0);

      for(int attempt = 1; attempt <= MathMax(1, maxRetries); attempt++)
      {
         MqlTick tick;
         if(!SymbolInfoTick(symbol, tick))
            continue;

         double normLimit = NormalizeDouble(limitPrice, digits);
         if(isBuy && normLimit > (tick.ask - minDist))
            return false;
         if(!isBuy && normLimit < (tick.bid + minDist))
            return false;

         double normSL = sl;
         double normTP = tp;
         if(!ValidateTradeStops(symbol, isBuy, normLimit, normSL, normTP))
            return false;

         ENUM_ORDER_TYPE_TIME expType = (expiration > TimeCurrent()) ? ORDER_TIME_SPECIFIED : ORDER_TIME_GTC;
         bool ok = isBuy ? trade.BuyLimit(lots, normLimit, symbol, normSL, normTP, expType, expiration, comment)
                         : trade.SellLimit(lots, normLimit, symbol, normSL, normTP, expType, expiration, comment);

         if(ok)
            return true;

         uint retcode = trade.ResultRetcode();
         Print(StringFormat("[LIMIT RETRY %d/%d] Retcode=%u (%s)",
                            attempt, maxRetries, retcode, trade.ResultRetcodeDescription()));

         if(!IsTransientRetcode(retcode))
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
         string posSym = PositionGetSymbol(i);
         if((symbol == "" || posSym == symbol) && PositionGetInteger(POSITION_MAGIC) == (long)magicNumber)
         {
            ulong ticket = PositionGetInteger(POSITION_TICKET);
            trade.PositionClose(ticket);
            Print(StringFormat("[CIRCUIT BREAKER] Emergency close %s ticket #%I64u", posSym, ticket));
         }
      }
   }
};

#endif // __IMSF_RISKMANAGER_MQH__
