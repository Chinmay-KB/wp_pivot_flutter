# Pane `sched`: #131

Issue: #131. Owned paths: lib/src/live_tile/scheduler.dart and its tests.

Implement `WpLiveTileSchedulerCore` and the `WpLiveTileScheduler` widget:
- deterministic with an injected clock and seed;
- concurrency;
- pause reasons that stack;
- `nextDueAt`, so the widget sleeps instead of polling;
- reduced motion.

Defaults stay provisional until the LT-SCHED capture.
