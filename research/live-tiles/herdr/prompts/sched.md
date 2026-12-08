# Pane `sched`: #131

Issue: #131. Owned paths: lib/src/live_tile/scheduler.dart and its tests.

Implement `WpLiveTileSchedulerCore` and the `WpLiveTileScheduler` widget:
- deterministic with an injected clock and seed;
- concurrency;
- pause reasons that stack;
- `nextDueAt`, so the widget sleeps instead of polling;
- reduced motion.

Defaults stay provisional until the LT-SCHED capture.

The contract is Freeze B (#142): read the rules on `WpLiveTileSchedulerCore`
(start-to-start arming, draw and due order, skipped tiles, reset on
`offStart` and `inactive`, the idle stop through `noteInput`) and implement
them exactly. Spike S0 (#126) found a cadence per template and size, and
that the emulator stops all motion 34–40 s after the last input.
