#ifndef XAUUSD_RISK_MANAGER_MQH
#define XAUUSD_RISK_MANAGER_MQH

struct RiskConfig
  {
   double risk_per_trade_pct;
   double daily_loss_limit_pct;
   double weekly_loss_limit_pct;
   double max_drawdown_pct;
   double min_reward_risk;
   double estimated_round_turn_commission_per_lot;
   int    max_trades_per_day;
   int    max_consecutive_losses;
   int    cooldown_hours;
   int    max_execution_errors;
   int    execution_error_cooldown_minutes;
   int    max_open_positions;
   bool   demo_only;
   bool   allow_live;
   bool   live_confirmed;
  };

bool NormalizeRiskVolume(const double raw_volume,
                         const double minimum,
                         const double maximum,
                         const double step,
                         double &normalized)
  {
   normalized = 0.0;
   if(raw_volume <= 0.0 || minimum <= 0.0 || maximum < minimum || step <= 0.0)
      return false;
   double bounded = MathMin(raw_volume, maximum);
   double steps = MathFloor((bounded + step * 0.00000001) / step);
   double result = steps * step;
   int digits = 0;
   while(digits < 8 && MathAbs(step * MathPow(10.0, digits) -
                               MathRound(step * MathPow(10.0, digits))) > 0.0000001)
      digits++;
   result = NormalizeDouble(result, digits);
   if(result < minimum - step * 0.0000001 || result > maximum + step * 0.0000001)
      return false;
   normalized = result;
   return true;
  }

bool CalculateRiskVolume(const double equity,
                         const double risk_percent,
                         const double loss_per_lot,
                         const double round_turn_commission_per_lot,
                         const double minimum,
                         const double maximum,
                         const double step,
                         double &volume)
  {
   volume = 0.0;
   if(equity <= 0.0 || risk_percent <= 0.0 || loss_per_lot <= 0.0 ||
      round_turn_commission_per_lot < 0.0)
      return false;
   double risk_cash = equity * risk_percent / 100.0;
   double cost_per_lot = loss_per_lot + round_turn_commission_per_lot;
   if(risk_cash <= 0.0 || cost_per_lot <= 0.0)
      return false;
   double raw_volume = risk_cash / cost_per_lot;
   if(!NormalizeRiskVolume(raw_volume, minimum, maximum, step, volume))
      return false;
   if(cost_per_lot * volume > risk_cash + MathMax(0.01, risk_cash * 0.0001))
     {
      volume = 0.0;
      return false;
     }
   return true;
  }

class RiskManager
  {
private:
   string    m_symbol;
   ulong     m_magic;
   RiskConfig m_config;
   string    m_key_base;
   string    m_day_key;
   string    m_week_key;
   string    m_day_start_key;
   string    m_week_start_key;
   string    m_day_lock_key;
   string    m_week_lock_key;
   string    m_dd_lock_key;
   string    m_peak_key;
   string    m_streak_key;
   string    m_pause_key;
   string    m_last_deal_key;
   string    m_exec_error_key;
   string    m_exec_pause_key;
   double    m_daily_pnl;
   double    m_weekly_pnl;
   double    m_daily_remaining_pct;
   double    m_drawdown_pct;
   int       m_trades_today;
   int       m_consecutive_losses;
   datetime  m_last_refresh_second;
   bool      m_locked;
   string    m_lock_reason;

   bool EnsureGlobal(const string name, const double initial_value)
     {
      if(GlobalVariableCheck(name))
         return true;
      return (GlobalVariableSet(name, initial_value) > 0);
     }

   datetime DayStart(const datetime now)
     {
      MqlDateTime parts;
      TimeToStruct(now, parts);
      parts.hour = 0;
      parts.min = 0;
      parts.sec = 0;
      return StructToTime(parts);
     }

   datetime WeekStart(const datetime now)
     {
      MqlDateTime parts;
      TimeToStruct(now, parts);
      int days_since_monday = (parts.day_of_week + 6) % 7;
      parts.hour = 0;
      parts.min = 0;
      parts.sec = 0;
      parts.day -= days_since_monday;
      return StructToTime(parts);
     }

   double DealNet(const ulong ticket)
     {
      return (HistoryDealGetDouble(ticket, DEAL_PROFIT) +
              HistoryDealGetDouble(ticket, DEAL_COMMISSION) +
              HistoryDealGetDouble(ticket, DEAL_SWAP) +
              HistoryDealGetDouble(ticket, DEAL_FEE));
     }

   double RealizedSince(const datetime start)
     {
      datetime now = TimeTradeServer();
      if(now <= 0 || !HistorySelect(start, now))
         return 0.0;
      double total = 0.0;
      int count = HistoryDealsTotal();
      for(int i = 0; i < count; i++)
        {
         ulong deal = HistoryDealGetTicket(i);
         if(deal == 0)
            continue;
         if((ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != m_magic ||
            HistoryDealGetString(deal, DEAL_SYMBOL) != m_symbol)
            continue;
         total += DealNet(deal);
        }
      return total;
     }

   double FloatingPnl(void)
     {
      double total = 0.0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;
         if((ulong)PositionGetInteger(POSITION_MAGIC) == m_magic &&
            PositionGetString(POSITION_SYMBOL) == m_symbol)
            total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
        }
      return total;
     }

   void CountPositions(int &ours, int &foreign_on_symbol)
     {
      ours = 0;
      foreign_on_symbol = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         if((ulong)PositionGetInteger(POSITION_MAGIC) == m_magic)
            ours++;
         else
            foreign_on_symbol++;
        }
     }

   int TradesSince(const datetime start)
     {
      datetime now = TimeTradeServer();
      if(now <= 0 || !HistorySelect(start, now))
         return 0;
      int trades = 0;
      for(int i = 0; i < HistoryDealsTotal(); i++)
        {
         ulong deal = HistoryDealGetTicket(i);
         if(deal == 0 ||
            (ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != m_magic ||
            HistoryDealGetString(deal, DEAL_SYMBOL) != m_symbol)
            continue;
         ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal, DEAL_ENTRY);
         if(entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT)
            trades++;
        }
      return trades;
     }

   bool AccountModeAllowed(string &reason)
     {
      if(MQLInfoInteger(MQL_TESTER))
         return true;
      ENUM_ACCOUNT_TRADE_MODE mode = (ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE);
      if(m_config.demo_only)
        {
         if(mode != ACCOUNT_TRADE_MODE_DEMO)
           {
            reason = "Demo-only mode: this is not a demo account";
            return false;
           }
        }
      else if(mode == ACCOUNT_TRADE_MODE_REAL &&
              (!m_config.allow_live || !m_config.live_confirmed))
        {
         reason = "Live trading requires both explicit live confirmations";
         return false;
        }
      else if(mode != ACCOUNT_TRADE_MODE_DEMO && mode != ACCOUNT_TRADE_MODE_REAL)
        {
         reason = "Unsupported account trading mode";
         return false;
        }
      if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ||
         !TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
         !MQLInfoInteger(MQL_TRADE_ALLOWED))
        {
         reason = "Trading is disabled by terminal, EA, or account permissions";
         return false;
        }
      return true;
     }

   string DayStamp(const datetime now)
     {
      MqlDateTime p;
      TimeToStruct(now, p);
      return StringFormat("%04d%02d%02d", p.year, p.mon, p.day);
     }

   string WeekStamp(const datetime now)
     {
      MqlDateTime p;
      TimeToStruct(WeekStart(now), p);
      return StringFormat("%04d%02d%02d", p.year, p.mon, p.day);
     }

   bool InitializePeriodKeys(const datetime now)
     {
      string day_stamp = DayStamp(now);
      string week_stamp = WeekStamp(now);
      m_day_key = m_key_base + ".D." + day_stamp;
      m_week_key = m_key_base + ".W." + week_stamp;
      m_day_start_key = m_day_key + ".START";
      m_week_start_key = m_week_key + ".START";
      m_day_lock_key = m_day_key + ".LOCK";
      m_week_lock_key = m_week_key + ".LOCK";
      bool new_period = !GlobalVariableCheck(m_day_key) || !GlobalVariableCheck(m_week_key) ||
                        !GlobalVariableCheck(m_day_start_key) || !GlobalVariableCheck(m_week_start_key);
      EnsureGlobal(m_day_key, AccountInfoDouble(ACCOUNT_EQUITY));
      EnsureGlobal(m_week_key, AccountInfoDouble(ACCOUNT_EQUITY));
      EnsureGlobal(m_day_start_key, (double)now);
      EnsureGlobal(m_week_start_key, (double)now);
      EnsureGlobal(m_day_lock_key, 0.0);
      EnsureGlobal(m_week_lock_key, 0.0);
      if(new_period)
         GlobalVariablesFlush();
      return (GlobalVariableCheck(m_day_key) && GlobalVariableCheck(m_week_key) &&
              GlobalVariableCheck(m_day_start_key) && GlobalVariableCheck(m_week_start_key));
     }

public:
   RiskManager(void)
     {
      m_symbol = "";
      m_magic = 0;
      m_key_base = "";
      m_day_key = "";
      m_week_key = "";
      m_day_start_key = "";
      m_week_start_key = "";
      m_day_lock_key = "";
      m_week_lock_key = "";
      m_dd_lock_key = "";
      m_peak_key = "";
      m_streak_key = "";
      m_pause_key = "";
      m_last_deal_key = "";
      m_exec_error_key = "";
      m_exec_pause_key = "";
      m_daily_pnl = 0.0;
      m_weekly_pnl = 0.0;
      m_daily_remaining_pct = 0.0;
      m_drawdown_pct = 0.0;
      m_trades_today = 0;
      m_consecutive_losses = 0;
      m_last_refresh_second = 0;
      m_locked = false;
      m_lock_reason = "";
     }

   bool Init(const string symbol, const ulong magic, const RiskConfig &config)
     {
      m_symbol = symbol;
      m_magic = magic;
      m_config = config;
      long login = AccountInfoInteger(ACCOUNT_LOGIN);
      m_key_base = StringFormat("XS.%I64d.%I64u.%s", login, magic, StringSubstr(symbol, 0, 10));
      m_dd_lock_key = m_key_base + ".DDLOCK";
      m_peak_key = m_key_base + ".PEAK";
      m_streak_key = m_key_base + ".STREAK";
      m_pause_key = m_key_base + ".PAUSE";
      m_last_deal_key = m_key_base + ".LASTDEAL";
      m_exec_error_key = m_key_base + ".EXECERR";
      m_exec_pause_key = m_key_base + ".EXECPAUSE";
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      if(!EnsureGlobal(m_peak_key, equity) ||
         !EnsureGlobal(m_dd_lock_key, 0.0) ||
         !EnsureGlobal(m_streak_key, 0.0) ||
         !EnsureGlobal(m_pause_key, 0.0) ||
         !EnsureGlobal(m_last_deal_key, 0.0) ||
         !EnsureGlobal(m_exec_error_key, 0.0) ||
         !EnsureGlobal(m_exec_pause_key, 0.0))
         return false;
      GlobalVariablesFlush();
      datetime now = TimeTradeServer();
      if(now <= 0 || !InitializePeriodKeys(now))
         return false;
      return true;
     }

   void Refresh(void)
     {
      datetime now = TimeTradeServer();
      if(now <= 0 || now == m_last_refresh_second || !InitializePeriodKeys(now))
         return;
      m_last_refresh_second = now;
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      double peak = GlobalVariableGet(m_peak_key);
      if(equity > peak)
        {
         peak = equity;
         GlobalVariableSet(m_peak_key, peak);
         GlobalVariablesFlush();
        }
      m_drawdown_pct = (peak > 0.0) ? MathMax(0.0, (peak - equity) / peak * 100.0) : 0.0;
      datetime day_tracking_start = (datetime)GlobalVariableGet(m_day_start_key);
      datetime week_tracking_start = (datetime)GlobalVariableGet(m_week_start_key);
      m_daily_pnl = RealizedSince(day_tracking_start) + FloatingPnl();
      m_weekly_pnl = RealizedSince(week_tracking_start) + FloatingPnl();
      m_trades_today = TradesSince(DayStart(now));
      m_consecutive_losses = (int)GlobalVariableGet(m_streak_key);

      double day_equity = GlobalVariableGet(m_day_key);
      double week_equity = GlobalVariableGet(m_week_key);
      if(day_equity > 0.0)
         m_daily_remaining_pct = MathMax(0.0, m_config.daily_loss_limit_pct -
                                         MathMax(0.0, -m_daily_pnl / day_equity * 100.0));
      else
         m_daily_remaining_pct = 0.0;

      m_locked = false;
      m_lock_reason = "";
      if(GlobalVariableGet(m_dd_lock_key) > 0.5 ||
         (m_config.max_drawdown_pct > 0.0 && m_drawdown_pct >= m_config.max_drawdown_pct))
        {
         if(GlobalVariableGet(m_dd_lock_key) <= 0.5)
           {
            GlobalVariableSet(m_dd_lock_key, 1.0);
            GlobalVariablesFlush();
           }
         m_locked = true;
         m_lock_reason = "Maximum equity drawdown lockout";
        }
      if(!m_locked && day_equity > 0.0 &&
         (GlobalVariableGet(m_day_lock_key) > 0.5 ||
          m_daily_pnl <= -day_equity * m_config.daily_loss_limit_pct / 100.0))
        {
         if(GlobalVariableGet(m_day_lock_key) <= 0.5)
           {
            GlobalVariableSet(m_day_lock_key, 1.0);
            GlobalVariablesFlush();
           }
         m_locked = true;
         m_lock_reason = "Daily loss limit reached";
        }
      if(!m_locked && week_equity > 0.0 &&
         (GlobalVariableGet(m_week_lock_key) > 0.5 ||
          m_weekly_pnl <= -week_equity * m_config.weekly_loss_limit_pct / 100.0))
        {
         if(GlobalVariableGet(m_week_lock_key) <= 0.5)
           {
            GlobalVariableSet(m_week_lock_key, 1.0);
            GlobalVariablesFlush();
           }
         m_locked = true;
         m_lock_reason = "Weekly loss limit reached";
        }
     }

   bool CanTrade(string &reason)
     {
      Refresh();
      if(!AccountModeAllowed(reason))
         return false;
      if(m_locked)
        {
         reason = m_lock_reason;
         return false;
        }
      if(m_trades_today >= m_config.max_trades_per_day)
        {
         reason = "Maximum trades for server day reached";
         return false;
        }
      double pause_until = GlobalVariableGet(m_pause_key);
      if(m_consecutive_losses >= m_config.max_consecutive_losses &&
         TimeTradeServer() < (datetime)pause_until)
        {
         reason = "Consecutive-loss cooldown is active";
         return false;
        }
      double execution_pause_until = GlobalVariableGet(m_exec_pause_key);
      double execution_errors = GlobalVariableGet(m_exec_error_key);
      if(execution_errors >= m_config.max_execution_errors)
        {
         if(TimeTradeServer() < (datetime)execution_pause_until)
           {
            reason = "Repeated execution-error cooldown is active";
            return false;
           }
         GlobalVariableSet(m_exec_error_key, 0.0);
         GlobalVariableSet(m_exec_pause_key, 0.0);
         GlobalVariablesFlush();
        }
      int ours = 0, foreign_positions = 0;
      CountPositions(ours, foreign_positions);
      if(foreign_positions > 0)
        {
         reason = "Unrelated position exists on this symbol; entry blocked";
         return false;
        }
      if(ours >= m_config.max_open_positions)
        {
         reason = "Maximum EA positions already open";
         return false;
        }
      return true;
     }

   bool ApproveAndSize(const int direction,
                       const double entry,
                       const double stop,
                       double &volume,
                       string &reason)
     {
      volume = 0.0;
      if(direction != 1 && direction != -1)
        {
         reason = "Invalid trade direction";
         return false;
        }
      if(!CanTrade(reason))
         return false;
      if(entry <= 0.0 || stop <= 0.0 ||
         (direction > 0 && stop >= entry) || (direction < 0 && stop <= entry))
        {
         reason = "Invalid entry or stop-loss geometry";
         return false;
        }
      ENUM_ORDER_TYPE order_type = (direction > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
      double one_lot_profit = 0.0;
      if(!OrderCalcProfit(order_type, m_symbol, 1.0, entry, stop, one_lot_profit) ||
         one_lot_profit >= 0.0)
        {
         reason = "Broker profit calculation failed for stop distance";
         return false;
        }
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      double one_lot_loss = MathAbs(one_lot_profit);
      double min_volume = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
      double max_volume = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX);
      double volume_step = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
      double symbol_volume_limit = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_LIMIT);
      if(symbol_volume_limit > 0.0)
         max_volume = MathMin(max_volume, symbol_volume_limit);
      if(!CalculateRiskVolume(equity, m_config.risk_per_trade_pct, one_lot_loss,
                              m_config.estimated_round_turn_commission_per_lot,
                              min_volume, max_volume, volume_step, volume))
        {
         reason = "Calculated risk size is below minimum volume or symbol limits";
         return false;
        }
      double required_margin = 0.0;
      if(!OrderCalcMargin(order_type, m_symbol, volume, entry, required_margin) ||
         required_margin <= 0.0 || required_margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
        {
         volume = 0.0;
         reason = "Margin calculation failed or free margin is insufficient";
         return false;
        }
      reason = "Risk approved";
      return true;
     }

   void OnDeal(const ulong deal_ticket)
     {
      if(deal_ticket == 0 || !HistoryDealSelect(deal_ticket))
         return;
      if((ulong)HistoryDealGetInteger(deal_ticket, DEAL_MAGIC) != m_magic ||
         HistoryDealGetString(deal_ticket, DEAL_SYMBOL) != m_symbol)
         return;
      ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal_ticket, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY)
         return;
      double last_deal = GlobalVariableGet(m_last_deal_key);
      if((double)deal_ticket <= last_deal)
         return;
      GlobalVariableSet(m_last_deal_key, (double)deal_ticket);
      m_last_refresh_second = 0;

      ulong position_id = (ulong)HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID);
      double position_net = 0.0;
      if(HistorySelectByPosition(position_id))
        {
         for(int i = 0; i < HistoryDealsTotal(); i++)
           {
            ulong part = HistoryDealGetTicket(i);
            if(part != 0 && (ulong)HistoryDealGetInteger(part, DEAL_MAGIC) == m_magic)
               position_net += DealNet(part);
           }
        }
      else
         position_net = DealNet(deal_ticket);

      if(position_net < 0.0)
         m_consecutive_losses++;
      else
         m_consecutive_losses = 0;
      GlobalVariableSet(m_streak_key, (double)m_consecutive_losses);
      if(m_consecutive_losses >= m_config.max_consecutive_losses)
        {
         datetime pause_until = TimeTradeServer() + m_config.cooldown_hours * 3600;
         GlobalVariableSet(m_pause_key, (double)pause_until);
        }
      GlobalVariablesFlush();
     }

   void RecordExecutionResult(const bool success)
     {
      if(success)
        {
         GlobalVariableSet(m_exec_error_key, 0.0);
         GlobalVariableSet(m_exec_pause_key, 0.0);
         GlobalVariablesFlush();
         return;
        }
      double failures = GlobalVariableGet(m_exec_error_key) + 1.0;
      GlobalVariableSet(m_exec_error_key, failures);
      if(failures >= m_config.max_execution_errors)
         GlobalVariableSet(m_exec_pause_key,
                           (double)(TimeTradeServer() + m_config.execution_error_cooldown_minutes * 60));
      GlobalVariablesFlush();
     }

   int TradesToday(void) { Refresh(); return m_trades_today; }
   int ConsecutiveLosses(void) { Refresh(); return m_consecutive_losses; }
   double DailyPnl(void) { Refresh(); return m_daily_pnl; }
   double WeeklyPnl(void) { Refresh(); return m_weekly_pnl; }
   double DailyRemainingPct(void) { Refresh(); return m_daily_remaining_pct; }
   double DrawdownPct(void) { Refresh(); return m_drawdown_pct; }
   bool IsLocked(void) { Refresh(); return m_locked; }
   string LockReason(void) { Refresh(); return m_lock_reason; }
   double RiskPerTradePct(void) { return m_config.risk_per_trade_pct; }
  };

#endif // XAUUSD_RISK_MANAGER_MQH
