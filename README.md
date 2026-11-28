# XAUUSD Scalper for MT5

Native MQL5 Expert Advisor source for cautious research of a closed-bar H1/M15/M5 trend-confirmed momentum-pullback hypothesis on broker-provided XAUUSD quotes.

**This is research software, not a profit promise or investment advice. It has not been compiled or backtested in this environment. Do not attach it to a live account.** The EA starts paused, is demo-only by default, uses one EA position at a time, and can reject all trades when data or broker constraints are uncertain.

## First steps

1. Read [installation](docs/INSTALLATION.md), [risk behavior](docs/RISK.md), and the [demo checklist](docs/DEMO_CHECKLIST.md).
2. Copy the `MQL5` source tree into the terminal's MT5 Data Folder and compile `Experts/XAUUSD_Scalper.mq5` in MetaEditor.
3. Run `Scripts/XAUUSD_Scalper_SelfTest.mq5` in MT5 and inspect the Experts/Journal tabs.
4. Use `presets/backtest.set` only in Strategy Tester. Use `presets/demo.set` on a demo account; it starts paused.
5. After exporting the CSV log, run `python3 analytics/analyze_trades.py <log.csv> --output-dir <report-folder>`.

## What is included

- `MQL5/Experts/XAUUSD_Scalper.mq5` — EA coordinator and configurable safe defaults.
- `MQL5/Include/XAUUSD/` — market signals, risk controls, execution/position manager, CSV logger, and chart dashboard.
- `MQL5/Scripts/XAUUSD_Scalper_SelfTest.mq5` — on-terminal deterministic checks for pure helpers.
- `presets/` — conservative, demo, and Strategy Tester input files.
- `analytics/` — standard-library Python closed-trade analysis and equity/drawdown exports.
- `docs/` — installation, strategy, risk, tester, and verification notes.

## Scope boundary

Version 1 implements the trend-pullback core only. It does **not** implement the optional breakout strategy, scheduled-news feed, session/DST filter, Telegram integration, AI, web monitoring, or live performance qualification. The dashboard explicitly labels the session as unfiltered. See [test status](docs/TEST_RESULTS.md) for what has and has not been verified.
