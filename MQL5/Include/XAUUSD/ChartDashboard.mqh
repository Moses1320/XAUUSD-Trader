#ifndef XAUUSD_CHART_DASHBOARD_MQH
#define XAUUSD_CHART_DASHBOARD_MQH

enum ENUM_EA_RUN_STATE
  {
   EA_STATE_RUNNING = 0,
   EA_STATE_PAUSED,
   EA_STATE_STOPPED
  };

enum ENUM_DASH_ACTION
  {
   DASH_ACTION_NONE = 0,
   DASH_ACTION_START,
   DASH_ACTION_PAUSE,
   DASH_ACTION_RESUME,
   DASH_ACTION_STOP,
   DASH_ACTION_CLOSE_POSITIONS,
   DASH_ACTION_CLOSE_ALL
  };

class ChartDashboard
  {
private:
   long               m_chart_id;
   string             m_prefix;
   ENUM_EA_RUN_STATE  m_state;
   ENUM_DASH_ACTION   m_pending_confirmation;
   uint               m_confirmation_deadline;
   string             m_message;
   datetime           m_message_until;
   bool               m_initialized;

   bool CreatePanel(void)
     {
      string name = m_prefix + "PANEL";
      if(ObjectFind(m_chart_id, name) < 0 &&
         !ObjectCreate(m_chart_id, name, OBJ_RECTANGLE_LABEL, 0, 0, 0))
         return false;
      ObjectSetInteger(m_chart_id, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(m_chart_id, name, OBJPROP_XDISTANCE, 10);
      ObjectSetInteger(m_chart_id, name, OBJPROP_YDISTANCE, 10);
      ObjectSetInteger(m_chart_id, name, OBJPROP_XSIZE, 350);
      ObjectSetInteger(m_chart_id, name, OBJPROP_YSIZE, 345);
      ObjectSetInteger(m_chart_id, name, OBJPROP_BGCOLOR, C'24,29,34');
      ObjectSetInteger(m_chart_id, name, OBJPROP_COLOR, C'77,88,98');
      ObjectSetInteger(m_chart_id, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(m_chart_id, name, OBJPROP_BACK, false);
      ObjectSetInteger(m_chart_id, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(m_chart_id, name, OBJPROP_HIDDEN, true);
      return true;
     }

   bool CreateLabel(const int index)
     {
      string name = m_prefix + "LINE_" + IntegerToString(index);
      if(ObjectFind(m_chart_id, name) >= 0)
         return true;
      if(!ObjectCreate(m_chart_id, name, OBJ_LABEL, 0, 0, 0))
         return false;
      ObjectSetInteger(m_chart_id, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(m_chart_id, name, OBJPROP_XDISTANCE, 20);
      ObjectSetInteger(m_chart_id, name, OBJPROP_YDISTANCE, 18 + index * 17);
      ObjectSetInteger(m_chart_id, name, OBJPROP_COLOR, clrWhiteSmoke);
      ObjectSetInteger(m_chart_id, name, OBJPROP_FONTSIZE, 9);
      ObjectSetString(m_chart_id, name, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(m_chart_id, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(m_chart_id, name, OBJPROP_HIDDEN, true);
      return true;
     }

   bool CreateButton(const string key,
                     const string label,
                     const int x,
                     const int y,
                     const int width,
                     const color background,
                     const bool enabled)
     {
      string name = m_prefix + "BTN_" + key;
      if(ObjectFind(m_chart_id, name) < 0)
        {
         if(!ObjectCreate(m_chart_id, name, OBJ_BUTTON, 0, 0, 0))
            return false;
         ObjectSetInteger(m_chart_id, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(m_chart_id, name, OBJPROP_XDISTANCE, x);
         ObjectSetInteger(m_chart_id, name, OBJPROP_YDISTANCE, y);
         ObjectSetInteger(m_chart_id, name, OBJPROP_XSIZE, width);
         ObjectSetInteger(m_chart_id, name, OBJPROP_YSIZE, 24);
         ObjectSetInteger(m_chart_id, name, OBJPROP_FONTSIZE, 8);
         ObjectSetString(m_chart_id, name, OBJPROP_FONT, "Arial");
         ObjectSetInteger(m_chart_id, name, OBJPROP_HIDDEN, true);
         ObjectSetInteger(m_chart_id, name, OBJPROP_STATE, false);
        }
      ObjectSetString(m_chart_id, name, OBJPROP_TEXT, label);
      ObjectSetInteger(m_chart_id, name, OBJPROP_BGCOLOR, background);
      ObjectSetInteger(m_chart_id, name, OBJPROP_COLOR, enabled ? clrWhite : clrSilver);
      ObjectSetInteger(m_chart_id, name, OBJPROP_BORDER_COLOR, C'92,103,112');
      ObjectSetInteger(m_chart_id, name, OBJPROP_SELECTABLE, enabled);
      ObjectSetInteger(m_chart_id, name, OBJPROP_STATE, false);
      return true;
     }

   ENUM_DASH_ACTION ActionForKey(const string key)
     {
      if(key == "START") return DASH_ACTION_START;
      if(key == "PAUSE") return DASH_ACTION_PAUSE;
      if(key == "RESUME") return DASH_ACTION_RESUME;
      if(key == "STOP") return DASH_ACTION_STOP;
      if(key == "CLOSE_POSITIONS") return DASH_ACTION_CLOSE_POSITIONS;
      if(key == "CLOSE_ALL") return DASH_ACTION_CLOSE_ALL;
      return DASH_ACTION_NONE;
     }

   bool ActionEnabled(const ENUM_DASH_ACTION action)
     {
      if(action == DASH_ACTION_START) return (m_state == EA_STATE_STOPPED);
      if(action == DASH_ACTION_PAUSE) return (m_state == EA_STATE_RUNNING);
      if(action == DASH_ACTION_RESUME) return (m_state == EA_STATE_PAUSED);
      if(action == DASH_ACTION_STOP) return (m_state != EA_STATE_STOPPED);
      return (action == DASH_ACTION_CLOSE_POSITIONS || action == DASH_ACTION_CLOSE_ALL);
     }

   ENUM_DASH_ACTION ConfirmOrRequest(const ENUM_DASH_ACTION action)
     {
      if(action != DASH_ACTION_CLOSE_POSITIONS && action != DASH_ACTION_CLOSE_ALL)
         return action;
      uint now = GetTickCount();
      if(m_pending_confirmation == action && now <= m_confirmation_deadline)
        {
         m_pending_confirmation = DASH_ACTION_NONE;
         m_message = "Close command confirmed";
         m_message_until = TimeTradeServer() + 4;
         return action;
        }
      m_pending_confirmation = action;
      m_confirmation_deadline = now + 5000;
      m_message = action == DASH_ACTION_CLOSE_ALL ?
                  "Confirm CLOSE ALL EA TRADES within 5 seconds" :
                  "Confirm CLOSE EA POSITIONS within 5 seconds";
      m_message_until = TimeTradeServer() + 6;
      return DASH_ACTION_NONE;
     }

   ENUM_DASH_ACTION HandleKey(const long key_code)
     {
      if(key_code == 83 || key_code == 115)
         return ActionEnabled(DASH_ACTION_START) ? DASH_ACTION_START : DASH_ACTION_NONE; // S
      if(key_code == 80 || key_code == 112)
         return ActionEnabled(DASH_ACTION_PAUSE) ? DASH_ACTION_PAUSE : DASH_ACTION_NONE; // P
      if(key_code == 82 || key_code == 114)
         return ActionEnabled(DASH_ACTION_RESUME) ? DASH_ACTION_RESUME : DASH_ACTION_NONE; // R
      if(key_code == 84 || key_code == 116)
         return ActionEnabled(DASH_ACTION_STOP) ? DASH_ACTION_STOP : DASH_ACTION_NONE; // T
      if(key_code == 67 || key_code == 99)
         return ConfirmOrRequest(DASH_ACTION_CLOSE_POSITIONS); // C twice
      if(key_code == 65 || key_code == 97)
         return ConfirmOrRequest(DASH_ACTION_CLOSE_ALL); // A twice
      return DASH_ACTION_NONE;
     }

public:
   ChartDashboard(void)
     {
      m_chart_id = 0;
      m_prefix = "XAU_SCALPER_";
      m_state = EA_STATE_PAUSED;
      m_pending_confirmation = DASH_ACTION_NONE;
      m_confirmation_deadline = 0;
      m_message = "";
      m_message_until = 0;
       m_initialized = false;
     }

   bool Init(const long chart_id, const ENUM_EA_RUN_STATE start_state)
     {
      m_chart_id = chart_id;
      m_state = start_state;
      if(!CreatePanel())
         return false;
      for(int i = 0; i < 14; i++)
         if(!CreateLabel(i))
           {
            Destroy();
            return false;
           }
      bool buttons_ok = true;
      buttons_ok = CreateButton("START", "START", 18, 260, 100, C'40,90,64', true) && buttons_ok;
      buttons_ok = CreateButton("PAUSE", "PAUSE", 125, 260, 100, C'106,78,35', true) && buttons_ok;
      buttons_ok = CreateButton("RESUME", "RESUME", 232, 260, 100, C'40,90,64', true) && buttons_ok;
      buttons_ok = CreateButton("STOP", "STOP", 18, 290, 100, C'105,48,48', true) && buttons_ok;
      buttons_ok = CreateButton("CLOSE_POSITIONS", "CLOSE POSITIONS", 125, 290, 100, C'67,74,81', true) && buttons_ok;
      buttons_ok = CreateButton("CLOSE_ALL", "CLOSE ALL EA", 232, 290, 100, C'105,48,48', true) && buttons_ok;
      if(!buttons_ok)
        {
         Destroy();
         return false;
        }
      m_initialized = true;
      ChartRedraw(m_chart_id);
      return true;
     }

   void SetState(const ENUM_EA_RUN_STATE state) { m_state = state; }

   void SetMessage(const string message)
     {
      m_message = message;
      m_message_until = TimeTradeServer() + 5;
     }

   void Render(const string &lines[], const int requested_count)
     {
      if(!m_initialized)
         return;
       int count = MathMin(requested_count, 14);
       for(int i = 0; i < 14; i++)
        {
         CreateLabel(i);
         string name = m_prefix + "LINE_" + IntegerToString(i);
         string text = i < count ? lines[i] : "";
          if(i == 13 && TimeTradeServer() <= m_message_until && m_message != "")
            text = m_message;
         ObjectSetString(m_chart_id, name, OBJPROP_TEXT, text);
         color line_color = clrWhiteSmoke;
         if(i == 0) line_color = C'220,224,228';
         if(i == 1)
            line_color = m_state == EA_STATE_RUNNING ? clrLimeGreen :
                         (m_state == EA_STATE_PAUSED ? clrOrange : clrIndianRed);
         if(StringFind(text, "LOCK") >= 0 || StringFind(text, "REJECT") >= 0)
            line_color = clrSalmon;
         ObjectSetInteger(m_chart_id, name, OBJPROP_COLOR, line_color);
        }
       CreateButton("START", "START", 18, 260, 100, C'40,90,64', m_state == EA_STATE_STOPPED);
       CreateButton("PAUSE", "PAUSE", 125, 260, 100, C'106,78,35', m_state == EA_STATE_RUNNING);
       CreateButton("RESUME", "RESUME", 232, 260, 100, C'40,90,64', m_state == EA_STATE_PAUSED);
       CreateButton("STOP", "STOP", 18, 290, 100, C'105,48,48', m_state != EA_STATE_STOPPED);
       string close_positions_label = m_pending_confirmation == DASH_ACTION_CLOSE_POSITIONS ?
                                      "CONFIRM CLOSE" : "CLOSE POSITIONS";
       string close_all_label = m_pending_confirmation == DASH_ACTION_CLOSE_ALL ?
                                "CONFIRM CLOSE ALL" : "CLOSE ALL EA";
       CreateButton("CLOSE_POSITIONS", close_positions_label, 125, 290, 100, C'67,74,81', true);
       CreateButton("CLOSE_ALL", close_all_label, 232, 290, 100, C'105,48,48', true);
      ChartRedraw(m_chart_id);
     }

   ENUM_DASH_ACTION HandleEvent(const int event_id,
                                const long lparam,
                                const string &sparam)
     {
      if(event_id == CHARTEVENT_OBJECT_CLICK)
        {
         if(StringFind(sparam, m_prefix + "BTN_") != 0)
            return DASH_ACTION_NONE;
         string key = StringSubstr(sparam, StringLen(m_prefix + "BTN_"));
         string name = sparam;
         ObjectSetInteger(m_chart_id, name, OBJPROP_STATE, false);
         ENUM_DASH_ACTION action = ActionForKey(key);
         if(!ActionEnabled(action))
            return DASH_ACTION_NONE;
         return ConfirmOrRequest(action);
        }
      if(event_id == CHARTEVENT_KEYDOWN)
         return HandleKey(lparam);
      if(event_id == CHARTEVENT_CHART_CHANGE)
         ChartRedraw(m_chart_id);
      return DASH_ACTION_NONE;
     }

   void Destroy(void)
     {
      ObjectsDeleteAll(m_chart_id, m_prefix);
      m_initialized = false;
     }
  };

#endif // XAUUSD_CHART_DASHBOARD_MQH
