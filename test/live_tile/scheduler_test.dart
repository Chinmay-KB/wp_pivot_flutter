import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/scheduler.dart';

class FakeEntry implements WpLiveTileScheduleEntry {
  FakeEntry(this.name, [this.interval = const Duration(seconds: 10)]);

  final String name;
  @override
  Duration? interval;
  @override
  bool canAdvance = true;
  int advances = 0;
  int resets = 0;
  Completer<void>? motion;

  @override
  Future<void> advance() {
    advances++;
    motion = Completer<void>();
    return motion!.future;
  }

  @override
  void reset() {
    resets++;
  }

  @override
  String toString() => name;
}

Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

WpLiveTileSchedulerCore core({
  WpLiveTileSchedulerPolicy policy = const WpLiveTileSchedulerPolicy(),
  int? seed = 1,
}) =>
    WpLiveTileSchedulerCore(policy: policy, seed: seed);

void main() {
  group('core: arming', () {
    test('a tile is armed one interval after registration', () {
      final c = core();
      final a = FakeEntry('a', s(7));
      c.register(a, s(2));
      expect(c.nextDueAt(s(2)), s(9));
      expect(c.takeDue(s(8.9)), isEmpty);
      expect(c.takeDue(s(9)), [a]);
    });

    test('takeDue marks the tile started: the same time returns nothing', () {
      final c = core();
      final a = FakeEntry('a', s(7));
      c.register(a, Duration.zero);
      expect(c.takeDue(s(7)), [a]);
      expect(c.takeDue(s(7)), isEmpty);
    });

    test('intervals run start to start, not end to start', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      expect(c.takeDue(s(10)), [a]);
      // The motion takes 3 s; the next start is still at 20 s.
      c.completed(a);
      expect(c.nextDueAt(s(13)), s(20));
      expect(c.takeDue(s(20)), [a]);
    });

    test('a late takeDue arms from its own now', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      expect(c.takeDue(s(14)), [a]);
      expect(c.nextDueAt(s(14)), s(24));
    });

    test('registering twice does nothing', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.register(a, s(5));
      expect(c.nextDueAt(s(5)), s(10));
    });

    test('a null interval leaves the tile unarmed until rearm', () {
      final c = core();
      final a = FakeEntry('a', null);
      c.register(a, Duration.zero);
      expect(c.nextDueAt(Duration.zero), isNull);
      expect(c.takeDue(s(100)), isEmpty);
      a.interval = s(5);
      c.rearm(a, s(100));
      expect(c.nextDueAt(s(100)), s(105));
    });

    test('interval is read afresh at each arming', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      a.interval = s(4);
      expect(c.takeDue(s(10)), [a]);
      expect(c.nextDueAt(s(10)), s(14));
    });

    test('rearm ignores unregistered tiles and tiles in motion', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.rearm(a, s(1));
      expect(c.nextDueAt(s(1)), isNull);
      c.register(a, Duration.zero);
      c.takeDue(s(10)); // in motion, re-armed for 20 s
      c.rearm(a, s(12));
      expect(c.nextDueAt(s(12)), s(20));
    });
  });

  group('core: due order and skips', () {
    test('due by time, then by registration order', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      final b = FakeEntry('b', s(10));
      final late = FakeEntry('late', s(5));
      c.register(a, Duration.zero);
      c.register(b, Duration.zero);
      c.register(late, s(1)); // due at 6 s
      expect(c.takeDue(s(10)), [late, a, b]);
    });

    test('a due tile that cannot advance is skipped and re-armed from now', () {
      final c = core();
      final a = FakeEntry('a', s(10))..canAdvance = false;
      c.register(a, Duration.zero);
      expect(c.takeDue(s(12)), isEmpty);
      expect(a.advances, 0);
      expect(c.nextDueAt(s(12)), s(22));
      a.canAdvance = true;
      expect(c.takeDue(s(22)), [a]);
    });

    test('a due tile still in motion is skipped, not started twice', () {
      final c = core();
      final a = FakeEntry('a', s(2));
      c.register(a, Duration.zero);
      expect(c.takeDue(s(2)), [a]);
      expect(c.takeDue(s(4)), isEmpty, reason: 'motion not completed');
      c.completed(a);
      expect(c.takeDue(s(6)), [a]);
    });

    test('nextDueAt reports a due tile that would be skipped', () {
      final c = core();
      final a = FakeEntry('a', s(10))..canAdvance = false;
      c.register(a, Duration.zero);
      expect(c.nextDueAt(s(12)), s(12));
    });

    test('unregister removes a tile', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.unregister(a);
      expect(c.nextDueAt(Duration.zero), isNull);
      expect(c.takeDue(s(20)), isEmpty);
    });
  });

  group('core: concurrency', () {
    test('with a cap, due tiles wait for a slot and keep their due time', () {
      final c = core(policy: const WpLiveTileSchedulerPolicy(maxConcurrent: 1));
      final a = FakeEntry('a', s(10));
      final b = FakeEntry('b', s(10));
      c.register(a, Duration.zero);
      c.register(b, Duration.zero);
      expect(c.takeDue(s(10)), [a]);
      expect(c.takeDue(s(11)), isEmpty);
      // b is due but blocked: nothing to wake for except a's re-arm at 20 s.
      expect(c.nextDueAt(s(11)), s(20));
      c.completed(a);
      expect(c.nextDueAt(s(12)), s(12), reason: 'b is due and a slot is free');
      expect(c.takeDue(s(12)), [b]);
    });

    test('no cap starts every due tile', () {
      final c = core();
      final tiles = [for (var i = 0; i < 5; i++) FakeEntry('t$i', s(3))];
      for (final t in tiles) {
        c.register(t, Duration.zero);
      }
      expect(c.takeDue(s(3)), tiles);
    });

    test('unregister frees the slot; a later completed does nothing', () {
      final c = core(policy: const WpLiveTileSchedulerPolicy(maxConcurrent: 1));
      final a = FakeEntry('a', s(10));
      final b = FakeEntry('b', s(10));
      c.register(a, Duration.zero);
      c.register(b, Duration.zero);
      expect(c.takeDue(s(10)), [a]);
      c.unregister(a);
      expect(c.takeDue(s(10)), [b]);
      c.completed(a);
      c.register(a, s(10));
      expect(c.takeDue(s(20)), isEmpty,
          reason: 'b still moving holds the slot');
      c.completed(b);
      expect(c.takeDue(s(20)), [a]);
    });

    test('a skipped tile does not take a slot', () {
      final c = core(policy: const WpLiveTileSchedulerPolicy(maxConcurrent: 1));
      final a = FakeEntry('a', s(10))..canAdvance = false;
      final b = FakeEntry('b', s(10));
      c.register(a, Duration.zero);
      c.register(b, Duration.zero);
      expect(c.takeDue(s(10)), [b]);
    });
  });

  group('core: pause reasons', () {
    test('reasons form a set', () {
      final c = core();
      c.pause(WpLiveTilePauseReason.scrolling);
      c.pause(WpLiveTilePauseReason.scrolling);
      expect(c.pauseReasons, {WpLiveTilePauseReason.scrolling});
      c.resume(WpLiveTilePauseReason.caller, s(1)); // not active
      expect(c.pauseReasons, {WpLiveTilePauseReason.scrolling});
      c.resume(WpLiveTilePauseReason.scrolling, s(1));
      expect(c.pauseReasons, isEmpty);
    });

    test('nothing starts and nextDueAt is null while paused', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.pause(WpLiveTilePauseReason.caller);
      expect(c.takeDue(s(50)), isEmpty);
      expect(c.nextDueAt(s(50)), isNull);
    });

    test('reasons stack: tiles re-arm from the last resume', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.pause(WpLiveTilePauseReason.scrolling);
      c.pause(WpLiveTilePauseReason.caller);
      c.resume(WpLiveTilePauseReason.scrolling, s(30));
      expect(c.nextDueAt(s(30)), isNull, reason: 'caller still pauses');
      c.resume(WpLiveTilePauseReason.caller, s(40));
      expect(c.nextDueAt(s(40)), s(50));
      expect(c.takeDue(s(49)), isEmpty);
      expect(c.takeDue(s(50)), [a]);
    });

    test('a motion running when a pause starts is left to finish', () {
      final c = core(policy: const WpLiveTileSchedulerPolicy(maxConcurrent: 1));
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.takeDue(s(10));
      c.pause(WpLiveTilePauseReason.scrolling);
      c.completed(a);
      c.resume(WpLiveTilePauseReason.scrolling, s(12));
      expect(c.takeDue(s(22)), [a]);
    });

    test('resuming scrolling or caller does not reset tiles', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      for (final r in [
        WpLiveTilePauseReason.scrolling,
        WpLiveTilePauseReason.caller
      ]) {
        c.pause(r);
        c.resume(r, s(1));
      }
      expect(a.resets, 0);
    });

    test('resuming offStart or inactive resets every tile', () {
      for (final r in [
        WpLiveTilePauseReason.offStart,
        WpLiveTilePauseReason.inactive
      ]) {
        final c = core();
        final a = FakeEntry('a', s(10));
        final b = FakeEntry('b', null);
        c.register(a, Duration.zero);
        c.register(b, Duration.zero);
        c.pause(r);
        c.resume(r, s(30));
        expect((a.resets, b.resets), (1, 1), reason: '$r');
        expect(c.nextDueAt(s(30)), s(40));
      }
    });

    test('reset happens even while another reason remains; re-arm waits', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.pause(WpLiveTilePauseReason.offStart);
      c.pause(WpLiveTilePauseReason.scrolling);
      c.resume(WpLiveTilePauseReason.offStart, s(30));
      expect(a.resets, 1);
      expect(c.nextDueAt(s(30)), isNull);
      c.resume(WpLiveTilePauseReason.scrolling, s(35));
      expect(c.nextDueAt(s(35)), s(45));
    });

    test('resume re-arms a tile in motion too', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.takeDue(s(10)); // armed for 20
      c.pause(WpLiveTilePauseReason.caller);
      c.resume(WpLiveTilePauseReason.caller, s(30));
      c.completed(a);
      expect(c.nextDueAt(s(30)), s(40));
    });
  });

  group('core: jitter', () {
    test('same seed, same schedule; draws follow registration order', () {
      List<Duration?> run(int seed) {
        final c = core(
          policy: const WpLiveTileSchedulerPolicy(jitter: 0.2),
          seed: seed,
        );
        final tiles = [for (var i = 0; i < 4; i++) FakeEntry('t$i', s(10))];
        final out = <Duration?>[];
        for (final t in tiles) {
          c.register(t, Duration.zero);
        }
        for (var i = 0; i < 6; i++) {
          final next = c.nextDueAt(Duration.zero);
          out.add(next);
          c.takeDue(next!);
        }
        return out;
      }

      expect(run(7), run(7));
      expect(run(7), isNot(run(8)));
    });

    test('waits stay within 1 ± jitter of the interval', () {
      final c = core(
        policy: const WpLiveTileSchedulerPolicy(jitter: 0.25),
        seed: 3,
      );
      final a = FakeEntry('a', s(10));
      var now = Duration.zero;
      c.register(a, now);
      for (var i = 0; i < 200; i++) {
        final due = c.nextDueAt(now)!;
        expect((due - now).inMilliseconds, inInclusiveRange(7500, 12500));
        now = due;
        c.takeDue(now);
        c.completed(a);
      }
    });

    test('no jitter draws nothing: the random source is untouched', () {
      final c = core(seed: 5);
      final reference = WpLiveTileSchedulerCore(
        policy: const WpLiveTileSchedulerPolicy(),
        seed: 5,
      );
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.takeDue(s(10));
      expect(c.random.nextInt(1 << 30), reference.random.nextInt(1 << 30));
    });
  });

  group('core: idle stop', () {
    const policy =
        WpLiveTileSchedulerPolicy(idleStopAfter: Duration(seconds: 35));

    test('off without a policy: noteInput does nothing', () {
      final c = core();
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.noteInput(s(1));
      expect(c.takeDue(s(1000)), [a]);
      expect(c.pauseReasons, isEmpty);
    });

    test('pauses once the deadline has passed, from the first register', () {
      final c = core(policy: policy);
      final a = FakeEntry('a', s(8));
      c.register(a, s(2));
      expect(c.takeDue(s(10)), [a]);
      c.completed(a);
      expect(c.nextDueAt(s(10)), s(18));
      expect(c.takeDue(s(36)), [a]);
      c.completed(a);
      expect(c.takeDue(s(37)), isEmpty);
      expect(c.pauseReasons, {WpLiveTilePauseReason.idle});
      expect(c.nextDueAt(s(37)), isNull);
    });

    test('the deadline is a wake-up time for nextDueAt', () {
      final c = core(policy: policy);
      final a = FakeEntry('a', null);
      c.register(a, Duration.zero);
      expect(c.nextDueAt(Duration.zero), s(35));
    });

    test('noteInput restarts the countdown', () {
      final c = core(policy: policy);
      final a = FakeEntry('a', null);
      c.register(a, Duration.zero);
      c.noteInput(s(30));
      expect(c.takeDue(s(40)), isEmpty);
      expect(c.pauseReasons, isEmpty);
      expect(c.nextDueAt(s(40)), s(65));
    });

    test('noteInput ends an idle pause and re-arms tiles', () {
      final c = core(policy: policy);
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      expect(c.takeDue(s(10)), [a]);
      c.completed(a);
      c.takeDue(s(40));
      expect(c.pauseReasons, {WpLiveTilePauseReason.idle});
      c.noteInput(s(100));
      expect(c.pauseReasons, isEmpty);
      expect(a.resets, 0, reason: 'idle does not reset tiles');
      expect(c.nextDueAt(s(100)), s(110));
    });

    test('idle does not end other pauses', () {
      final c = core(policy: policy);
      c.register(FakeEntry('a', s(10)), Duration.zero);
      c.pause(WpLiveTilePauseReason.caller);
      c.takeDue(s(40));
      c.noteInput(s(41));
      expect(c.pauseReasons, {WpLiveTilePauseReason.caller});
    });

    test('a resetting resume ends an idle pause that was already active', () {
      final c = core(policy: policy);
      final a = FakeEntry('a', s(10));
      c.register(a, Duration.zero);
      c.takeDue(s(40));
      expect(c.pauseReasons, {WpLiveTilePauseReason.idle});
      c.pause(WpLiveTilePauseReason.inactive);
      c.resume(WpLiveTilePauseReason.inactive, s(100));
      expect(c.pauseReasons, isEmpty);
      expect(a.resets, 1);
      expect(c.nextDueAt(s(100)), s(110));
    });

    test('resuming offStart restarts the countdown', () {
      final c = core(policy: policy);
      c.register(FakeEntry('a', s(10)), Duration.zero);
      c.pause(WpLiveTilePauseReason.offStart);
      c.resume(WpLiveTilePauseReason.offStart, s(100));
      expect(c.takeDue(s(120)), isNotEmpty);
      expect(c.pauseReasons, isEmpty);
      expect(c.nextDueAt(s(120)), lessThan(s(135)));
      c.takeDue(s(135));
      expect(c.pauseReasons, {WpLiveTilePauseReason.idle});
    });
  });

  group('widget', () {
    testWidgets('maybeOf finds the nearest scheduler, or null', (tester) async {
      WpLiveTileSchedulerHandle? inside;
      WpLiveTileSchedulerHandle? outside;
      await tester
          .pumpWidget(Column(textDirection: TextDirection.ltr, children: [
        Builder(builder: (c) {
          outside = WpLiveTileScheduler.maybeOf(c);
          return const SizedBox();
        }),
        WpLiveTileScheduler(child: Builder(builder: (c) {
          inside = WpLiveTileScheduler.maybeOf(c);
          return const SizedBox();
        })),
      ]));
      expect(outside, isNull);
      expect(inside, isNotNull);
    });

    testWidgets('advances tiles on their interval and sleeps between',
        (tester) async {
      final a = FakeEntry('a', s(7));
      await tester.pumpWidget(_host(a));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse,
          reason: 'nothing due for 7 s: no frames');
      await tester.pump(s(6.9));
      expect(a.advances, 0);
      await tester.pump(s(0.1));
      expect(a.advances, 1);
      // Start to start: finish the motion 2 s in; the next is at 14 s.
      await tester.pump(s(2));
      a.motion!.complete();
      await tester.pump(s(4.9));
      expect(a.advances, 1);
      await tester.pump(s(0.1));
      expect(a.advances, 2);
    });

    testWidgets('a tile registered later is armed from its first tick',
        (tester) async {
      final a = FakeEntry('a', s(7));
      await tester.pumpWidget(_host(a));
      await tester.pump(); // the first tick registers a, at 0 s
      await tester.pump(s(3));
      final b = FakeEntry('b', s(5));
      await tester.pumpWidget(_host(a, b));
      await tester.pump();
      await tester.pump(s(5));
      expect((a.advances, b.advances), (1, 1)); // a at 7 s, b at 3 + 5 = 8 s
    });

    testWidgets('re-registering in one frame arms with the new interval',
        (tester) async {
      // The handle has no rearm: a tile whose interval changed (a resize)
      // can only unregister and register again.
      final a = FakeEntry('a', null);
      await tester.pumpWidget(_host(a));
      await tester.pump();
      await tester.pump(s(20));
      expect(a.advances, 0, reason: 'a null interval leaves it unarmed');
      a.interval = s(5);
      await tester.pumpWidget(_host(a));
      await tester.pump();
      await tester.pump(s(5));
      expect(a.advances, 0, reason: 'same element: not re-registered');
      await tester.pumpWidget(_host(null));
      await tester.pumpWidget(_host(a));
      await tester.pump();
      await tester.pump(s(5));
      expect(a.advances, 1);
    });

    testWidgets('reduced motion does not change the schedule', (tester) async {
      Future<int> run(bool reduce) async {
        final a = FakeEntry('a', s(7));
        await tester.pumpWidget(Container());
        await tester.pumpWidget(MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: _host(a),
        ));
        await tester.pump();
        await tester.pump(s(6.9));
        final early = a.advances;
        await tester.pump(s(0.1));
        return early * 10 + a.advances;
      }

      expect(await run(false), 1);
      expect(await run(true), 1);
    });

    testWidgets('unregistering on dispose stops a tile', (tester) async {
      final a = FakeEntry('a', s(5));
      await tester.pumpWidget(_host(a));
      await tester.pump();
      await tester.pumpWidget(_host());
      await tester.pump(s(20));
      expect(a.advances, 0);
    });

    testWidgets('pauseReasons pause, and offStart resets on resume',
        (tester) async {
      final a = FakeEntry('a', s(5));
      await tester.pumpWidget(_host(a));
      await tester.pump();
      await tester.pumpWidget(_host(a, null, {WpLiveTilePauseReason.offStart}));
      await tester.pump(s(20));
      expect(a.advances, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(_host(a));
      await tester.pump();
      expect(a.resets, 1);
      await tester.pump(s(4.9));
      expect(a.advances, 0);
      await tester.pump(s(0.1));
      expect(a.advances, 1);
    });

    testWidgets('scrolling below pauses until the scroll ends', (tester) async {
      final a = FakeEntry('a', s(5));
      final controller = ScrollController();
      await tester.pumpWidget(_host(
          a,
          null,
          const {},
          ListView(
            controller: controller,
            children: [
              for (var i = 0; i < 30; i++)
                SizedBox(height: 100, child: Text('$i'))
            ],
          )));
      await tester.pump();
      final gesture = await tester.startGesture(const Offset(100, 100));
      await gesture.moveBy(const Offset(0, -50));
      await tester.pump(s(10));
      expect(a.advances, 0, reason: 'paused while the finger scrolls');
      await gesture.up();
      await tester.pumpAndSettle();
      final settledAt = a.advances;
      expect(settledAt, 0);
      await tester.pump(s(5));
      expect(a.advances, 1, reason: 're-armed one interval after the scroll');
    });

    testWidgets('app lifecycle: hidden pauses, resumed resets', (tester) async {
      final a = FakeEntry('a', s(5));
      await tester.pumpWidget(_host(a));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(s(20));
      expect(a.advances, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(a.resets, 1);
      await tester.pump(s(5));
      expect(a.advances, 1);
    });

    testWidgets('inactive alone does not pause', (tester) async {
      final a = FakeEntry('a', s(5));
      await tester.pumpWidget(_host(a));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(s(5));
      expect(a.advances, 1);
    });

    testWidgets('TickerMode off stops it; back on re-arms from then',
        (tester) async {
      final a = FakeEntry('a', s(5));
      Widget build(bool on) => TickerMode(enabled: on, child: _host(a));
      await tester.pumpWidget(build(true));
      await tester.pump();
      await tester.pumpWidget(build(false));
      await tester.pump(s(30));
      expect(a.advances, 0);
      await tester.pumpWidget(build(true));
      await tester.pump(); // the tick that re-arms, at 30 s
      expect(a.advances, 0, reason: 'overdue tiles do not all fire at once');
      await tester.pump(s(5));
      expect(a.advances, 1);
    });

    testWidgets('pointer down restarts the idle countdown', (tester) async {
      final a = FakeEntry('a', s(10));
      await tester.pumpWidget(_host(
          a,
          null,
          const {},
          null,
          const WpLiveTileSchedulerPolicy(
              idleStopAfter: Duration(seconds: 35))));
      await tester.pump();

      // One second at a time, finishing each motion at once.
      Future<void> runTo(int seconds, int from) async {
        for (var t = from; t < seconds; t++) {
          await tester.pump(s(1));
          a.motion?.complete();
          a.motion = null;
        }
      }

      await runTo(25, 0);
      expect(a.advances, 2);
      await tester.tapAt(const Offset(10, 10)); // restarts: idle at 60 s
      await tester.pump();
      await runTo(100, 25);
      // Starts at 10, 20, 30, 40, 50; idle at 60 stops the one due then.
      expect(a.advances, 5);
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      await runTo(112, 100);
      expect(a.advances, 6);
    });

    testWidgets('a completed future frees the cap slot', (tester) async {
      final a = FakeEntry('a', s(5));
      final b = FakeEntry('b', s(5));
      await tester.pumpWidget(_host(a, b, const {}, null,
          const WpLiveTileSchedulerPolicy(maxConcurrent: 1)));
      await tester.pump();
      await tester.pump(s(5));
      expect((a.advances, b.advances), (1, 0));
      await tester.pump(s(1));
      a.motion!.complete();
      await tester.pump();
      await tester.pump();
      expect(b.advances, 1);
    });

    testWidgets('same seed gives the same schedule', (tester) async {
      Future<List<int>> run() async {
        final a = FakeEntry('a', s(10));
        final b = FakeEntry('b', s(10));
        await tester.pumpWidget(Container());
        await tester.pumpWidget(_host(a, b, const {}, null,
            const WpLiveTileSchedulerPolicy(jitter: 0.5), 11));
        await tester.pump();
        final order = <int>[];
        for (var i = 0; i < 40; i++) {
          final before = (a.advances, b.advances);
          await tester.pump(s(1));
          if (a.advances != before.$1) order.add(i * 2);
          if (b.advances != before.$2) order.add(i * 2 + 1);
          for (final e in [a, b]) {
            if (!(e.motion?.isCompleted ?? true)) e.motion!.complete();
          }
        }
        return order;
      }

      final first = await run();
      expect(first, isNotEmpty);
      expect(await run(), first);
    });

    testWidgets('an advance that throws is reported and frees the slot',
        (tester) async {
      final a = _ThrowingEntry();
      await tester.pumpWidget(_host(a));
      await tester.pump();
      await tester.pump(s(5));
      expect(tester.takeException(), isA<StateError>());
      await tester.pump(s(5));
      expect(a.advances, 2, reason: 'keeps its cadence');
      expect(tester.takeException(), isA<StateError>());
    });
  });
}

class _ThrowingEntry extends FakeEntry {
  _ThrowingEntry() : super('throws', const Duration(seconds: 5));

  @override
  Future<void> advance() {
    advances++;
    throw StateError('boom');
  }
}

/// A scheduler hosting [FakeEntry] tiles that register like `WpLiveTile`.
Widget _host([
  FakeEntry? a,
  FakeEntry? b,
  Set<WpLiveTilePauseReason> reasons = const {},
  Widget? extra,
  WpLiveTileSchedulerPolicy? policy,
  int? seed,
]) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: WpLiveTileScheduler(
        policy: policy,
        seed: seed ?? 1,
        pauseReasons: reasons,
        child: Stack(children: [
          if (extra != null) extra,
          if (a != null) _Tile(a),
          if (b != null) _Tile(b),
        ]),
      ),
    );

class _Tile extends StatefulWidget {
  const _Tile(this.entry);
  final FakeEntry entry;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  WpLiveTileSchedulerHandle? _handle;

  @override
  void initState() {
    super.initState();
    _handle = WpLiveTileScheduler.maybeOf(context)?..register(widget.entry);
  }

  @override
  void dispose() {
    _handle?.unregister(widget.entry);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
