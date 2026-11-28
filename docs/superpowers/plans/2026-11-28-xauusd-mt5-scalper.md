# XAUUSD MT5 Scalper Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver a conservative, demo-default XAUUSD MT5 Expert Advisor that evaluates closed-bar H1/M15/M5 trend-pullback setups, sizes risk from broker symbol properties, manages EA trades, exposes working chart controls, and logs decisions for research.

**Architecture:** Keep the executable EA native to MT5 and split responsibilities into focused MQL5 include modules for signals, risk, execution/management, logging, and dashboard. Add presets and documentation, plus a standard-library Python CSV analytics utility; external services are not on the critical path.

**Tech Stack:** MQL5 / MetaTrader 5 Standard Library (`CTrade`), MT5 Strategy Tester, Python 3 standard library for CSV analytics and tests.

**Spec:** User-provided “MASTER DEVELOPMENT PROMPT — XAUUSD PROFESSIONAL SCALPING EA FOR MT5” in the conversation; this plan implements the explicitly prioritized first-version scope and defers the listed advanced extensions.

## Global Constraints

- Demo-only mode is enabled by default; live trading requires separate explicit opt-in settings.
- Initial defaults: 0.25% equity risk per trade, one open EA position, five entries per server day, 1.5% daily loss stop, 4% weekly loss stop, 6% peak-equity drawdown stop, three consecutive losses, minimum 1.5 reward-to-risk.
- Martingale, grid, averaging down, uncontrolled hedging, and position stacking are not implemented.
- Use closed candles for signal logic, broker-provided symbol properties for volume/pricing, and reject rather than guess when safety checks fail.
- Do not claim compilation, backtest performance, or profitability without evidence from the relevant MT5 tools.
- No external news, Python, AI, or network service is required for core entry/position management.

## Review Focus

- Broker has nonstandard tick size/value, volume step, or stop distance: validate sizing/normalization using symbol properties and reject invalid orders.
- Netting account already has an unrelated position on XAUUSD: block EA entry rather than risk modifying a merged position.
- EA restarts during a daily/weekly lockout or with an open position: restore persistent risk state and resume management without duplicate entry.
- Missing/stale quotes or indicator history: reject signal and do not submit an order.
- Close controls are clicked accidentally: require a short-lived second-click confirmation and scope actions to this EA's magic number.

---

## File Map

- `MQL5/Experts/XAUUSD_Scalper.mq5` — EA lifecycle, inputs, signal cadence, chart events, and module coordination.
- `MQL5/Include/XAUUSD/MarketSignals.mqh` — indicator handles, multi-timeframe regime/trend/momentum/pullback scoring, and closed-bar data validation.
- `MQL5/Include/XAUUSD/RiskManager.mqh` — risk state persistence, daily/weekly/drawdown/trade-count/losing-streak gates, and volume sizing.
- `MQL5/Include/XAUUSD/TradeManager.mqh` — safe order submission, position reconciliation, SL/TP, break-even/trailing, and close operations.
- `MQL5/Include/XAUUSD/DecisionLog.mqh` — evaluated-signal and transaction CSV logging.
- `MQL5/Include/XAUUSD/ChartDashboard.mqh` — chart status panel and controls with close confirmation.
- `MQL5/Scripts/XAUUSD_Scalper_SelfTest.mq5` — deterministic on-terminal checks of pure scoring, quote-age, and volume-normalization helpers.
- `presets/*.set` — conservative research, backtest, and demo configurations.
- `analytics/analyze_trades.py` — CSV metrics and optional equity/drawdown SVG/CSV outputs using Python standard library only.
- `tests/test_analytics.py` — deterministic tests for CSV parsing and performance calculations.
- `docs/README.md`, `docs/INSTALLATION.md`, `docs/CONFIGURATION.md`, `docs/STRATEGY.md`, `docs/RISK.md`, `docs/BACKTESTING.md`, `docs/DEMO_CHECKLIST.md`, `docs/TEST_RESULTS.md` — use, assumptions, and truthful verification status.

## Task 1: Market Signals and EA Skeleton

**Files:**
- Create: `MQL5/Experts/XAUUSD_Scalper.mq5`
- Create: `MQL5/Include/XAUUSD/MarketSignals.mqh`

**Interfaces:**
- `MarketSignals` initializes/releases H1 EMA(20/50), M15 EMA/RSI, and M5 EMA/ATR handles; returns a `SignalSnapshot` once per newly closed M5 bar.
- Snapshot includes regime, directional trend, momentum/pullback/structure booleans, component scores, ATR, spread, proposed direction, and a rejection reason.

- [ ] Define inputs/enums and `SignalSnapshot`; create/release all handles and reject non-XAU symbols unless explicitly permitted.
- [ ] Write `MQL5/Scripts/XAUUSD_Scalper_SelfTest.mq5` first; assert full score = 100, one missing 25-point condition = 75, floor-to-volume-step behavior, below-minimum rejection, and stale/future quote rejection.
- [ ] Implement closed-candle reads, H1 directional alignment plus swing structure, M15 RSI/EMA momentum, and M5 pullback-to-EMA with continuation confirmation.
- [ ] Score trend/momentum/pullback/structure/volatility/execution using weights 25/20/20/15/10/10; reject invalid history, spread/ATR ratio, and score below configured threshold.
- [ ] Evaluate only on a new M5 bar and log/return explicit no-trade reasons to the coordinator.
- [ ] Add deterministic self-checks for score total (100), missing-data rejection, and closed-bar indexing; run available static checks.

## Task 2: Risk Management and Execution

**Files:**
- Create: `MQL5/Include/XAUUSD/RiskManager.mqh`
- Create: `MQL5/Include/XAUUSD/TradeManager.mqh`
- Modify: `MQL5/Experts/XAUUSD_Scalper.mq5`

**Interfaces:**
- `RiskManager::ApproveAndSize(direction, entry, stop, volume, reason)` returns false on any failed account, risk, lockout, volume, or margin check.
- `TradeManager::Submit(direction, volume, stop, target, reason)` confirms trade-server retcodes and reconciles the resulting position; `ManageOpenPositions()` never manages a different magic number.

- [ ] Persist server-day/week baseline and lockout state by account+symbol+magic in terminal Global Variables; include closed EA P&L, costs, and EA floating P&L in period-loss checks.
- [ ] Enforce demo-only default, daily/weekly loss limits, 6% peak drawdown since EA tracking begins, maximum trades/day, one-position rule, and consecutive-loss pause.
- [ ] Size using `OrderCalcProfit` for one lot at actual entry/SL; normalize to symbol volume step and verify min/max/margin without exceeding risk.
- [ ] Derive ATR/structure stop and RR target; validate tick size, broker stop/freeze levels, quotes, permissions, market state, spread, and no conflicting symbol position before entry.
- [ ] Submit once with bounded recoverable retry behavior, inspect retcodes and actual position, log failure reasons, and recover/manage existing EA positions after restart.
- [ ] Implement break-even net of estimated costs, delayed ATR trailing, emergency EA-only position close, and duplicate-entry prevention.
- [ ] Test safe rejection paths with self-check inputs for risk sizing/normalization; explicitly inspect account-mode/netting behavior in code review.

## Task 3: Dashboard, Events, and CSV Logs

**Files:**
- Create: `MQL5/Include/XAUUSD/ChartDashboard.mqh`
- Create: `MQL5/Include/XAUUSD/DecisionLog.mqh`
- Modify: `MQL5/Experts/XAUUSD_Scalper.mq5`

**Interfaces:**
- `ChartDashboard` renders account/strategy/risk status and raises START, PAUSE, RESUME, STOP, CLOSE EA POSITIONS, and CLOSE ALL EA TRADES actions through `OnChartEvent`.
- `DecisionLog` writes one row per evaluated M5 setup and one row per EA transaction to a documented CSV schema.

- [ ] Display account mode, balance/equity/free margin, EA P&L, drawdown, status, symbol/session label, regime, spread/ATR, signal score/reason, risk availability, and open position data.
- [ ] Implement controls; two-click confirmation within five seconds for closing actions; STOP suspends entries without implicitly closing positions.
- [ ] Scope all close operations to the configured magic number; close-all also removes only pending orders for that magic number.
- [ ] Log timestamps, signal components, spread, ATR, proposed prices/size/risk/RR, rejection reason, order retcode, and realized deal costs/exit data.
- [ ] Verify controls remain visible after chart resize and that close confirmation expires; compile/static-check if a compiler becomes available.

## Task 4: Presets, Analytics, and Documentation

**Files:**
- Create: `presets/conservative.set`, `presets/backtest.set`, `presets/demo.set`
- Create: `analytics/analyze_trades.py`
- Create: `tests/test_analytics.py`
- Create: `docs/README.md`, `docs/INSTALLATION.md`, `docs/CONFIGURATION.md`, `docs/STRATEGY.md`, `docs/RISK.md`, `docs/BACKTESTING.md`, `docs/DEMO_CHECKLIST.md`, `docs/TEST_RESULTS.md`

- [ ] Keep all presets aligned to safe defaults; backtest preset changes only test controls and never enables live trading.
- [ ] Parse exported closed-trade CSV and calculate net P&L, profit factor, expectancy, win rate, max drawdown, trade count, average win/loss, and session/day groupings; report undefined metrics explicitly.
- [ ] Write unit tests for empty input, zero-loss profit-factor case, costs, ordering, and drawdown; run with `python3 -m unittest`.
- [ ] Document install/configure/compile, strategy assumptions, broker-dependent properties, risk definitions, data separation/walk-forward protocol, demo checklist, and known limitations.
- [ ] Record that no performance qualification has been run if MT5 Strategy Tester data/results are unavailable; do not fabricate charts or metrics.

## Task 5: Verification and Handoff

**Files:** all deliverables above.

- [ ] Run Python tests and source-level consistency checks; verify preset input names match EA inputs.
- [ ] Locate MetaEditor/compiler and MT5 Strategy Tester artifacts; if available, compile and run a minimal tester smoke test, recording exact tool/output evidence.
- [ ] If unavailable, state that `.ex5` and backtest results could not be verified and provide precise local compile/test instructions.
- [ ] Review restart handling, risk gates, symbol/volume calculations, account mode safety, and chart-close scoping against Review Focus.
- [ ] Summarize delivered files, executed checks, unverified items, and demo-first cautions without a profitability claim.
