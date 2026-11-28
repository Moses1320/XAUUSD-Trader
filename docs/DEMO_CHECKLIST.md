# Demo forward-testing checklist

## Before attach

- [ ] Compile EA and self-test on the target terminal build; record compiler output/build number.
- [ ] Self-test reports all checks PASS.
- [ ] Use a demo account; confirm dashboard says DEMO.
- [ ] Confirm XAUUSD broker symbol, point/tick size, volume min/step/limit, stop level, commission, and typical spread.
- [ ] Load `demo.set`; verify paused, demo-only, live flags false, 0.25% risk, one position, five trades/day, all loss caps enabled.
- [ ] Verify `InpEstimatedRoundTurnCommissionPerLot` is broker-appropriate or explicitly record that it remains unknown/zero.
- [ ] Confirm no unrelated position exists on the same symbol; verify Magic Number is unique for this symbol/EA instance.

## During each session

- [ ] Start by pressing RESUME only after checking account, symbol, spread, status and reasons.
- [ ] Review every accepted/rejected M5 setup and score component in the CSV.
- [ ] Verify entry retcode and reconciled position; confirm SL/TP exist at broker.
- [ ] Observe BE/trailing changes, time exits, fees, swaps, spread, slippage, and missed/rejected orders.
- [ ] Check that paused/stopped EA continues managing its own positions and does not manage other Magic Numbers.
- [ ] Leave the account demo-only; do not increase risk to force trade frequency.

## After session

- [ ] Export MT5 deal history and preserve original EA CSV and tester/log files.
- [ ] Run Python analytics; reconcile trade count and net P&L with MT5 history after all costs.
- [ ] Record connection drops, spread spikes, order errors, lockouts, and any position left unmanaged.
- [ ] Do not adjust parameters mid-sample; version each change and begin a new forward-test sample.

## Minimum forward sample before any further review

Aim for at least 8–12 weeks and 100 closed trades if the strategy produces that many without relaxing filters. If sample size is smaller, label conclusions inconclusive. Positive demo results do not guarantee live fills or future performance.
