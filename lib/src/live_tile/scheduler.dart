import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'content.dart';
import 'motion_constants.dart';
import 'tile_size.dart';

/// Why live tiles are not animating.
///
/// Reasons form a set, not a count: pausing an active reason again, or
/// resuming one that isn't active, does nothing.
///
/// Who sets each reason:
/// - [scrolling]: the `WpLiveTileScheduler` widget, from `ScrollNotification`s
///   bubbling up from below it. A hypothesis to check in LT-SCHED;
/// - [idle]: the core itself, when [WpLiveTileSchedulerPolicy.idleStopAfter]
///   is set and [WpLiveTileSchedulerCore.noteInput] hasn't been called for
///   that long;
/// - [offStart]: the caller, through `WpLiveTileScheduler.pauseReasons`,
///   while Start is not on screen (for example, the app list surface is
///   showing);
/// - [inactive]: the widget, while the app lifecycle state is `hidden`,
///   `paused` or `detached`. Not `inactive`: whether a notification-shade
///   pull resets tiles is unverified, so it doesn't pause them;
/// - [caller]: the caller, for any other pause. It never resets tiles.
///
/// Edit mode is not a reason: in spike S5 (#126) the cycle and People tiles
/// that recede in edit mode kept animating. Other templates in edit mode
/// are unobserved; a caller that finds otherwise can use [caller].
///
/// Whether one tile is on screen is per tile, not a global pause: see
/// [WpLiveTileScheduleEntry.canAdvance].
enum WpLiveTilePauseReason {
  scrolling,
  idle,
  offStart,
  inactive,
  caller;

  /// Whether ending this pause counts as showing Start again, which resets
  /// the tiles (see [WpLiveTileSchedulerCore.resume]).
  ///
  /// Seen in spike S0 (#126) for flip tiles only, re-entering Start from an
  /// app: each showed its front face, and the first flip came one interval
  /// later. That [offStart] and [inactive] behave the same, and that other
  /// templates reset, are assumptions.
  bool get resetsOnResume => this == offStart || this == inactive;
}

/// A tile the scheduler can move. Implemented by the `WpLiveTile` State.
abstract interface class WpLiveTileScheduleEntry {
  /// False when the tile can't move now: small, a single face, off screen,
  /// muted by `TickerMode`, or mid-motion.
  bool get canAdvance;

  /// How long from the start of one motion to the start of the next,
  /// before jitter; null when the tile never changes face. Normally
  /// [wpLiveTileInterval] of its content and size. Read at each arming.
  Duration? get interval;

  /// Starts the tile's next face change. The future completes when the
  /// motion ends, and also when the tile is disposed, muted or reset, so
  /// the scheduler's concurrency slot is always freed.
  Future<void> advance();

  /// Shows face 0 at once, ending any motion in progress (its future
  /// completes). Called when Start is shown again.
  void reset();
}

/// The provisional interval for [content] shown at [size], from the start of
/// one face change to the start of the next; null when the tile doesn't
/// change face (iconic, and small tiles, which are assumed still).
///
/// Flip, cycle and queue from spikes S0 and S4 (#126); the People value is
/// an assumption. See `WpLiveTileMotion`.
Duration? wpLiveTileInterval(WpLiveTileContent content, WpTileSize size) {
  if (size == WpTileSize.small) return null;
  return switch (content) {
    WpFlipTileContent() => size == WpTileSize.wide
        ? WpLiveTileMotion.flipIntervalWide.value
        : WpLiveTileMotion.flipIntervalMedium.value,
    WpCycleTileContent() => WpLiveTileMotion.cycleInterval.value,
    WpIconicTileContent() => null,
    WpNotificationQueueContent() => WpLiveTileMotion.queueInterval.value,
    WpPeopleTileContent() => WpLiveTileMotion.peopleCellInterval.value,
  };
}

/// How live tiles are scheduled.
///
/// Each tile runs on its own [WpLiveTileScheduleEntry.interval], which the
/// spikes suggest native tiles do. Everything here is provisional until the
/// LT-SCHED capture is analysed.
@immutable
class WpLiveTileSchedulerPolicy {
  const WpLiveTileSchedulerPolicy({
    this.jitter = 0,
    this.maxConcurrent,
    this.idleStopAfter,
  })  : assert(jitter >= 0 && jitter < 1),
        assert(maxConcurrent == null || maxConcurrent > 0);

  /// The defaults, as recorded with their provenance. Equal to `const
  /// WpLiveTileSchedulerPolicy()`.
  static final defaults = WpLiveTileSchedulerPolicy(
    jitter: WpLiveTileMotion.schedulerJitter.value,
  );

  /// Each wait is the tile's interval times a factor drawn uniformly from
  /// `1 - jitter` to `1 + jitter`. An assumption; the default, 0, adds none.
  final double jitter;

  /// Most tiles in motion at once, or null for no cap. Native concurrency
  /// is unknown; with no cap each tile keeps its own cadence. A launcher can
  /// cap it to bound frame cost; due tiles then wait for a free slot.
  final int? maxConcurrent;

  /// Pause with [WpLiveTilePauseReason.idle] this long after the last input,
  /// or never when null.
  ///
  /// Off by default: the emulator stops all motion 34–40 s after the last
  /// input (`WpLiveTileMotion.idleStopAfter`), but the Lumia is unchecked.
  final Duration? idleStopAfter;
}

/// The scheduler's pure decision core: no widgets, no tickers, no clock.
///
/// Time is always passed in, so the widget can feed it `Ticker` elapsed time
/// (deterministic under `WidgetTester.pump`) and tests can feed it anything.
///
/// Rules, so a seed always gives the same schedule:
/// - **Arming.** A tile is *armed* for one jittered interval after a base
///   time: its registration, the start of its previous motion (not its end:
///   the spike cadences are start to start), or the end of a pause.
///   [WpLiveTileScheduleEntry.interval] is read at each arming, and a null
///   interval leaves the tile unarmed until the next arming. A tile whose
///   interval may have changed (a new size or content) calls [rearm].
/// - **Idle countdown** (with [WpLiveTileSchedulerPolicy.idleStopAfter]):
///   starts at the first [register], restarts at each [noteInput] and at
///   each resume of a reason that [WpLiveTilePauseReason.resetsOnResume].
/// - **Random draws** happen at arming, in registration order when several
///   tiles arm at once.
/// - **Due order:** [takeDue] returns due tiles by due time, then by
///   registration order.
/// - **Due but can't advance:** a due tile whose `canAdvance` is false is
///   skipped and re-armed from [takeDue]'s `now`.
/// - **Concurrency:** with a cap, a due tile waits for a slot; its due time
///   doesn't change.
///
/// Contract (Freeze B, #142); implemented in #131.
class WpLiveTileSchedulerCore {
  WpLiveTileSchedulerCore({required this.policy, int? seed})
      : random = math.Random(seed);

  final WpLiveTileSchedulerPolicy policy;
  final math.Random random;

  // Insertion order is registration order.
  final Map<WpLiveTileScheduleEntry, _Slot> _slots =
      Map<WpLiveTileScheduleEntry, _Slot>.identity();
  final Set<WpLiveTilePauseReason> _reasons = <WpLiveTilePauseReason>{};
  int _nextOrder = 0;
  Duration? _lastActivity;

  /// Adds a tile at [now] and arms it from [now]. Registering a registered
  /// tile does nothing.
  void register(WpLiveTileScheduleEntry entry, Duration now) {
    if (_slots.containsKey(entry)) return;
    final slot = _Slot(entry, _nextOrder++);
    _slots[entry] = slot;
    _lastActivity ??= now;
    _arm(slot, now);
  }

  /// Arms [entry] again from [now], reading its interval afresh. For a tile
  /// whose size or content changed. Does nothing for an unregistered tile
  /// or one in motion (it re-arms when its motion started).
  void rearm(WpLiveTileScheduleEntry entry, Duration now) {
    final slot = _slots[entry];
    if (slot == null || slot.inMotion) return;
    _arm(slot, now);
  }

  /// Removes a tile and frees its slot. A motion in progress is left to
  /// finish; a later [completed] for it does nothing.
  void unregister(WpLiveTileScheduleEntry entry) {
    _slots.remove(entry);
  }

  /// Reports that [entry]'s motion finished, freeing its slot. Does not
  /// re-arm it: it was armed when the motion started.
  void completed(WpLiveTileScheduleEntry entry) {
    _slots[entry]?.inMotion = false;
  }

  /// Records user input at [now], for the idle stop. Ends an
  /// [WpLiveTilePauseReason.idle] pause (as [resume] would) and restarts
  /// the countdown. Does nothing when the policy has no idle stop.
  void noteInput(Duration now) {
    if (policy.idleStopAfter == null) return;
    _lastActivity = now;
    resume(WpLiveTilePauseReason.idle, now);
  }

  /// Adds a pause reason. Running motions finish; nothing new starts.
  void pause(WpLiveTilePauseReason reason) {
    _reasons.add(reason);
  }

  /// Removes a pause reason at [now].
  ///
  /// When [reason] [WpLiveTilePauseReason.resetsOnResume], every tile is
  /// reset at once, even if other reasons remain, and the idle countdown
  /// restarts from [now]. When no reason is left, every tile is re-armed
  /// from [now].
  ///
  /// Details the rules above leave open:
  /// - removing a reason that isn't active does nothing;
  /// - tiles are reset in registration order, and a reset doesn't free a
  ///   motion's slot: [completed] does, when the tile's future completes;
  /// - the re-arm covers tiles in motion too, so a pause pushes their next
  ///   start back like any other tile's;
  /// - a resetting resume also ends an active [WpLiveTilePauseReason.idle]
  ///   pause: otherwise tiles would reset and then stay frozen until the
  ///   next input, and restarting the countdown would mean nothing;
  /// - a direct `resume(idle)` doesn't restart the countdown (only
  ///   [noteInput] does), so with the deadline already past, the next
  ///   [takeDue] pauses for idle again.
  void resume(WpLiveTilePauseReason reason, Duration now) {
    if (!_reasons.remove(reason)) return;
    if (reason.resetsOnResume) {
      for (final slot in _slots.values.toList()) {
        slot.entry.reset();
      }
      // Showing Start again counts as activity: the countdown restarts, so an
      // idle pause that was already active ends too.
      _lastActivity = now;
      _reasons.remove(WpLiveTilePauseReason.idle);
    }
    if (_reasons.isEmpty) {
      for (final slot in _slots.values.toList()) {
        _arm(slot, now);
      }
    }
  }

  Set<WpLiveTilePauseReason> get pauseReasons =>
      Set<WpLiveTilePauseReason>.unmodifiable(_reasons);

  /// The entries to start at [now], marked as started and re-armed from
  /// [now]. Mutates: a second call at the same [now] returns nothing new.
  /// Empty while paused. Also adds [WpLiveTilePauseReason.idle] when the
  /// idle deadline has passed.
  ///
  /// Tiles are considered in due order. A due tile that is in motion or
  /// can't advance is skipped; one that can advance but finds no free slot
  /// stays due and is not re-armed. Started and skipped tiles are re-armed
  /// together, in registration order, so draws don't depend on due order.
  List<WpLiveTileScheduleEntry> takeDue(Duration now) {
    final idleAt = _idleDeadline;
    if (idleAt != null && now >= idleAt) {
      _reasons.add(WpLiveTilePauseReason.idle);
    }
    if (_reasons.isNotEmpty) return const <WpLiveTileScheduleEntry>[];

    final due = <_Slot>[
      for (final slot in _slots.values)
        if (slot.dueAt != null && slot.dueAt! <= now) slot,
    ]..sort(_byDue);
    if (due.isEmpty) return const <WpLiveTileScheduleEntry>[];

    final cap = policy.maxConcurrent;
    var running = _running;
    final rearm = <_Slot>[];
    final started = <WpLiveTileScheduleEntry>[];
    for (final slot in due) {
      if (slot.inMotion || !slot.entry.canAdvance) {
        rearm.add(slot);
      } else if (cap == null || running < cap) {
        slot.inMotion = true;
        running++;
        started.add(slot.entry);
        rearm.add(slot);
      }
    }
    rearm.sort((a, b) => a.order.compareTo(b.order));
    for (final slot in rearm) {
      _arm(slot, now);
    }
    return started;
  }

  /// When [takeDue] next has something to do (a tile due, or the idle
  /// deadline), or null when nothing can happen (nothing armed, or paused).
  /// Lets the widget sleep, not poll.
  ///
  /// Never earlier than [now]. A tile that is due and can advance but has no
  /// free slot adds nothing: [completed] frees the slot, and the caller asks
  /// again then.
  Duration? nextDueAt(Duration now) {
    if (_reasons.isNotEmpty) return null;
    Duration? next = _idleDeadline;
    void consider(Duration at) {
      if (next == null || at < next!) next = at;
    }

    final hasFreeSlot =
        policy.maxConcurrent == null || _running < policy.maxConcurrent!;
    for (final slot in _slots.values) {
      final dueAt = slot.dueAt;
      if (dueAt == null) continue;
      if (dueAt > now) {
        consider(dueAt);
      } else if (slot.inMotion || !slot.entry.canAdvance) {
        consider(now); // takeDue would skip and re-arm it
      } else if (hasFreeSlot) {
        consider(dueAt);
      }
    }
    final at = next;
    if (at == null) return null;
    return at < now ? now : at;
  }

  int get _running => _slots.values.where((s) => s.inMotion).length;

  Duration? get _idleDeadline {
    final after = policy.idleStopAfter;
    final last = _lastActivity;
    if (after == null || last == null) return null;
    if (_reasons.contains(WpLiveTilePauseReason.idle)) return null;
    return last + after;
  }

  static int _byDue(_Slot a, _Slot b) {
    final byTime = a.dueAt!.compareTo(b.dueAt!);
    return byTime != 0 ? byTime : a.order.compareTo(b.order);
  }

  /// Arms [slot] for one jittered interval after [now]. Draws a random number
  /// only when the policy has jitter and the tile has an interval.
  void _arm(_Slot slot, Duration now) {
    final interval = slot.entry.interval;
    if (interval == null) {
      slot.dueAt = null;
      return;
    }
    final base = interval.isNegative ? Duration.zero : interval;
    final jitter = policy.jitter;
    if (jitter == 0) {
      slot.dueAt = now + base;
      return;
    }
    final factor = 1 - jitter + 2 * jitter * random.nextDouble();
    slot.dueAt =
        now + Duration(microseconds: (base.inMicroseconds * factor).round());
  }
}

class _Slot {
  _Slot(this.entry, this.order);

  final WpLiveTileScheduleEntry entry;
  final int order;
  Duration? dueAt;
  bool inMotion = false;
}

/// What a `WpLiveTile` finds above it to register with.
abstract interface class WpLiveTileSchedulerHandle {
  void register(WpLiveTileScheduleEntry entry);
  void unregister(WpLiveTileScheduleEntry entry);
}

/// Schedules every `WpLiveTile` below it whose `scheduled` is true.
///
/// Runs on a `Ticker`, so it stops under `TickerMode(enabled: false)` and is
/// deterministic in widget tests. It calls [WpLiveTileScheduleEntry.advance]
/// on due tiles and calls [WpLiveTileSchedulerCore.completed] when the
/// returned future completes. It reports pointer downs below it (a
/// translucent `Listener`) to [WpLiveTileSchedulerCore.noteInput].
///
/// How the widget behaves, beyond the core's rules:
/// - **Sleeping.** After each tick it asks the core for `nextDueAt` and
///   mutes its ticker until then (a timer wakes it), so an idle scheduler
///   schedules no frames. Its clock is the ticker's elapsed time, which keeps
///   counting while muted, so time is real time. Registrations, completions
///   and pause changes wake it, and are applied at the next tick.
/// - **Time** is the ticker's elapsed time, from when the scheduler mounts.
///   A tile registered in a frame is armed from the next tick, which is
///   a frame later at most.
/// - **Scrolling:** a `ScrollStartNotification` from below pauses with
///   [WpLiveTilePauseReason.scrolling] until every scrollable that started
///   has ended. Whether native tiles pause while scrolling is a hypothesis.
/// - **Inactive:** app lifecycle `hidden`, `paused` and `detached` pause
///   with [WpLiveTilePauseReason.inactive].
/// - **`TickerMode`:** when it is turned back on, every tile is re-armed
///   from that tick, so tiles that fell due while muted don't all move at
///   once. Not observed on a device.
/// - **Reduced motion** doesn't change when tiles advance: the tile decides
///   how a face change looks (`WpLiveTile.reducedMotion`).
/// - [policy] and [seed] are read once, when the scheduler mounts. Give the
///   widget a new key to change them.
///
/// Contract (Freeze B, #142); implemented in #131.
class WpLiveTileScheduler extends StatefulWidget {
  const WpLiveTileScheduler({
    super.key,
    required this.child,
    this.policy,
    this.seed,
    this.pauseReasons = const <WpLiveTilePauseReason>{},
  });

  final Widget child;

  /// Defaults to [WpLiveTileSchedulerPolicy.defaults].
  final WpLiveTileSchedulerPolicy? policy;

  /// Seeds the random source; unseeded when null.
  final int? seed;

  /// Caller-controlled pause reasons: [WpLiveTilePauseReason.offStart]
  /// while Start is not on screen, or [WpLiveTilePauseReason.caller].
  final Set<WpLiveTilePauseReason> pauseReasons;

  /// The nearest scheduler above [context], or null. Doesn't make [context]
  /// depend on it, so it is safe to call from `initState`.
  static WpLiveTileSchedulerHandle? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_SchedulerScope>()?.handle;

  @override
  State<WpLiveTileScheduler> createState() => _WpLiveTileSchedulerState();
}

class _SchedulerScope extends InheritedWidget {
  const _SchedulerScope({required this.handle, required super.child});

  final WpLiveTileSchedulerHandle handle;

  @override
  bool updateShouldNotify(_SchedulerScope oldWidget) =>
      !identical(handle, oldWidget.handle);
}

typedef _Op = void Function(Duration now);

class _WpLiveTileSchedulerState extends State<WpLiveTileScheduler>
    with WidgetsBindingObserver
    implements WpLiveTileSchedulerHandle {
  late final WpLiveTileSchedulerCore _core;
  late final Ticker _ticker;
  final List<WpLiveTileScheduleEntry> _entries = <WpLiveTileScheduleEntry>[];
  final Set<BuildContext> _scrolling = Set<BuildContext>.identity();
  List<_Op> _ops = <_Op>[];
  Timer? _timer;
  bool _sleeping = false;
  bool _tickerModeOn = true;
  bool _rearmAfterMute = false;
  bool _backgrounded = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _core = WpLiveTileSchedulerCore(
      policy: widget.policy ?? WpLiveTileSchedulerPolicy.defaults,
      seed: widget.seed,
    );
    // Not a TickerProviderStateMixin: its TickerMode handling would fight
    // the sleep mute below.
    _ticker = Ticker(_onTick, debugLabel: 'WpLiveTileScheduler');
    for (final reason in widget.pauseReasons) {
      _enqueue((_) => _core.pause(reason));
    }
    WidgetsBinding.instance.addObserver(this);
    _setBackgrounded(_isBackground(WidgetsBinding.instance.lifecycleState));
    _ticker.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // valuesOf needs Flutter 3.35; the package supports 3.22.
    // ignore: deprecated_member_use
    final on = TickerMode.of(context);
    if (on && !_tickerModeOn) _rearmAfterMute = true;
    _tickerModeOn = on;
    _syncMute();
  }

  @override
  void didUpdateWidget(WpLiveTileScheduler oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.pauseReasons;
    final after = widget.pauseReasons;
    for (final reason in after.difference(before)) {
      _enqueue((_) => _core.pause(reason));
    }
    for (final reason in before.difference(after)) {
      _enqueue((now) => _core.resume(reason, now));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  // --- handle ---------------------------------------------------------------

  @override
  void register(WpLiveTileScheduleEntry entry) => _enqueue((now) {
        if (!_entries.any((e) => identical(e, entry))) _entries.add(entry);
        _core.register(entry, now);
      });

  @override
  void unregister(WpLiveTileScheduleEntry entry) => _enqueue((_) {
        _entries.removeWhere((e) => identical(e, entry));
        _core.unregister(entry);
      });

  // --- events ---------------------------------------------------------------

  static bool _isBackground(AppLifecycleState? state) =>
      state == AppLifecycleState.hidden ||
      state == AppLifecycleState.paused ||
      state == AppLifecycleState.detached;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _setBackgrounded(_isBackground(state));

  void _setBackgrounded(bool value) {
    if (value == _backgrounded) return;
    _backgrounded = value;
    if (value) {
      _enqueue((_) => _core.pause(WpLiveTilePauseReason.inactive));
    } else {
      _enqueue((now) => _core.resume(WpLiveTilePauseReason.inactive, now));
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_core.policy.idleStopAfter == null) return;
    _enqueue(_core.noteInput);
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification is! ScrollStartNotification &&
        notification is! ScrollEndNotification) {
      return false;
    }
    final wasScrolling = _scrolling.isNotEmpty;
    // A scrollable disposed mid-scroll never sends its end.
    _scrolling.removeWhere((c) => !c.mounted);
    final context = notification.context;
    if (context != null) {
      if (notification is ScrollStartNotification) {
        _scrolling.add(context);
      } else {
        _scrolling.remove(context);
      }
    }
    final isScrolling = _scrolling.isNotEmpty;
    if (isScrolling && !wasScrolling) {
      _enqueue((_) => _core.pause(WpLiveTilePauseReason.scrolling));
    } else if (!isScrolling && wasScrolling) {
      _enqueue((now) => _core.resume(WpLiveTilePauseReason.scrolling, now));
    }
    return false;
  }

  // --- clock and sleep --------------------------------------------------------

  /// Queues [op] for the next tick, which gives it the time, and wakes.
  void _enqueue(_Op op) {
    if (_disposed) return;
    _ops.add(op);
    _wake();
  }

  void _wake() {
    _timer?.cancel();
    _timer = null;
    _sleeping = false;
    _syncMute();
  }

  void _syncMute() => _ticker.muted = !_tickerModeOn || _sleeping;

  void _onTick(Duration now) {
    if (_rearmAfterMute) {
      _rearmAfterMute = false;
      for (final entry in List<WpLiveTileScheduleEntry>.of(_entries)) {
        _core.rearm(entry, now);
      }
    }
    final ops = _ops;
    _ops = <_Op>[];
    for (final op in ops) {
      op(now);
    }
    for (final entry in _core.takeDue(now)) {
      _start(entry);
    }
    if (_disposed) return;
    final next = _core.nextDueAt(now);
    if (_ops.isNotEmpty || (next != null && next <= now)) return; // stay awake
    _sleeping = true;
    _timer?.cancel();
    _timer = next == null ? null : Timer(next - now, _wake);
    _syncMute();
  }

  void _start(WpLiveTileScheduleEntry entry) {
    Future<void> motion;
    try {
      motion = entry.advance();
    } catch (error, stack) {
      _report(error, stack);
      _enqueue((_) => _core.completed(entry));
      return;
    }
    motion.catchError(_report).whenComplete(
          () => _enqueue((_) => _core.completed(entry)),
        );
  }

  void _report(Object error, StackTrace stack) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'wp_pivot_flutter',
      context: ErrorDescription('while advancing a live tile'),
    ));
  }

  @override
  Widget build(BuildContext context) => _SchedulerScope(
        handle: this,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _onPointerDown,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
        ),
      );
}
