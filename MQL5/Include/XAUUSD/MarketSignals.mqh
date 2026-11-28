#ifndef XAUUSD_MARKET_SIGNALS_MQH
#define XAUUSD_MARKET_SIGNALS_MQH

enum ENUM_XAU_REGIME
  {
   XAU_REGIME_UNCERTAIN = 0,
   XAU_REGIME_TREND_UP,
   XAU_REGIME_TREND_DOWN,
   XAU_REGIME_RANGING,
   XAU_REGIME_LOW_VOLATILITY,
   XAU_REGIME_HIGH_VOLATILITY
  };

struct SignalSnapshot
  {
   datetime          bar_time;
   ENUM_XAU_REGIME   regime;
   int               direction;
   bool              trend_aligned;
   bool              momentum_confirmed;
   bool              pullback_confirmed;
   bool              structure_supports;
   bool              volatility_suitable;
   bool              execution_suitable;
   int               trend_score;
   int               momentum_score;
   int               pullback_score;
   int               structure_score;
   int               volatility_score;
   int               execution_score;
   int               score;
   double            atr;
   double            atr_ratio;
   double            spread_price;
   double            spread_points;
   double            entry_reference;
   string            reason;
  };

int CalculateOpportunityScore(const bool trend,
                               const bool momentum,
                               const bool pullback,
                               const bool structure,
                               const bool volatility,
                               const bool execution)
  {
   int score = 0;
   if(trend)      score += 25;
   if(momentum)   score += 20;
   if(pullback)   score += 20;
   if(structure)  score += 15;
   if(volatility) score += 10;
   if(execution)  score += 10;
   return score;
  }

int CalculateWeightedOpportunityScore(const bool trend,
                                      const bool momentum,
                                      const bool pullback,
                                      const bool structure,
                                      const bool volatility,
                                      const bool execution,
                                      const int trend_weight,
                                      const int momentum_weight,
                                      const int pullback_weight,
                                      const int structure_weight,
                                      const int volatility_weight,
                                      const int execution_weight)
  {
   int score = 0;
   if(trend)      score += trend_weight;
   if(momentum)   score += momentum_weight;
   if(pullback)   score += pullback_weight;
   if(structure)  score += structure_weight;
   if(volatility) score += volatility_weight;
   if(execution)  score += execution_weight;
   return score;
  }

bool IsQuoteFresh(const datetime quote_time,
                  const datetime now,
                  const int max_age_seconds)
  {
   if(quote_time <= 0 || now <= 0 || max_age_seconds < 0 || quote_time > now)
      return false;
   return ((now - quote_time) <= max_age_seconds);
  }

string XauRegimeName(const ENUM_XAU_REGIME regime)
  {
   switch(regime)
     {
      case XAU_REGIME_TREND_UP:        return "TREND UP";
      case XAU_REGIME_TREND_DOWN:      return "TREND DOWN";
      case XAU_REGIME_RANGING:         return "RANGING";
      case XAU_REGIME_LOW_VOLATILITY:  return "LOW VOL";
      case XAU_REGIME_HIGH_VOLATILITY: return "HIGH VOL";
      default:                         return "UNCERTAIN";
     }
  }

class MarketSignals
  {
private:
   string   m_symbol;
   int      m_h1_fast;
   int      m_h1_slow;
   int      m_m15_ema;
   int      m_m15_rsi;
   int      m_m5_ema;
   int      m_m5_atr;
   datetime m_last_m5_bar;
   double   m_max_spread_points;
   double   m_max_spread_atr_ratio;
   double   m_min_atr_ratio;
   double   m_max_atr_ratio;
   int      m_min_score;
   int      m_trend_weight;
   int      m_momentum_weight;
   int      m_pullback_weight;
   int      m_structure_weight;
   int      m_volatility_weight;
   int      m_execution_weight;

   bool ReadBuffer(const int handle,
                   const int buffer_index,
                   const int start_shift,
                   const int count,
                   double &values[])
     {
      if(handle == INVALID_HANDLE || count <= 0)
         return false;
      ArrayResize(values, count);
      ArraySetAsSeries(values, true);
      return (CopyBuffer(handle, buffer_index, start_shift, count, values) == count);
     }

   bool ReadRates(const ENUM_TIMEFRAMES timeframe,
                  const int count,
                  MqlRates &rates[])
     {
      if(count <= 0)
         return false;
      ArrayResize(rates, count);
      ArraySetAsSeries(rates, true);
      return (CopyRates(m_symbol, timeframe, 1, count, rates) == count);
     }

   bool H1Structure(const MqlRates &rates[], const int direction)
     {
      if(ArraySize(rates) < 4 || (direction != 1 && direction != -1))
         return false;
      double recent_high = MathMax(rates[0].high, rates[1].high);
      double older_high  = MathMax(rates[2].high, rates[3].high);
      double recent_low  = MathMin(rates[0].low, rates[1].low);
      double older_low   = MathMin(rates[2].low, rates[3].low);
      if(direction > 0)
         return (recent_high > older_high && recent_low > older_low);
      return (recent_high < older_high && recent_low < older_low);
     }

   bool M5Pullback(const MqlRates &rates[],
                   const double &ema[],
                   const double atr,
                   const int direction)
     {
      if(ArraySize(rates) < 4 || ArraySize(ema) < 4 || atr <= 0.0)
         return false;
      double tolerance = atr * 0.15;
      bool touched = false;
      for(int i = 1; i <= 3; i++)
        {
         if(rates[i].low <= ema[i] + tolerance &&
            rates[i].high >= ema[i] - tolerance)
           {
            touched = true;
            break;
           }
        }
      if(!touched)
         return false;

      double candle_range = rates[0].high - rates[0].low;
      double candle_body  = MathAbs(rates[0].close - rates[0].open);
      if(candle_range <= 0.0 || candle_range > atr * 1.50 || candle_body > atr * 1.20)
         return false;
      if(direction > 0)
         return (rates[0].close > rates[0].open &&
                 rates[0].close > rates[1].high &&
                 rates[0].close >= ema[0] &&
                 rates[0].close - ema[0] <= atr * 0.80);
      return (rates[0].close < rates[0].open &&
              rates[0].close < rates[1].low &&
              rates[0].close <= ema[0] &&
              ema[0] - rates[0].close <= atr * 0.80);
     }

   string RejectionReason(const SignalSnapshot &out)
     {
      if(out.direction == 0)
         return "No aligned higher-timeframe trend";
      if(!out.structure_supports)
         return "H1 swing structure is not supportive";
      if(!out.momentum_confirmed)
         return "M15 momentum is not confirmed";
      if(!out.pullback_confirmed)
         return "No valid M5 pullback continuation";
      if(!out.volatility_suitable)
         return "Volatility outside configured range";
      if(!out.execution_suitable)
         return "Spread or quote quality outside limits";
      if(out.score < m_min_score)
         return "Opportunity score below minimum";
      return "Qualified";
     }

public:
   MarketSignals(void)
     {
      m_symbol = "";
      m_h1_fast = INVALID_HANDLE;
      m_h1_slow = INVALID_HANDLE;
      m_m15_ema = INVALID_HANDLE;
      m_m15_rsi = INVALID_HANDLE;
      m_m5_ema = INVALID_HANDLE;
      m_m5_atr = INVALID_HANDLE;
      m_last_m5_bar = 0;
      m_max_spread_points = 120.0;
      m_max_spread_atr_ratio = 0.12;
      m_min_atr_ratio = 0.55;
      m_max_atr_ratio = 1.80;
      m_min_score = 85;
      m_trend_weight = 25;
      m_momentum_weight = 20;
      m_pullback_weight = 20;
      m_structure_weight = 15;
      m_volatility_weight = 10;
      m_execution_weight = 10;
     }

   bool Init(const string symbol,
             const double max_spread_points,
             const double max_spread_atr_ratio,
             const double min_atr_ratio,
             const double max_atr_ratio,
             const int min_score,
             const int trend_weight,
             const int momentum_weight,
             const int pullback_weight,
             const int structure_weight,
             const int volatility_weight,
             const int execution_weight)
     {
      m_symbol = symbol;
      m_max_spread_points = max_spread_points;
      m_max_spread_atr_ratio = max_spread_atr_ratio;
      m_min_atr_ratio = min_atr_ratio;
      m_max_atr_ratio = max_atr_ratio;
      m_min_score = min_score;
      m_trend_weight = trend_weight;
      m_momentum_weight = momentum_weight;
      m_pullback_weight = pullback_weight;
      m_structure_weight = structure_weight;
      m_volatility_weight = volatility_weight;
      m_execution_weight = execution_weight;
      m_h1_fast = iMA(m_symbol, PERIOD_H1, 20, 0, MODE_EMA, PRICE_CLOSE);
      m_h1_slow = iMA(m_symbol, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);
      m_m15_ema = iMA(m_symbol, PERIOD_M15, 20, 0, MODE_EMA, PRICE_CLOSE);
      m_m15_rsi = iRSI(m_symbol, PERIOD_M15, 14, PRICE_CLOSE);
      m_m5_ema = iMA(m_symbol, PERIOD_M5, 20, 0, MODE_EMA, PRICE_CLOSE);
      m_m5_atr = iATR(m_symbol, PERIOD_M5, 14);
      if(m_h1_fast == INVALID_HANDLE || m_h1_slow == INVALID_HANDLE ||
         m_m15_ema == INVALID_HANDLE || m_m15_rsi == INVALID_HANDLE ||
         m_m5_ema == INVALID_HANDLE || m_m5_atr == INVALID_HANDLE)
        {
         Release();
         return false;
        }
      // Allow delayed broker history synchronization; Evaluate() rejects missing bars
      // safely, while IsNewM5Bar() begins once a valid closed bar arrives.
      m_last_m5_bar = iTime(m_symbol, PERIOD_M5, 0);
      return true;
     }

   void Release(void)
     {
      if(m_h1_fast != INVALID_HANDLE) IndicatorRelease(m_h1_fast);
      if(m_h1_slow != INVALID_HANDLE) IndicatorRelease(m_h1_slow);
      if(m_m15_ema != INVALID_HANDLE) IndicatorRelease(m_m15_ema);
      if(m_m15_rsi != INVALID_HANDLE) IndicatorRelease(m_m15_rsi);
      if(m_m5_ema != INVALID_HANDLE) IndicatorRelease(m_m5_ema);
      if(m_m5_atr != INVALID_HANDLE) IndicatorRelease(m_m5_atr);
      m_h1_fast = INVALID_HANDLE;
      m_h1_slow = INVALID_HANDLE;
      m_m15_ema = INVALID_HANDLE;
      m_m15_rsi = INVALID_HANDLE;
      m_m5_ema = INVALID_HANDLE;
      m_m5_atr = INVALID_HANDLE;
     }

   bool IsNewM5Bar(void)
     {
      datetime current_bar = iTime(m_symbol, PERIOD_M5, 0);
      if(current_bar <= 0 || current_bar == m_last_m5_bar)
         return false;
      m_last_m5_bar = current_bar;
      return true;
     }

   bool Evaluate(SignalSnapshot &out)
     {
      out.bar_time = 0;
      out.regime = XAU_REGIME_UNCERTAIN;
      out.direction = 0;
      out.trend_aligned = false;
      out.momentum_confirmed = false;
      out.pullback_confirmed = false;
      out.structure_supports = false;
      out.volatility_suitable = false;
      out.execution_suitable = false;
      out.trend_score = 0;
      out.momentum_score = 0;
      out.pullback_score = 0;
      out.structure_score = 0;
      out.volatility_score = 0;
      out.execution_score = 0;
      out.score = 0;
      out.atr = 0.0;
      out.atr_ratio = 0.0;
      out.spread_price = 0.0;
      out.spread_points = 0.0;
      out.entry_reference = 0.0;
      out.reason = "Indicator history unavailable";
      out.bar_time = iTime(m_symbol, PERIOD_M5, 1);

      double h1_fast[], h1_slow[], m15_ema[], rsi[], m5_ema[], atr_values[];
      MqlRates h1_rates[], m15_rates[], m5_rates[];
      if(!ReadBuffer(m_h1_fast, 0, 1, 4, h1_fast) ||
         !ReadBuffer(m_h1_slow, 0, 1, 2, h1_slow) ||
         !ReadBuffer(m_m15_ema, 0, 1, 2, m15_ema) ||
         !ReadBuffer(m_m15_rsi, 0, 1, 2, rsi) ||
         !ReadBuffer(m_m5_ema, 0, 1, 5, m5_ema) ||
         !ReadBuffer(m_m5_atr, 0, 1, 20, atr_values) ||
         !ReadRates(PERIOD_H1, 5, h1_rates) ||
         !ReadRates(PERIOD_M15, 3, m15_rates) ||
         !ReadRates(PERIOD_M5, 5, m5_rates))
         return false;

      MqlTick tick;
      if(!SymbolInfoTick(m_symbol, tick) || tick.ask <= 0.0 || tick.bid <= 0.0 ||
         tick.ask < tick.bid || !IsQuoteFresh(tick.time, TimeTradeServer(), 30))
        {
         out.reason = "Missing, invalid, or stale quote";
         return false;
        }

      double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      if(point <= 0.0)
        {
         out.reason = "Invalid symbol point size";
         return false;
        }
      out.spread_price = tick.ask - tick.bid;
      out.spread_points = out.spread_price / point;
      out.atr = atr_values[0];
      out.entry_reference = (tick.ask + tick.bid) * 0.5;
      if(out.atr <= 0.0)
        {
         out.reason = "Invalid M5 ATR";
         return false;
        }

      double atr_average = 0.0;
      for(int i = 0; i < ArraySize(atr_values); i++)
         atr_average += atr_values[i];
      atr_average /= ArraySize(atr_values);
      if(atr_average <= 0.0)
        {
         out.reason = "Invalid ATR history";
         return false;
        }
      out.atr_ratio = out.atr / atr_average;
      out.volatility_suitable = (out.atr_ratio >= m_min_atr_ratio &&
                                 out.atr_ratio <= m_max_atr_ratio);
      out.execution_suitable = (out.spread_points <= m_max_spread_points &&
                                out.spread_price / out.atr <= m_max_spread_atr_ratio);

      bool bullish_ema = (h1_fast[0] > h1_slow[0] && h1_fast[0] > h1_fast[3]);
      bool bearish_ema = (h1_fast[0] < h1_slow[0] && h1_fast[0] < h1_fast[3]);
      int trend_direction = bullish_ema ? 1 : (bearish_ema ? -1 : 0);
      out.trend_aligned = (trend_direction != 0);
      out.direction = trend_direction;
      out.structure_supports = H1Structure(h1_rates, trend_direction);
      if(trend_direction > 0)
         out.momentum_confirmed = (rsi[0] >= 52.0 &&
                                   m15_rates[0].close > m15_ema[0] &&
                                   m15_rates[0].close >= m15_rates[1].close);
      else if(trend_direction < 0)
         out.momentum_confirmed = (rsi[0] <= 48.0 &&
                                   m15_rates[0].close < m15_ema[0] &&
                                   m15_rates[0].close <= m15_rates[1].close);
      out.pullback_confirmed = M5Pullback(m5_rates, m5_ema, out.atr, trend_direction);

      out.trend_score = out.trend_aligned ? m_trend_weight : 0;
      out.momentum_score = out.momentum_confirmed ? m_momentum_weight : 0;
      out.pullback_score = out.pullback_confirmed ? m_pullback_weight : 0;
      out.structure_score = out.structure_supports ? m_structure_weight : 0;
      out.volatility_score = out.volatility_suitable ? m_volatility_weight : 0;
      out.execution_score = out.execution_suitable ? m_execution_weight : 0;
      out.score = CalculateWeightedOpportunityScore(out.trend_aligned,
                                                     out.momentum_confirmed,
                                                     out.pullback_confirmed,
                                                     out.structure_supports,
                                                     out.volatility_suitable,
                                                     out.execution_suitable,
                                                     m_trend_weight,
                                                     m_momentum_weight,
                                                     m_pullback_weight,
                                                     m_structure_weight,
                                                     m_volatility_weight,
                                                     m_execution_weight);

      if(!out.volatility_suitable)
         out.regime = out.atr_ratio < m_min_atr_ratio ?
                      XAU_REGIME_LOW_VOLATILITY : XAU_REGIME_HIGH_VOLATILITY;
      else if(trend_direction > 0)
         out.regime = XAU_REGIME_TREND_UP;
      else if(trend_direction < 0)
         out.regime = XAU_REGIME_TREND_DOWN;
      else
        {
         double average_h1_range = 0.0;
         for(int i = 0; i < 4; i++)
            average_h1_range += h1_rates[i].high - h1_rates[i].low;
         average_h1_range /= 4.0;
         bool compressed = average_h1_range > 0.0 &&
                           MathAbs(h1_fast[0] - h1_slow[0]) <= average_h1_range * 0.10 &&
                           MathAbs(h1_fast[0] - h1_fast[3]) <= average_h1_range * 0.10;
         out.regime = compressed ? XAU_REGIME_RANGING : XAU_REGIME_UNCERTAIN;
        }

      out.reason = RejectionReason(out);
      return true;
     }
  };

#endif // XAUUSD_MARKET_SIGNALS_MQH
