# Configuration guide

## Safe defaults

`presets/conservative.set` and `presets/demo.set` use the same risk limits and start paused. `presets/backtest.set` differs only by `InpStartPaused=false` so Strategy Tester can evaluate signals without button interaction. All presets retain demo-only mode and live flags disabled.

| Setting | Default | Meaning |
| --- | ---: | --- |
| `InpRiskPerTradePercent` | 0.25 | Equity fraction at risk from modeled entry to SL; V1 rejects values above 1%. |
| `InpMaxOpenPositions` | 1 | V1 hard contract; any other value is rejected. No stacking. |
| `InpMaxTradesPerDay` | 5 | Entry deals counted using broker-server day. |
| `InpDailyLossLimitPercent` | 1.5 | EA-attributed closed/open P&L lockout for tracked server day. |
| `InpWeeklyLossLimitPercent` | 4.0 | EA-attributed closed/open P&L lockout for tracked server week. |
| `InpMaximumDrawdownPercent` | 6.0 | Persistent peak-to-current account-equity stop since tracking begins. |
| `InpMaximumConsecutiveLosses` | 3 | Starts a persisted cooldown of `InpLossCooldownHours`. |
| `InpMaximumExecutionErrors` | 3 | Repeated broker execution errors start a persisted cooldown. |
| `InpExecutionErrorCooldownMinutes` | 60 | Cooldown after the execution-error threshold; a successful trade or expiry clears the counter. |
| `InpMinimumRewardRisk` | 1.5 | Combined ATR/structure stop target multiple; V1 rejects less than 1.5. |
| `InpMaximumSpreadPoints` | 120 | Broker point units, additionally constrained as a fraction of M5 ATR. Calibrate per symbol. |
| `InpMinimumOpportunityScore` | 85 | Required score out of 100; mandatory strategy/risk gates still apply. |

## Score weights

Inputs `InpWeightTrendAlignment`, `InpWeightMomentum`, `InpWeightPullback`, `InpWeightStructure`, `InpWeightVolatility`, and `InpWeightExecution` default to **25/20/20/15/10/10** and must be nonnegative and total exactly 100. These are starting hypotheses, not optimized weights. The MQL self-test checks the original default score helper; change the tests if altering its baseline semantics.

## Broker-specific values

- Symbol name must start with `XAUUSD`, unless the user deliberately enables `InpAllowNonXauUsdSymbol` (not recommended).
- Tick size, digits, stop/freeze levels, volume min/max/step/limit, margin, and profit-at-stop are read from MT5 and `OrderCalcProfit`/`OrderCalcMargin`; Gold contract assumptions are not hardcoded.
- `InpEstimatedRoundTurnCommissionPerLot` defaults to `0.0` because broker pricing is unknown. Enter the broker's round-turn commission per lot to reserve it in sizing and break-even calculations. If cost is unknown, the EA's modeled risk is incomplete.
- `InpMaximumSpreadPoints` and `InpMaximumSpreadAtrRatio` need broker-specific validation; there is no universal XAUUSD point scale.
- Server day/week are based on `TimeTradeServer()`. No London/New York/Asian session conversion or daylight-saving filter is present in V1.

## Controls

- `InpStartPaused=true`: click RESUME (or press `R`) to start evaluating new trades. `S` starts from STOPPED; `P` pauses; `T` stops new entries. Position management continues while paused/stopped.
- `CLOSE POSITIONS` closes only current-symbol positions with the configured Magic Number. `CLOSE ALL EA` additionally deletes only this EA's pending orders. Neither action targets manual positions or other EAs.
- Close actions require a second matching click within five seconds. Keyboard alternatives are `C` then `C` and `A` then `A`.
- `InpCloseOnLossLimit=false`: limits stop new entries by default. If enabled, a risk lock also requests an EA-only emergency close.

## Live guard

For real accounts, the terminal mode check permits live execution only when demo-only is false and both live opt-in booleans are true. This must not be changed casually; it does not establish that the strategy is safe or profitable.
