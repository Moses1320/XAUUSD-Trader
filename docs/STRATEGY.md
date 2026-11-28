# Strategy specification — V1

## Hypothesis

Trade a continuation after a compact M5 pullback only when closed H1 direction/structure and closed M15 momentum agree. The system is allowed to remain inactive. No indicator crossing alone creates an order.

## Timeframes and closed-bar rules

- **H1:** EMA(20) versus EMA(50), EMA(20) slope across three closed bars, and recent two-versus-prior-two-bar swing highs/lows.
- **M15:** EMA(20), RSI(14), and close direction. Long confirmation uses RSI ≥52, close above EMA, and close not below the prior close; short uses RSI ≤48 and inverse conditions.
- **M5:** EMA(20), ATR(14), and a pullback touch in one of the three preceding closed bars. The latest closed candle must reject the pullback in the trend direction, close beyond the prior bar's extreme, remain within 0.8 ATR of EMA, and not exceed configured range/body expansion limits.
- Signal evaluation occurs once when a new M5 bar begins and reads only completed bars. A setup is discarded if its signal bar changes before submission.

## Opportunity score

Trend alignment, momentum, pullback, structure, volatility suitability, and execution suitability contribute their configured weights (defaults 25/20/20/15/10/10). Score is 0–100 when weights sum to 100. V1 still requires aligned H1 direction, supportive structure, M15 momentum, valid M5 pullback, acceptable relative ATR, spread/ATR, risk approval, fresh quotes, and a valid stop. A high score cannot bypass those gates.

## Volatility and execution

- M5 ATR relative value is current ATR divided by the mean of the last 20 closed ATR values; default accepted band is 0.55–1.80.
- When no H1 trend is aligned, `RANGING` is displayed only if H1 EMA gap and three-bar EMA slope are each no more than 10% of the average range of the last four closed H1 bars; otherwise the regime is `UNCERTAIN`.
- Spread is measured both in broker points and price units divided by ATR; both caps must pass.
- Quote age is limited to 30 seconds; missing, future-dated, crossed, or stale quotes reject an entry.
- Large continuation candle range/body and price distance from EMA are filtered to avoid chasing extension.

## Stops, targets, and trade management

- Initial SL uses the farther of 1.5× M5 ATR and the recent six-bar M5 swing extreme plus a 0.1 ATR buffer; broker stop/freeze constraints may widen it.
- Target distance is at least 1.5× actual stop distance after tick-size normalization.
- Volume is derived from account equity, stop loss, symbol properties, `OrderCalcProfit`, optional estimated commission, and volume step. If minimum volume would exceed risk, reject.
- Existing position must retain SL and TP; missing protection triggers an attempted emergency close when a valid quote is available.
- Break-even is delayed until a favorable ATR move and includes current spread plus configured commission estimate. ATR trailing activates later and is constrained not to move behind the calculated cost-adjusted break-even level.
- Time exit is available through `InpMaximumHoldMinutes` (default 90).

## Not included in V1

No breakout strategy, volume confirmation, news feed, scheduled session windows, DST handling, geopolitical-event input, AI signal, or external prediction service. The dashboard and CSV say `UNFILTERED` for session. These omissions are intentional; do not infer that the strategy avoids news or low-liquidity hours beyond its spread/ATR/quote filters.

## Known model risks

The EMA/swing thresholds and pullback rules are research hypotheses. Bar OHLC does not model queue priority or exact intrabar fills. Stop gaps, spread spikes, commission, swap, and slippage may worsen realized outcomes. Broker-specific XAUUSD prices/contracts differ. No claim is made that the rule set has positive expectancy.
