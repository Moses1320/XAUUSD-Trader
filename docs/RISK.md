# Risk-management behavior

Risk controls veto strategy signals. A rejected calculation or unsafe account/symbol state means no order.

## Position size

Cash risk starts from current account equity × `InpRiskPerTradePercent`. For one lot, the EA asks MT5 `OrderCalcProfit` for the expected result between actual current entry quote and stop price. It adds `InpEstimatedRoundTurnCommissionPerLot`, divides the budget by that amount, floors volume to the broker's actual step, caps it by broker maximum/limit, and checks minimum volume and `OrderCalcMargin`. If the result is below broker minimum or would exceed budget after normalization, it rejects. Actual fill risk is recalculated from the reconciled position and stop; if it is unverifiable or exceeds budget, it requests an emergency close and does not retry the entry.

This estimate cannot guarantee loss at the stop price: gaps, fast markets, and execution/commission variation may exceed it. Commission defaults to zero until configured.

## Loss and exposure controls

- **One position:** V1 accepts only `InpMaxOpenPositions=1`. Any other current-symbol position, including manual/other-EA exposure, blocks a new entry. This avoids netting-account position interference.
- **Daily and weekly:** sums EA-magic realized deal profit, commission, swap, and fee since the terminal-persisted risk tracking timestamp, plus EA floating profit/swap. It compares with equity captured when that tracking period first begins. Lockout persists through restart for the active period; daily key changes on broker-server date, weekly key on Monday server time.
- **Trades/day:** counts matching EA entry deals since server midnight, including fills, capped at five by default.
- **Peak drawdown:** tracks total account equity peak after EA tracking begins; a 6% breach creates a persistent lock for this login/magic/symbol.
- **Loss streak:** fully closed position net after associated deal costs increments or resets the streak. Three losses persist a four-hour cooldown by default.
- **Execution failures:** three broker-reported execution failures persist a one-hour cooldown by default. A successful reconciled order clears the error counter; only failures with a trade-server retcode count.
- **No recovery mechanics:** no martingale, grid, averaging down, position stacking, or leverage escalation.

The period baseline begins when this EA first initializes for the current tracking period; losses before the EA first tracked that period are not reconstructed. Global Variables are local to the terminal installation. Use one chart/EA instance per symbol+magic to avoid simultaneous duplicate evaluations.

## Account and execution guards

- Demo-only true by default. Strategy Tester is allowed to simulate regardless of account-type classification. Real-account trading requires all three explicit settings: demo-only false, allow-live true, confirm-live true.
- Terminal, MQL program, account, symbol trading mode, quotes, spread, history, margin, volume, stop geometry, and Magic Number are checked before order submission.
- Only a clearly rejected requote/price-changed response may trigger one bounded retry. Timeout/ambiguous acceptance is reconciled, never blindly resubmitted.
- EA position close operations target only the EA Magic Number. User close actions require a two-click confirmation.

## Emergency policy

Loss limits block entries and persist their lockout. `InpCloseOnLossLimit=false` by default; enabling it requests close of EA positions on a hard risk lock. STOP/PAUSE never imply a close. No dashboard action closes manual/other-EA positions. If terminal connectivity or quotes are gone, the EA cannot guarantee a market close; broker-side SL/TP remains the primary protection.
