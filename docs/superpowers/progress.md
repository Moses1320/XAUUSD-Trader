# SDD ledger — plan: docs/superpowers/plans/2026-11-28-xauusd-mt5-scalper.md

Setup: workspace is an empty non-Git directory; no baseline commit, native worktree, MetaEditor, MT5 tester, or existing source files are available. User explicitly asked implementation to proceed and instructed honest reporting if compilation/testing tools are unavailable.

Pre-flight: Task 1 produces `SignalSnapshot` and scoring helpers used by Tasks 2–3; the plan’s later consumers match that snapshot contract. Task 2 produces risk/position operations used by Task 3; names align at the plan level. Task 4 analytics/logging share the documented deal CSV schema; implementation must keep them aligned.

Ruling: Use a manual progress ledger and do not run the Git-dependent task scripts or create a synthetic repository — the user provided a plain empty folder, and adding Git history/worktree state was not requested. Cost if wrong: no commit-based rollback or independent branch review is available.

Ruling: Author deterministic MT5 self-tests and perform only source-level checks for MQL5 because MetaEditor/MT5 is absent; do not claim those runtime checks passed. Cost if wrong: compiler/API incompatibilities or runtime defects may remain until tested in MetaEditor/Strategy Tester.

Ruling: Keep V1 narrowly aligned to the user's first-version list; session/news filters, breakout strategy, Telegram, web dashboard, AI, and broker-independent real-tick performance qualification are deferred and documented, not represented as implemented.
