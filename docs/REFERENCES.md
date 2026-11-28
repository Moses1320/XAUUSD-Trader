# Technical references and evidence boundaries

## Official MT5/MQL5 documentation

- [MQL5 `OrderCalcProfit`](https://www.mql5.com/en/docs/trading/ordercalcprofit) — estimates stop-result P&L in account currency; the function documentation warns the estimate depends on market conditions.
- [MQL5 symbol properties](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants) — source for point, tick size/value, volume limits/step, stop/freeze distances, filling, and trade-mode properties.
- [MQL5 `CTrade::SetTypeFillingBySymbol`](https://www.mql5.com/en/docs/standardlibrary/tradeclasses/ctrade/ctradesettypefillingbysymbol) — selects filling policy according to symbol properties.
- [MQL5 `HistorySelectByPosition`](https://www.mql5.com/en/docs/trading/historyselectbyposition) — retrieves the deals/orders for a position identifier, used to attribute costs to a closed EA position.
- [MetaTrader 5 Strategy Testing](https://www.metatrader5.com/en/terminal/help/algotrading/testing) — tester modes, real ticks, execution delay, commission, forward testing, and report capabilities.

## Strategy evidence boundary

The EMA/swing/pullback thresholds in this project are explicit hypotheses, not claims drawn from a validated Gold market study. No broker tick history, independent academic strategy study, or out-of-sample result was available during implementation. The thresholds should be treated as starting values to falsify, not as evidence of edge. See [backtesting protocol](BACKTESTING.md) and [test status](TEST_RESULTS.md).
