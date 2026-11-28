#ifndef XAUUSD_DECISION_LOG_MQH
#define XAUUSD_DECISION_LOG_MQH

#include <XAUUSD/MarketSignals.mqh>

#define XAU_LOG_FIELD_COUNT 35

class DecisionLog
  {
private:
   string m_file_name;
   string m_symbol;
   ulong  m_magic;

   string CsvCell(string value)
     {
      StringReplace(value, "\r", " ");
      StringReplace(value, "\n", " ");
      StringReplace(value, "\"", "\"\"");
      return "\"" + value + "\"";
     }

   void WriteRow(const int handle, string &fields[])
     {
      if(ArraySize(fields) != XAU_LOG_FIELD_COUNT)
         return;
      string row = "";
      for(int i = 0; i < ArraySize(fields); i++)
        {
         if(i > 0)
            row += ",";
         row += CsvCell(fields[i]);
        }
      FileWriteString(handle, row + "\r\n");
     }

   void ClearRow(string &fields[])
     {
      ArrayResize(fields, XAU_LOG_FIELD_COUNT);
      for(int i = 0; i < ArraySize(fields); i++)
         fields[i] = "";
     }

   void WriteHeader(const int handle)
     {
      string fields[];
      ClearRow(fields);
      fields[0] = "row_type";
      fields[1] = "timestamp";
      fields[2] = "symbol";
      fields[3] = "magic";
      fields[4] = "strategy";
      fields[5] = "direction";
      fields[6] = "regime";
      fields[7] = "score";
      fields[8] = "trend_score";
      fields[9] = "momentum_score";
      fields[10] = "pullback_score";
      fields[11] = "structure_score";
      fields[12] = "volatility_score";
      fields[13] = "execution_score";
      fields[14] = "atr_ratio";
      fields[15] = "spread_points";
      fields[16] = "spread_price";
      fields[17] = "atr";
      fields[18] = "entry_price";
      fields[19] = "stop_loss";
      fields[20] = "take_profit";
      fields[21] = "volume";
      fields[22] = "risk_pct";
      fields[23] = "reward_risk";
      fields[24] = "rejection_reason";
      fields[25] = "retcode";
      fields[26] = "position_id";
      fields[27] = "deal_entry";
      fields[28] = "deal_reason";
      fields[29] = "profit";
      fields[30] = "commission";
      fields[31] = "swap";
      fields[32] = "fee";
      fields[33] = "net";
      fields[34] = "session";
      WriteRow(handle, fields);
     }

   int OpenForAppend(void)
     {
      int handle = FileOpen(m_file_name,
                            FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
      if(handle == INVALID_HANDLE)
         return INVALID_HANDLE;
      if(FileSize(handle) == 0)
         WriteHeader(handle);
      FileSeek(handle, 0, SEEK_END);
      return handle;
     }

public:
   DecisionLog(void)
     {
      m_file_name = "";
      m_symbol = "";
      m_magic = 0;
     }

   bool Init(const string symbol, const ulong magic)
     {
      m_symbol = symbol;
      m_magic = magic;
      m_file_name = StringFormat("XAUUSD_Scalper_%I64d_%I64u.csv",
                                 AccountInfoInteger(ACCOUNT_LOGIN), magic);
      int handle = OpenForAppend();
      if(handle == INVALID_HANDLE)
         return false;
      FileFlush(handle);
      FileClose(handle);
      return true;
     }

   void LogSignal(const SignalSnapshot &signal,
                  const double entry,
                  const double stop,
                  const double target,
                  const double volume,
                  const double risk_pct,
                  const int retcode,
                  const long position_id,
                  const string rejection,
                  const string session_label)
     {
      int handle = OpenForAppend();
      if(handle == INVALID_HANDLE)
        {
         Print("Decision log unavailable: ", m_file_name, " error=", GetLastError());
         return;
        }
      int digits = (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS);
      double rr = 0.0;
      if(entry > 0.0 && stop > 0.0 && target > 0.0 && MathAbs(entry - stop) > 0.0)
         rr = MathAbs(target - entry) / MathAbs(entry - stop);
      string direction = signal.direction > 0 ? "BUY" :
                         (signal.direction < 0 ? "SELL" : "NONE");
      string fields[];
      ClearRow(fields);
      fields[0] = "SIGNAL";
      fields[1] = TimeToString(TimeTradeServer(), TIME_DATE | TIME_SECONDS);
      fields[2] = m_symbol;
      fields[3] = (string)m_magic;
      fields[4] = "TrendPullback";
      fields[5] = direction;
      fields[6] = XauRegimeName(signal.regime);
      fields[7] = IntegerToString(signal.score);
      fields[8] = IntegerToString(signal.trend_score);
      fields[9] = IntegerToString(signal.momentum_score);
      fields[10] = IntegerToString(signal.pullback_score);
      fields[11] = IntegerToString(signal.structure_score);
      fields[12] = IntegerToString(signal.volatility_score);
      fields[13] = IntegerToString(signal.execution_score);
      fields[14] = DoubleToString(signal.atr_ratio, 4);
      fields[15] = DoubleToString(signal.spread_points, 2);
      fields[16] = DoubleToString(signal.spread_price, digits);
      fields[17] = DoubleToString(signal.atr, digits);
      fields[18] = DoubleToString(entry, digits);
      fields[19] = DoubleToString(stop, digits);
      fields[20] = DoubleToString(target, digits);
      fields[21] = DoubleToString(volume, 8);
      fields[22] = DoubleToString(risk_pct, 4);
      fields[23] = DoubleToString(rr, 3);
      fields[24] = rejection;
      fields[25] = IntegerToString(retcode);
      fields[26] = (string)position_id;
      fields[34] = session_label;
      WriteRow(handle, fields);
      FileFlush(handle);
      FileClose(handle);
     }

   void LogEvent(const string &event_name,
                 const string &details,
                 const int retcode,
                 const string &session_label)
     {
      int handle = OpenForAppend();
      if(handle == INVALID_HANDLE)
         return;
      string fields[];
      ClearRow(fields);
      fields[0] = "EVENT";
      fields[1] = TimeToString(TimeTradeServer(), TIME_DATE | TIME_SECONDS);
      fields[2] = m_symbol;
      fields[3] = (string)m_magic;
      fields[4] = "Control";
      fields[5] = event_name;
      fields[24] = details;
      fields[25] = IntegerToString(retcode);
      fields[34] = session_label;
      WriteRow(handle, fields);
      FileFlush(handle);
      FileClose(handle);
     }

   void LogTransaction(const MqlTradeTransaction &transaction,
                       const ulong magic,
                       const string symbol,
                       const string strategy,
                       const string session_label)
     {
      if(transaction.type != TRADE_TRANSACTION_DEAL_ADD || transaction.deal == 0 ||
         !HistoryDealSelect(transaction.deal))
         return;
      ulong deal = transaction.deal;
      if((ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != magic ||
         HistoryDealGetString(deal, DEAL_SYMBOL) != symbol)
         return;
      int handle = OpenForAppend();
      if(handle == INVALID_HANDLE)
        {
         Print("Transaction log unavailable: ", m_file_name, " error=", GetLastError());
         return;
        }
      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      ENUM_DEAL_TYPE type = (ENUM_DEAL_TYPE)HistoryDealGetInteger(deal, DEAL_TYPE);
      ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal, DEAL_ENTRY);
      ENUM_DEAL_REASON reason = (ENUM_DEAL_REASON)HistoryDealGetInteger(deal, DEAL_REASON);
      double profit = HistoryDealGetDouble(deal, DEAL_PROFIT);
      double commission = HistoryDealGetDouble(deal, DEAL_COMMISSION);
      double swap = HistoryDealGetDouble(deal, DEAL_SWAP);
      double fee = HistoryDealGetDouble(deal, DEAL_FEE);
      string fields[];
      ClearRow(fields);
      fields[0] = "DEAL";
      fields[1] = TimeToString((datetime)HistoryDealGetInteger(deal, DEAL_TIME), TIME_DATE | TIME_SECONDS);
      fields[2] = symbol;
      fields[3] = (string)magic;
      fields[4] = strategy;
      fields[5] = type == DEAL_TYPE_BUY ? "BUY" : (type == DEAL_TYPE_SELL ? "SELL" : "OTHER");
      MqlTick tick;
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      if(SymbolInfoTick(symbol, tick) && point > 0.0 && tick.ask >= tick.bid)
        {
         fields[15] = DoubleToString((tick.ask - tick.bid) / point, 2);
         fields[16] = DoubleToString(tick.ask - tick.bid, digits);
        }
      fields[18] = DoubleToString(HistoryDealGetDouble(deal, DEAL_PRICE), digits);
      fields[19] = DoubleToString(HistoryDealGetDouble(deal, DEAL_SL), digits);
      fields[20] = DoubleToString(HistoryDealGetDouble(deal, DEAL_TP), digits);
      fields[21] = DoubleToString(HistoryDealGetDouble(deal, DEAL_VOLUME), 8);
      fields[25] = "";
      fields[26] = (string)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
      fields[27] = EnumToString(entry);
      fields[28] = EnumToString(reason);
      fields[29] = DoubleToString(profit, 2);
      fields[30] = DoubleToString(commission, 2);
      fields[31] = DoubleToString(swap, 2);
      fields[32] = DoubleToString(fee, 2);
      fields[33] = DoubleToString(profit + commission + swap + fee, 2);
      fields[34] = session_label;
      WriteRow(handle, fields);
      FileFlush(handle);
      FileClose(handle);
     }

   string FileName(void) { return m_file_name; }
  };

#endif // XAUUSD_DECISION_LOG_MQH
