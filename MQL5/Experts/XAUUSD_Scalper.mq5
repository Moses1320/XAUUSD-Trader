#property strict
#property version   "1.00"
#property description "Risk-controlled XAUUSD multi-timeframe pullback research EA"

#include <XAUUSD/MarketSignals.mqh>
#include <XAUUSD/RiskManager.mqh>
#include <XAUUSD/TradeManager.mqh>
#include <XAUUSD/DecisionLog.mqh>
#include <XAUUSD/ChartDashboard.mqh>

input ulong  InpMagicNumber                         = 24112801;
input bool   InpDemoOnlyMode                        = true;
input bool   InpAllowLiveTrading                    = false;
input bool   InpConfirmLiveTrading                  = false;
input bool   InpAllowNonXauUsdSymbol                = false;
input bool   InpStartPaused                         = true;
input bool   InpCloseOnLossLimit                    = false;

input double InpRiskPerTradePercent                 = 0.25;
input int    InpMaxOpenPositions                    = 1;
input int    InpMaxTradesPerDay                     = 5;
input double InpDailyLossLimitPercent               = 1.5;
input double InpWeeklyLossLimitPercent              = 4.0;
input double InpMaximumDrawdownPercent              = 6.0;
input int    InpMaximumConsecutiveLosses            = 3;
input int    InpLossCooldownHours                   = 4;
input int    InpMaximumExecutionErrors              = 3;
input int    InpExecutionErrorCooldownMinutes       = 60;
input double InpMinimumRewardRisk                   = 1.5;

input int    InpMaximumSpreadPoints                  = 120;
input double InpMaximumSpreadAtrRatio                = 0.12;
input double InpMinimumAtrRelative                   = 0.55;
input double InpMaximumAtrRelative                   = 1.80;
input int    InpMinimumOpportunityScore              = 85;
input int    InpWeightTrendAlignment                 = 25;
input int    InpWeightMomentum                      = 20;
input int    InpWeightPullback                       = 20;
input int    InpWeightStructure                      = 15;
input int    InpWeightVolatility                     = 10;
input int    InpWeightExecution                      = 10;

input double InpAtrStopMultiplier                   = 1.50;
input double InpStructureBufferAtr                  = 0.10;
input double InpEstimatedRoundTurnCommissionPerLot  = 0.0;
input double InpBreakevenTriggerAtr                 = 0.80;
input double InpTrailingStartAtr                    = 1.20;
input double InpTrailingDistanceAtr                 = 1.00;
input int    InpMaximumHoldMinutes                  = 90;
input int    InpMaximumDeviationPoints              = 30;
input bool   InpDebugLog                            = false;

MarketSignals  g_signals;
RiskManager    g_risk;
TradeManager   g_trades;
DecisionLog    g_log;
ChartDashboard g_dashboard;

ENUM_EA_RUN_STATE g_run_state = EA_STATE_PAUSED;
SignalSnapshot    g_last_signal;
bool              g_have_signal = false;
bool              g_ready = false;

bool IsSupportedGoldSymbol(const string symbol)
  {
   string upper = symbol;
   StringToUpper(upper);
   return (StringSubstr(upper, 0, 6) == "XAUUSD");
  }

bool ValidateInputs(string &reason)
  {
   if(InpMagicNumber == 0)
      reason = "Magic number must be nonzero";
   else if(InpRiskPerTradePercent <= 0.0 || InpRiskPerTradePercent > 1.0)
      reason = "Risk per trade must be greater than 0 and no more than 1 percent";
   else if(InpMaxOpenPositions != 1)
      reason = "V1 supports exactly one EA position; position stacking is disabled";
   else if(InpMaxTradesPerDay < 1 || InpDailyLossLimitPercent <= 0.0 ||
           InpWeeklyLossLimitPercent <= 0.0 || InpMaximumDrawdownPercent <= 0.0)
      reason = "Trade-count and loss-limit inputs must be positive";
   else if(InpMaximumConsecutiveLosses < 1 || InpLossCooldownHours < 1)
      reason = "Loss-streak limit and cooldown must be positive";
   else if(InpMaximumExecutionErrors < 1 || InpExecutionErrorCooldownMinutes < 1)
      reason = "Execution-error limit and cooldown must be positive";
   else if(InpMinimumRewardRisk < 1.5)
      reason = "Minimum reward-to-risk cannot be below 1.5 in V1";
   else if(InpMaximumSpreadPoints < 1 || InpMaximumSpreadAtrRatio <= 0.0 ||
           InpMinimumAtrRelative <= 0.0 || InpMaximumAtrRelative <= InpMinimumAtrRelative)
      reason = "Spread and relative-volatility filters are invalid";
   else if(InpMinimumOpportunityScore < 0 || InpMinimumOpportunityScore > 100)
      reason = "Minimum opportunity score must be between 0 and 100";
   else if(InpWeightTrendAlignment < 0 || InpWeightMomentum < 0 ||
           InpWeightPullback < 0 || InpWeightStructure < 0 ||
           InpWeightVolatility < 0 || InpWeightExecution < 0 ||
           InpWeightTrendAlignment + InpWeightMomentum + InpWeightPullback +
           InpWeightStructure + InpWeightVolatility + InpWeightExecution != 100)
      reason = "Opportunity-score weights must be nonnegative and total exactly 100";
   else if(InpAtrStopMultiplier <= 0.0 || InpStructureBufferAtr < 0.0 ||
           InpBreakevenTriggerAtr <= 0.0 || InpTrailingStartAtr <= 0.0 ||
           InpTrailingDistanceAtr <= 0.0 || InpMaximumDeviationPoints < 0)
      reason = "Stop, trailing, or execution inputs are invalid";
   else if(!InpDemoOnlyMode && (!InpAllowLiveTrading || !InpConfirmLiveTrading))
      reason = "Disable demo-only mode only with both live-trading confirmations enabled";
   else if(!InpAllowNonXauUsdSymbol && !IsSupportedGoldSymbol(_Symbol))
      reason = "Attach only to XAUUSD (broker suffixes are supported)";
   else
     {
      reason = "Inputs valid";
      return true;
     }
   return false;
  }

double FloatingEaPnl(void)
  {
   double value = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber)
         continue;
      value += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return value;
  }

string ManagedPositionSummary(void)
  {
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber)
         continue;
      string side = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? "BUY" : "SELL";
      return StringFormat("OPEN: %s %.2f | in %s SL %s TP %s",
                          side,
                          PositionGetDouble(POSITION_VOLUME),
                          DoubleToString(PositionGetDouble(POSITION_PRICE_OPEN), digits),
                          DoubleToString(PositionGetDouble(POSITION_SL), digits),
                          DoubleToString(PositionGetDouble(POSITION_TP), digits));
     }
   return "OPEN: none";
  }

string AccountModeName(void)
  {
   if(MQLInfoInteger(MQL_TESTER))
      return "BACKTEST";
   ENUM_ACCOUNT_TRADE_MODE mode = (ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(mode == ACCOUNT_TRADE_MODE_DEMO) return "DEMO";
   if(mode == ACCOUNT_TRADE_MODE_REAL) return "LIVE";
   return "CONTEST";
  }

string RunStateName(void)
  {
   if(g_run_state == EA_STATE_RUNNING) return "RUNNING";
   if(g_run_state == EA_STATE_STOPPED) return "STOPPED";
   return "PAUSED";
  }

string FeatureState(const bool enabled)
  {
   return enabled ? "YES" : "NO";
  }

void RenderDashboard(void)
  {
   string lines[];
   ArrayResize(lines, 14);
   string lock_reason = g_risk.LockReason();
   string gate_reason = "";
   bool risk_gate = g_risk.CanTrade(gate_reason);
   string status = lock_reason != "" ? "LOCKED: " + lock_reason : RunStateName();
   if(!risk_gate && lock_reason == "" && gate_reason != "")
      status += " | GATE";
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   int managed_count = g_trades.ManagedPositionCount();
   string regime = g_have_signal ? XauRegimeName(g_last_signal.regime) : "WAITING FOR M5 BAR";
   string decision = g_have_signal ? g_last_signal.reason : "No closed M5 setup evaluated yet";
   if(StringLen(decision) > 46)
      decision = StringSubstr(decision, 0, 43) + "...";
   if(!risk_gate && gate_reason != "" && g_run_state == EA_STATE_RUNNING)
      decision = gate_reason;
   double spread_points = 0.0;
   MqlTick tick;
   if(SymbolInfoTick(_Symbol, tick) && SymbolInfoDouble(_Symbol, SYMBOL_POINT) > 0.0)
      spread_points = (tick.ask - tick.bid) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   lines[0] = "XAUUSD SCALPER  |  TREND PULLBACK";
   lines[1] = "STATUS: " + status + "   ACCOUNT: " + AccountModeName();
   lines[2] = _Symbol + "  |  SIGNAL: H1 / M15 / M5  |  SESSION: UNFILTERED";
   lines[3] = StringFormat("Balance %s   Equity %s",
                           DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2),
                           DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2));
   lines[4] = StringFormat("Free %s   EA float %s",
                           DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN_FREE), 2),
                           DoubleToString(FloatingEaPnl(), 2));
   lines[5] = StringFormat("Today %s   loss room %.2f%%",
                           DoubleToString(g_risk.DailyPnl(), 2), g_risk.DailyRemainingPct());
   lines[6] = StringFormat("Week %s   peak DD %.2f%%",
                           DoubleToString(g_risk.WeeklyPnl(), 2), g_risk.DrawdownPct());
   lines[7] = StringFormat("Trades %d/%d   loss streak %d   EA pos %d/1",
                           g_risk.TradesToday(), InpMaxTradesPerDay,
                           g_risk.ConsecutiveLosses(), managed_count);
   lines[8] = StringFormat("%s   score %d/100   spread %.1f pts",
                           regime, g_have_signal ? g_last_signal.score : 0, spread_points);
   lines[9] = StringFormat("H1 trend %s struct %s | M15 momentum %s",
                           g_have_signal && g_last_signal.direction > 0 ? "UP" :
                           (g_have_signal && g_last_signal.direction < 0 ? "DOWN" : "NONE"),
                           g_have_signal ? FeatureState(g_last_signal.structure_supports) : "--",
                           g_have_signal ? FeatureState(g_last_signal.momentum_confirmed) : "--");
   lines[10] = StringFormat("M5 pullback %s | ATR %s rel %.2f",
                            g_have_signal ? FeatureState(g_last_signal.pullback_confirmed) : "--",
                            DoubleToString(g_have_signal ? g_last_signal.atr : g_trades.CurrentAtrValue(), digits),
                            g_have_signal ? g_last_signal.atr_ratio : 0.0);
   lines[11] = ManagedPositionSummary();
   lines[12] = "Decision: " + decision;
   lines[13] = "Keys S/P/R/T | C+C close | A+A close all";
   g_dashboard.SetState(g_run_state);
   g_dashboard.Render(lines, ArraySize(lines));
  }

void HandleDashboardAction(const ENUM_DASH_ACTION action)
  {
   string description = "";
   bool success = true;
   switch(action)
     {
      case DASH_ACTION_START:
         if(g_run_state != EA_STATE_RUNNING)
           {
            g_run_state = EA_STATE_RUNNING;
            description = "Entry evaluation started";
           }
         break;
      case DASH_ACTION_PAUSE:
         if(g_run_state == EA_STATE_RUNNING)
           {
            g_run_state = EA_STATE_PAUSED;
            description = "New entries paused; open positions remain managed";
           }
         break;
      case DASH_ACTION_RESUME:
         if(g_run_state == EA_STATE_PAUSED)
           {
            g_run_state = EA_STATE_RUNNING;
            description = "Entry evaluation resumed";
           }
         break;
      case DASH_ACTION_STOP:
         if(g_run_state != EA_STATE_STOPPED)
           {
            g_run_state = EA_STATE_STOPPED;
            description = "EA stopped; open positions remain managed";
           }
         break;
      case DASH_ACTION_CLOSE_POSITIONS:
         success = g_trades.CloseEAPositions();
         description = success ? "EA positions close requested" : g_trades.LastAction();
         break;
      case DASH_ACTION_CLOSE_ALL:
         success = g_trades.CloseAllEATrades();
         description = success ? "All EA positions and pending orders close requested" :
                                 g_trades.LastAction();
         break;
      default:
         return;
     }
   if(description == "")
      return;
   Print(description);
   g_dashboard.SetMessage(description);
   g_log.LogEvent(EnumToString(action), description,
                  (int)g_trades.LastRetcode(), "UNFILTERED");
   if(!success)
      Print("Control action failed: ", g_trades.LastAction());
   RenderDashboard();
  }

int OnInit(void)
  {
   string input_reason;
   if(!ValidateInputs(input_reason))
     {
      Print("Initialization rejected: ", input_reason);
      return INIT_PARAMETERS_INCORRECT;
     }
   if(!SymbolSelect(_Symbol, true))
     {
      Print("Initialization rejected: symbol is unavailable in Market Watch: ", _Symbol);
      return INIT_FAILED;
     }
   if(InpMaximumConsecutiveLosses < 1 || InpMaximumHoldMinutes < 0 ||
      InpEstimatedRoundTurnCommissionPerLot < 0.0)
     {
      Print("Initialization rejected: cooldown, holding-time, or commission input is invalid");
      return INIT_PARAMETERS_INCORRECT;
     }

   RiskConfig risk_config;
   risk_config.risk_per_trade_pct = InpRiskPerTradePercent;
   risk_config.daily_loss_limit_pct = InpDailyLossLimitPercent;
   risk_config.weekly_loss_limit_pct = InpWeeklyLossLimitPercent;
   risk_config.max_drawdown_pct = InpMaximumDrawdownPercent;
   risk_config.min_reward_risk = InpMinimumRewardRisk;
   risk_config.estimated_round_turn_commission_per_lot = InpEstimatedRoundTurnCommissionPerLot;
   risk_config.max_trades_per_day = InpMaxTradesPerDay;
   risk_config.max_consecutive_losses = InpMaximumConsecutiveLosses;
   risk_config.cooldown_hours = InpLossCooldownHours;
   risk_config.max_execution_errors = InpMaximumExecutionErrors;
   risk_config.execution_error_cooldown_minutes = InpExecutionErrorCooldownMinutes;
   risk_config.max_open_positions = 1;
   risk_config.demo_only = InpDemoOnlyMode;
   risk_config.allow_live = InpAllowLiveTrading;
   risk_config.live_confirmed = InpConfirmLiveTrading;

   TradeConfig trade_config;
   trade_config.deviation_points = InpMaximumDeviationPoints;
   trade_config.atr_stop_multiple = InpAtrStopMultiplier;
   trade_config.structure_buffer_atr = InpStructureBufferAtr;
   trade_config.target_reward_risk = InpMinimumRewardRisk;
   trade_config.estimated_round_turn_commission_per_lot = InpEstimatedRoundTurnCommissionPerLot;
   trade_config.breakeven_trigger_atr = InpBreakevenTriggerAtr;
   trade_config.trailing_start_atr = InpTrailingStartAtr;
   trade_config.trailing_distance_atr = InpTrailingDistanceAtr;
   trade_config.max_hold_minutes = InpMaximumHoldMinutes;
   trade_config.max_spread_points = InpMaximumSpreadPoints;
   trade_config.max_spread_atr_ratio = InpMaximumSpreadAtrRatio;

   if(!g_signals.Init(_Symbol, InpMaximumSpreadPoints, InpMaximumSpreadAtrRatio,
                      InpMinimumAtrRelative, InpMaximumAtrRelative,
                      InpMinimumOpportunityScore,
                      InpWeightTrendAlignment, InpWeightMomentum,
                      InpWeightPullback, InpWeightStructure,
                      InpWeightVolatility, InpWeightExecution))
     {
      Print("Initialization failed: MTF indicators or history unavailable");
      return INIT_FAILED;
     }
   if(!g_risk.Init(_Symbol, InpMagicNumber, risk_config))
     {
      Print("Initialization failed: persistent risk state could not be initialized");
      g_signals.Release();
      return INIT_FAILED;
     }
   if(!g_trades.Init(_Symbol, InpMagicNumber, trade_config))
     {
      Print("Initialization failed: trade manager or symbol filling mode unavailable");
      g_signals.Release();
      return INIT_FAILED;
     }
   if(!g_log.Init(_Symbol, InpMagicNumber))
     {
      Print("Initialization failed: CSV log file could not be opened; trading disabled");
      g_trades.Release();
      g_signals.Release();
      return INIT_FAILED;
     }
   g_run_state = InpStartPaused ? EA_STATE_PAUSED : EA_STATE_RUNNING;
   if(!g_dashboard.Init(ChartID(), g_run_state))
     {
      Print("Initialization failed: chart dashboard could not be created");
      g_trades.Release();
      g_signals.Release();
      return INIT_FAILED;
     }
   EventSetTimer(1);
   g_ready = true;
   g_log.LogEvent("EA_STARTED", "Mode=" + AccountModeName() +
                  "; state=" + RunStateName() + "; demo-only=" +
                  (InpDemoOnlyMode ? "true" : "false"), 0, "UNFILTERED");
   Print("XAUUSD Scalper initialized in ", AccountModeName(), " mode; state=", RunStateName(),
         "; symbol=", _Symbol, "; no profitability claim is made.");
   RenderDashboard();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_ready)
     {
      g_log.LogEvent("EA_STOPPED", "Deinit reason=" + IntegerToString(reason),
                     0, "UNFILTERED");
      g_dashboard.Destroy();
     }
   g_trades.Release();
   g_signals.Release();
   Comment("");
  }

void OnTick(void)
  {
   if(!g_ready)
      return;
   g_risk.Refresh();
   g_trades.ManageOpenPositions();
   if(InpCloseOnLossLimit && g_risk.IsLocked())
      g_trades.CloseEAPositions();
   if(g_run_state != EA_STATE_RUNNING || !g_signals.IsNewM5Bar())
      return;

   SignalSnapshot signal;
   if(!g_signals.Evaluate(signal))
     {
      signal.reason = signal.reason == "" ? "Signal data unavailable" : signal.reason;
      g_last_signal = signal;
      g_have_signal = true;
      g_log.LogSignal(signal, signal.entry_reference, 0.0, 0.0, 0.0,
                      InpRiskPerTradePercent, 0, 0, signal.reason, "UNFILTERED");
      if(InpDebugLog)
         Print("No trade: ", signal.reason);
      return;
     }

   g_last_signal = signal;
   g_have_signal = true;
   if(signal.reason != "Qualified")
     {
      g_log.LogSignal(signal, signal.entry_reference, 0.0, 0.0, 0.0,
                      InpRiskPerTradePercent, 0, 0, signal.reason, "UNFILTERED");
      if(InpDebugLog)
         Print("No trade: ", signal.reason, " score=", signal.score);
      return;
     }

   string gate_reason = "";
   if(!g_risk.CanTrade(gate_reason))
     {
      g_log.LogSignal(signal, signal.entry_reference, 0.0, 0.0, 0.0,
                      InpRiskPerTradePercent, 0, 0, gate_reason, "UNFILTERED");
      if(InpDebugLog)
         Print("Risk manager rejected setup: ", gate_reason);
      return;
     }

   string execution_reason = "";
   bool submitted = g_trades.Submit(signal, g_risk, execution_reason);
   if(submitted)
      g_risk.RecordExecutionResult(true);
   else if(g_trades.LastRetcode() != 0)
      g_risk.RecordExecutionResult(false);
   g_log.LogSignal(signal,
                   g_trades.LastEntry(),
                   g_trades.LastStop(),
                   g_trades.LastTarget(),
                   g_trades.LastVolume(),
                   InpRiskPerTradePercent,
                   (int)g_trades.LastRetcode(),
                   g_trades.LastPositionId(),
                   execution_reason,
                   "UNFILTERED");
   if(submitted)
      Print("Order confirmed: ", signal.direction > 0 ? "BUY" : "SELL",
            " volume=", DoubleToString(g_trades.LastVolume(), 2),
            " entry=", DoubleToString(g_trades.LastEntry(), (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS)),
            " SL=", DoubleToString(g_trades.LastStop(), (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS)),
            " TP=", DoubleToString(g_trades.LastTarget(), (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS)));
   else if(InpDebugLog)
      Print("Execution rejected: ", execution_reason);
  }

void OnTimer(void)
  {
   if(g_ready)
      RenderDashboard();
  }

void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
  {
   ENUM_DASH_ACTION action = g_dashboard.HandleEvent(id, lparam, sparam);
   if(action != DASH_ACTION_NONE)
      HandleDashboardAction(action);
   else if(id == CHARTEVENT_OBJECT_CLICK || id == CHARTEVENT_KEYDOWN)
      RenderDashboard();
  }

void OnTradeTransaction(const MqlTradeTransaction &transaction,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(transaction.type != TRADE_TRANSACTION_DEAL_ADD || transaction.deal == 0)
      return;
   g_risk.OnDeal(transaction.deal);
   g_log.LogTransaction(transaction, InpMagicNumber, _Symbol, "TrendPullback", "UNFILTERED");
   if(InpDebugLog)
      Print("Trade transaction deal=", transaction.deal,
            " request retcode=", result.retcode,
            " ", result.comment);
  }
