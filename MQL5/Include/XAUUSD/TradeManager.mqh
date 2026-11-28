#ifndef XAUUSD_TRADE_MANAGER_MQH
#define XAUUSD_TRADE_MANAGER_MQH

#include <Trade/Trade.mqh>
#include <XAUUSD/MarketSignals.mqh>
#include <XAUUSD/RiskManager.mqh>

struct TradeConfig
  {
   int    deviation_points;
   double atr_stop_multiple;
   double structure_buffer_atr;
   double target_reward_risk;
   double estimated_round_turn_commission_per_lot;
   double breakeven_trigger_atr;
   double trailing_start_atr;
   double trailing_distance_atr;
   int    max_hold_minutes;
   int    max_spread_points;
   double max_spread_atr_ratio;
  };

class TradeManager
  {
private:
   string      m_symbol;
   ulong       m_magic;
   TradeConfig m_config;
   CTrade      m_trade;
   int         m_atr_handle;
   double      m_last_entry;
   double      m_last_stop;
   double      m_last_target;
   double      m_last_volume;
   long        m_last_position_id;
   uint        m_last_retcode;
   string      m_last_action;

   double NormalizeToTick(const double price, const bool round_up)
     {
      double tick_size = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE);
      int digits = (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS);
      if(tick_size <= 0.0)
         return NormalizeDouble(price, digits);
      double units = price / tick_size;
      double rounded = round_up ? MathCeil(units - 0.000000001) :
                                  MathFloor(units + 0.000000001);
      return NormalizeDouble(rounded * tick_size, digits);
     }

   bool FreshTick(MqlTick &tick, string &reason)
     {
      if(!SymbolInfoTick(m_symbol, tick) || tick.ask <= 0.0 || tick.bid <= 0.0 ||
         tick.ask < tick.bid || !IsQuoteFresh(tick.time, TimeTradeServer(), 30))
        {
         reason = "Missing, invalid, or stale quote";
         return false;
        }
      double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      double atr = CurrentAtr();
      double spread = tick.ask - tick.bid;
      if(point <= 0.0 || spread / point > m_config.max_spread_points ||
         atr <= 0.0 || spread / atr > m_config.max_spread_atr_ratio)
        {
         reason = "Spread/ATR recheck failed at execution";
         return false;
        }
      ENUM_SYMBOL_TRADE_MODE trade_mode =
         (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_MODE);
      if(trade_mode == SYMBOL_TRADE_MODE_DISABLED || trade_mode == SYMBOL_TRADE_MODE_CLOSEONLY)
        {
         reason = "Symbol is not open for new trades";
         return false;
        }
      return true;
     }

   double CurrentAtr(void)
     {
      if(m_atr_handle == INVALID_HANDLE)
         return 0.0;
      double atr[];
      ArrayResize(atr, 1);
      ArraySetAsSeries(atr, true);
      if(CopyBuffer(m_atr_handle, 0, 1, 1, atr) != 1)
         return 0.0;
      return atr[0];
     }

   int CountSymbolPositions(int &foreign_count)
     {
      int ours = 0;
      foreign_count = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         if((ulong)PositionGetInteger(POSITION_MAGIC) == m_magic)
            ours++;
         else
            foreign_count++;
        }
      return ours;
     }

   bool BuildLevels(const int direction,
                    const double atr,
                    const MqlTick &tick,
                    double &entry,
                    double &stop,
                    double &target,
                    string &reason)
     {
      if((direction != 1 && direction != -1) || atr <= 0.0)
        {
         reason = "Invalid direction or ATR for stop construction";
         return false;
        }
      entry = direction > 0 ? tick.ask : tick.bid;
      MqlRates rates[];
      ArrayResize(rates, 6);
      ArraySetAsSeries(rates, true);
      if(CopyRates(m_symbol, PERIOD_M5, 1, 6, rates) != 6)
        {
         reason = "Insufficient closed M5 bars for structure stop";
         return false;
        }
      double structure = direction > 0 ? rates[0].low : rates[0].high;
      for(int i = 1; i < ArraySize(rates); i++)
         structure = direction > 0 ? MathMin(structure, rates[i].low) :
                                     MathMax(structure, rates[i].high);
      double buffer = atr * m_config.structure_buffer_atr;
      double atr_stop = entry - direction * atr * m_config.atr_stop_multiple;
      double structure_stop = structure - direction * buffer;
      stop = direction > 0 ? MathMin(atr_stop, structure_stop) :
                             MathMax(atr_stop, structure_stop);

      double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      double min_distance = (double)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
      min_distance = MathMax(min_distance,
                             (double)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_FREEZE_LEVEL) * point);
      min_distance += 2.0 * point;
      if(direction > 0 && entry - stop < min_distance)
         stop = entry - min_distance;
      if(direction < 0 && stop - entry < min_distance)
         stop = entry + min_distance;

      stop = NormalizeToTick(stop, direction < 0);
      double stop_distance = MathAbs(entry - stop);
      if(stop_distance <= 0.0)
        {
         reason = "Stop distance collapsed after symbol tick normalization";
         return false;
        }
      target = entry + direction * stop_distance * m_config.target_reward_risk;
      target = NormalizeToTick(target, direction > 0);
      double actual_rr = MathAbs(target - entry) / stop_distance;
      if(actual_rr + 0.000001 < m_config.target_reward_risk)
        {
         // Tick rounding must not reduce the requested minimum reward-to-risk.
         target = NormalizeToTick(target + direction * SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE),
                                  direction > 0);
         actual_rr = MathAbs(target - entry) / stop_distance;
        }
      if(actual_rr + 0.000001 < m_config.target_reward_risk)
        {
         reason = "Reward-to-risk fell below configured minimum after tick rounding";
         return false;
        }
      reason = "Levels built";
      return true;
     }

   bool IsFilledRetcode(const uint retcode)
     {
      return (retcode == TRADE_RETCODE_DONE ||
              retcode == TRADE_RETCODE_DONE_PARTIAL ||
              retcode == TRADE_RETCODE_PLACED);
     }

   bool IsNoFillRecoverable(const uint retcode)
     {
      return (retcode == TRADE_RETCODE_REQUOTE ||
              retcode == TRADE_RETCODE_PRICE_CHANGED);
     }

   bool HasManagedPosition(void)
     {
      int foreign = 0;
      return (CountSymbolPositions(foreign) > 0);
     }

   bool ClosePosition(const ulong ticket, const string exit_reason)
     {
      if(!m_trade.PositionClose(ticket, m_config.deviation_points))
        {
         m_last_retcode = m_trade.ResultRetcode();
         m_last_action = exit_reason + ": close request failed - " + m_trade.ResultRetcodeDescription();
         return false;
        }
      m_last_retcode = m_trade.ResultRetcode();
      bool closed = (m_last_retcode == TRADE_RETCODE_DONE ||
                    m_last_retcode == TRADE_RETCODE_DONE_PARTIAL ||
                    m_last_retcode == TRADE_RETCODE_PLACED);
      m_last_action = exit_reason + (closed ? ": close request accepted" :
                                     ": close rejected - " + m_trade.ResultRetcodeDescription());
      return closed;
     }

public:
   TradeManager(void)
     {
      m_symbol = "";
      m_magic = 0;
      m_atr_handle = INVALID_HANDLE;
      m_last_entry = 0.0;
      m_last_stop = 0.0;
      m_last_target = 0.0;
      m_last_volume = 0.0;
      m_last_position_id = 0;
      m_last_retcode = 0;
      m_last_action = "Not submitted";
     }

   bool Init(const string symbol, const ulong magic, const TradeConfig &config)
     {
      m_symbol = symbol;
      m_magic = magic;
      m_config = config;
      m_trade.SetExpertMagicNumber(m_magic);
      m_trade.SetDeviationInPoints(m_config.deviation_points);
      m_trade.SetAsyncMode(false);
      if(!m_trade.SetTypeFillingBySymbol(m_symbol))
         return false;
      m_atr_handle = iATR(m_symbol, PERIOD_M5, 14);
      return (m_atr_handle != INVALID_HANDLE);
     }

   void Release(void)
     {
      if(m_atr_handle != INVALID_HANDLE)
         IndicatorRelease(m_atr_handle);
      m_atr_handle = INVALID_HANDLE;
     }

   bool Submit(const SignalSnapshot &signal,
               RiskManager &risk,
               string &reason)
     {
      if(signal.reason != "Qualified" || signal.direction == 0)
        {
         reason = "Signal no longer qualified";
         return false;
        }
      m_last_entry = 0.0;
      m_last_stop = 0.0;
      m_last_target = 0.0;
      m_last_volume = 0.0;
      m_last_retcode = 0;
      m_last_action = "Evaluating execution";
      if(iTime(m_symbol, PERIOD_M5, 1) != signal.bar_time)
        {
         reason = "Setup candle changed before execution";
         return false;
        }
      int foreign = 0;
      if(CountSymbolPositions(foreign) > 0 || foreign > 0)
        {
         reason = "Existing position on symbol blocks duplicate or conflicting entry";
         return false;
        }
      m_last_position_id = 0;

      double atr = CurrentAtr();
      if(atr <= 0.0)
        {
         reason = "ATR unavailable at execution";
         return false;
        }
      for(int attempt = 0; attempt < 2; attempt++)
        {
         MqlTick tick;
         if(!FreshTick(tick, reason))
            return false;
         ENUM_SYMBOL_TRADE_MODE side_mode =
            (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_MODE);
         if((signal.direction > 0 && side_mode == SYMBOL_TRADE_MODE_SHORTONLY) ||
            (signal.direction < 0 && side_mode == SYMBOL_TRADE_MODE_LONGONLY))
           {
            reason = "Broker symbol direction mode blocks this side";
            return false;
           }
         double entry = 0.0, stop = 0.0, target = 0.0;
         if(!BuildLevels(signal.direction, atr, tick, entry, stop, target, reason))
            return false;
         double volume = 0.0;
         if(!risk.ApproveAndSize(signal.direction, entry, stop, volume, reason))
            return false;
         bool sent = signal.direction > 0 ?
                     m_trade.Buy(volume, m_symbol, 0.0, stop, target, "XAU scalp trend pullback") :
                     m_trade.Sell(volume, m_symbol, 0.0, stop, target, "XAU scalp trend pullback");
         m_last_retcode = m_trade.ResultRetcode();
         m_last_entry = entry;
         m_last_stop = stop;
         m_last_target = target;
         m_last_volume = volume;
         if(sent && IsFilledRetcode(m_last_retcode))
           {
            if(HasManagedPosition() || m_trade.ResultDeal() > 0)
              {
               ulong deal_ticket = m_trade.ResultDeal();
               if(deal_ticket > 0 && HistoryDealSelect(deal_ticket))
                  m_last_position_id = HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID);
               if(m_last_position_id == 0)
                 {
                  for(int i = PositionsTotal() - 1; i >= 0; i--)
                    {
                     ulong position_ticket = PositionGetTicket(i);
                     if(position_ticket != 0 &&
                        PositionGetString(POSITION_SYMBOL) == m_symbol &&
                        (ulong)PositionGetInteger(POSITION_MAGIC) == m_magic)
                       {
                        m_last_position_id = PositionGetInteger(POSITION_IDENTIFIER);
                        break;
                       }
                    }
                }
                bool actual_risk_safe = false;
                bool actual_position_found = false;
                for(int i = PositionsTotal() - 1; i >= 0; i--)
                  {
                   ulong position_ticket = PositionGetTicket(i);
                   if(position_ticket == 0 ||
                      PositionGetString(POSITION_SYMBOL) != m_symbol ||
                      (ulong)PositionGetInteger(POSITION_MAGIC) != m_magic)
                      continue;
                   actual_position_found = true;
                   double actual_entry = PositionGetDouble(POSITION_PRICE_OPEN);
                   double actual_stop = PositionGetDouble(POSITION_SL);
                   double actual_volume = PositionGetDouble(POSITION_VOLUME);
                   double actual_profit = 0.0;
                   double allowed_risk = AccountInfoDouble(ACCOUNT_EQUITY) *
                                         risk.RiskPerTradePct() / 100.0;
                   ENUM_ORDER_TYPE actual_type = signal.direction > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
                   bool calculated = actual_stop > 0.0 &&
                                     OrderCalcProfit(actual_type, m_symbol, actual_volume,
                                                     actual_entry, actual_stop, actual_profit);
                   double actual_cost = MathAbs(actual_profit) +
                                        m_config.estimated_round_turn_commission_per_lot * actual_volume;
                   actual_risk_safe = calculated && actual_profit < 0.0 &&
                                      actual_cost <= allowed_risk + MathMax(0.01, allowed_risk * 0.0001);
                   if(!actual_risk_safe)
                     {
                      ClosePosition(position_ticket, "Emergency: actual fill exceeded approved risk");
                      reason = "Actual fill risk exceeded the approved limit; emergency close requested";
                      m_last_action = reason;
                     }
                   break;
                  }
                if(!actual_risk_safe)
                  {
                   if(!actual_position_found)
                      reason = "Accepted order could not be reconciled to an EA position; no retry";
                   else if(reason == "" || reason == "Risk approved")
                      reason = "Actual position risk could not be verified; emergency close requested";
                   m_last_action = reason;
                   return false;
                  }
                reason = "Accepted and reconciled; " + m_trade.ResultRetcodeDescription();
                m_last_action = reason;
                return true;
              }
            reason = "Broker accepted request but position is not yet reconciled; no retry";
            m_last_action = reason;
            return false;
           }
         if(attempt == 0 && IsNoFillRecoverable(m_last_retcode) && !HasManagedPosition())
            continue;
         reason = "Order rejected: " + m_trade.ResultRetcodeDescription();
         m_last_action = reason;
         return false;
        }
      reason = "Bounded execution retry exhausted";
      m_last_action = reason;
      return false;
     }

   void ManageOpenPositions(void)
     {
      double atr = CurrentAtr();
      MqlTick tick;
      if(!SymbolInfoTick(m_symbol, tick) || tick.ask <= 0.0 || tick.bid <= 0.0)
         return;
      double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      double tick_size = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE);
      double tick_value = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE);
      if(point <= 0.0)
         return;
      double min_distance = (double)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;

      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != m_symbol ||
            (ulong)PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
         bool is_buy = (type == POSITION_TYPE_BUY);
         double entry = PositionGetDouble(POSITION_PRICE_OPEN);
         double current_sl = PositionGetDouble(POSITION_SL);
         double current_tp = PositionGetDouble(POSITION_TP);
          datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
         double market_price = is_buy ? tick.bid : tick.ask;

          if(current_sl <= 0.0 || current_tp <= 0.0)
           {
            ClosePosition(ticket, "Emergency: missing protective stop or target");
             continue;
            }
          if(m_config.max_hold_minutes > 0 &&
             TimeTradeServer() - opened >= m_config.max_hold_minutes * 60)
           {
            ClosePosition(ticket, "Time-based exit");
             continue;
            }
           if(atr <= 0.0 || tick_size <= 0.0 || tick_value <= 0.0)
              continue;

         double favorable = is_buy ? market_price - entry : entry - market_price;
         double commission = m_config.estimated_round_turn_commission_per_lot;
         double commission_price = commission / (tick_value / tick_size);
         double break_even_cost = tick.ask - tick.bid + commission_price + point;
         double candidate_sl = current_sl;
         bool improve = false;

         if(favorable >= atr * m_config.breakeven_trigger_atr)
           {
            double be = is_buy ? entry + break_even_cost : entry - break_even_cost;
            be = NormalizeToTick(be, is_buy);
            if((is_buy && be > candidate_sl && tick.bid - be >= min_distance) ||
               (!is_buy && (candidate_sl <= 0.0 || be < candidate_sl) && be - tick.ask >= min_distance))
              {
               candidate_sl = be;
               improve = true;
              }
           }
         if(favorable >= atr * m_config.trailing_start_atr)
           {
            double trail = is_buy ? market_price - atr * m_config.trailing_distance_atr :
                                    market_price + atr * m_config.trailing_distance_atr;
            trail = NormalizeToTick(trail, !is_buy);
            if(is_buy && trail > entry + break_even_cost && trail > candidate_sl &&
               tick.bid - trail >= min_distance)
              {
               candidate_sl = trail;
               improve = true;
              }
            if(!is_buy && trail < entry - break_even_cost && trail < candidate_sl &&
               trail - tick.ask >= min_distance)
              {
               candidate_sl = trail;
               improve = true;
              }
           }
         if(improve && MathAbs(candidate_sl - current_sl) >= 2.0 * point)
           {
            if(!m_trade.PositionModify(ticket, candidate_sl, current_tp))
              {
               m_last_retcode = m_trade.ResultRetcode();
               m_last_action = "Stop modification failed: " + m_trade.ResultRetcodeDescription();
              }
            else
              {
               m_last_retcode = m_trade.ResultRetcode();
               m_last_action = "Protective stop advanced";
              }
           }
        }
     }

   bool CloseEAPositions(void)
     {
      bool all_ok = true;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != m_symbol ||
            (ulong)PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         if(!ClosePosition(ticket, "User requested EA-position close"))
            all_ok = false;
        }
      return all_ok;
     }

   bool CloseAllEATrades(void)
     {
      bool all_ok = CloseEAPositions();
      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         ulong ticket = OrderGetTicket(i);
         if(ticket == 0 || OrderGetString(ORDER_SYMBOL) != m_symbol ||
            (ulong)OrderGetInteger(ORDER_MAGIC) != m_magic)
            continue;
         if(!m_trade.OrderDelete(ticket))
           {
            all_ok = false;
            m_last_retcode = m_trade.ResultRetcode();
            m_last_action = "Pending-order delete failed: " + m_trade.ResultRetcodeDescription();
           }
        }
      return all_ok;
     }

   int ManagedPositionCount(void)
     {
      int foreign = 0;
      return CountSymbolPositions(foreign);
     }

   double LastEntry(void) { return m_last_entry; }
   double LastStop(void) { return m_last_stop; }
   double LastTarget(void) { return m_last_target; }
   double LastVolume(void) { return m_last_volume; }
   long LastPositionId(void) { return m_last_position_id; }
   uint LastRetcode(void) { return m_last_retcode; }
   string LastAction(void) { return m_last_action; }
   double CurrentAtrValue(void) { return CurrentAtr(); }
  };

#endif // XAUUSD_TRADE_MANAGER_MQH
