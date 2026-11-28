# Backtesting and optimization protocol

No valid MT5 backtest has been run for this source. This document is a repeatable protocol, not a performance result.

## Tester setup

1. Compile with the same MT5 terminal build used for testing.
2. Select the broker's exact XAUUSD symbol and M5 chart period; load `presets/backtest.set`.
3. Choose **Every tick based on real ticks** when broker history is available. If unavailable, label the test as approximate and do not compare it as equivalent.
4. Set the tester's deposit currency, deposit, leverage, variable spread, commission, and swap to the intended broker/account terms. Enter round-turn commission in `InpEstimatedRoundTurnCommissionPerLot` for sizing/BE modeling.
5. Use one chart/symbol and inspect the Experts/Journal output plus EA CSV. Verify that every filled position carries SL and TP, and that reported deal commission/swap are reflected in net results.

## Data separation

Split chronologically before optimization: first 60% development, next 20% validation, final 20% sealed test. Document exact dates and history source. Do not tune against the sealed test period. If the broker has too little history, do not claim out-of-sample validation.

## Walk-forward

Run at least four chronological windows with rolling development/validation segments; record every window, number of trades, net expectancy after costs, PF, cash/percent drawdown if account equity is available, recovery factor, and parameter set. Freeze a parameter set before the next unseen window. Report windows that fail, not only the best one.

## Controlled optimization

Optimize only a small, predeclared subset (for example ATR stop multiplier, minimum score, and pullback extension threshold after adding/validating it). Keep risk limits, commission assumptions, broker symbol, and signal weights fixed during the first pass. Do not optimize the locked final period. Do not select solely on net profit or win rate; compare expectancy after costs, PF, drawdown, trade count, average win/loss, and parameter stability.

## Robustness matrix

- Re-run with transaction costs increased by 25% and 50%; widen tester spread and slippage/deviation assumptions.
- Test distinct trending, ranging, low-volatility, high-volatility, and major-news intervals; V1 has no news blackout, so report such exposure.
- Test nearby values around selected parameters and multiple unseen periods; avoid a sharp performance cliff.
- Compare MT5 report and `analytics/analyze_trades.py` using closed EA positions. The analytics drawdown is a closed-trade cumulative-P&L cash drawdown; it does not infer a starting-equity percentage.
- Keep an immutable copy of raw tester reports and CSV before any optimization.

## Optimization record template

| Run | Dates | Model / costs | Inputs changed | Trades | Net | PF | Expectancy | Max DD | Notes |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| Not run | — | — | — | — | — | — | — | — | MetaEditor/Strategy Tester unavailable in authoring environment. |
