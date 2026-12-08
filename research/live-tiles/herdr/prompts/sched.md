# Pane `sched`: #131

Issue: #131. Owned paths: lib/src/live_tile/scheduler.dart and its tests.

Implement `WpLiveTileSchedulerCore` and the `WpLiveTileScheduler` widget:
- deterministic with an injected clock and seed;
- concurrency;
- pause reasons that stack;
- `nextDueAt`, so the widget sleeps instead of polling;
- reduced motion.

Defaults stay provisional until the LT-SCHED capture.

Don't start until Freeze B merges. Spike S0 (#126) found a cadence per
template and size (medium flip 7–9 s, wide flip 11–12 s, Cycle 12.5–13 s,
queue about 6 s), and that all motion stops 34–40 s after the last input.
Freeze B reshapes the policy for both.
