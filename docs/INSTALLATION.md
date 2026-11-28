# Installation and deployment

## Requirements

- MetaTrader 5 desktop terminal and matching MetaEditor build.
- Broker demo account with the intended XAUUSD symbol visible in Market Watch.
- Python 3 for optional post-run analytics; the EA itself does not need Python or internet services.

## Install source

1. In MT5 choose **File → Open Data Folder**.
2. Copy `MQL5/Experts/XAUUSD_Scalper.mq5` into the data folder's `MQL5/Experts/`.
3. Copy the repository's `MQL5/Include/XAUUSD/` directory into the data folder's `MQL5/Include/XAUUSD/` (create the directory if needed).
4. Copy `MQL5/Scripts/XAUUSD_Scalper_SelfTest.mq5` into `MQL5/Scripts/`.
5. Open `XAUUSD_Scalper.mq5` in MetaEditor and compile with **F7**. Resolve any compiler error against the exact terminal build before testing; no `.ex5` is included because compilation was not available here.
6. In MetaEditor, open and compile `XAUUSD_Scalper_SelfTest.mq5`; in MT5 run that script on a demo chart and confirm every self-test reports `PASS`.

## First demo run

1. Open a demo account and add the broker's exact XAUUSD symbol (suffixes such as `.a`/`m` are allowed when the symbol begins `XAUUSD`).
2. Open an **M5** chart for that symbol and attach the EA. It reads H1/M15/M5 internally; chart timeframe does not change those signal timeframes.
3. Load `presets/demo.set`. Confirm **Demo-only mode=true**, **live toggles=false**, risk `0.25%`, and the broker commission input is set if known.
4. Enable terminal Algo Trading. The EA is still **PAUSED**; press the dashboard **RESUME** button or `R` only after confirming the symbol, account, spread, and preset.
5. Watch Experts/Journal, dashboard rejection reasons, open-position SL/TP, and the CSV in the terminal Data Folder's `MQL5/Files/`.
6. To stop entries without abandoning position management, use **PAUSE** or **STOP**. Open EA positions continue to be managed. Close actions require two matching clicks within five seconds.

## Backtest

Load `presets/backtest.set` in Strategy Tester. It permits automatic evaluation in the tester only; it does not enable live trading. Use the protocol in [BACKTESTING.md](BACKTESTING.md), then run the CSV analytics tool on exported deals/logs.

## Live use

Live trading is not qualified or recommended. The source defaults to demo-only and paused. Changing `InpDemoOnlyMode=false` is rejected unless **both** `InpAllowLiveTrading` and `InpConfirmLiveTrading` are explicitly set true. This is a guard, not a suitability check or a guarantee of safe execution. Do not use live funds until source compilation, broker-specific demo forward tests, and independent risk review are complete.

## Logs and restart recovery

- Decision and deal CSV: `MQL5/Files/XAUUSD_Scalper_<login>_<magic>.csv`.
- Daily/weekly baselines, loss locks, peak equity, and losing-streak pause are terminal Global Variables. They persist across EA/terminal restarts on that terminal installation.
- The EA re-discovers EA positions by symbol and Magic Number after restart and resumes position management. If a valid quote or ATR is not available, it makes no new entry; an existing position's missing SL/TP triggers an attempted emergency close once valid quotes return.
- Do not clear the EA's Global Variables to bypass a risk lock. A maximum-drawdown lock is intentionally persistent.

## Troubleshooting

- **No trades:** default state is paused; also check account mode, score/rejection reason, closed-bar history, quote age, spread/ATR, daily limits, and broker stop constraints.
- **EA fails initialization:** verify XAUUSD symbol selection, custom include folder location, MetaEditor compiler errors, supported symbol filling mode, and CSV file access.
- **Orders rejected:** read retcode and reason in the CSV/Journal; check symbol trading hours, spread, market mode, stop distance, margin, volume step, and trading permissions.
- **Self-test won't run:** compile it with the same MetaEditor installation and ensure custom includes are in `MQL5/Include/XAUUSD/`.
