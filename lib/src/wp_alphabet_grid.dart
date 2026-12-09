import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';

/// Builds the visual contents of one alphabet cell.
///
/// Activation and accessibility remain owned by [WpAlphabetGrid].
typedef WpAlphabetCellBuilder = Widget Function(
  BuildContext context,
  String letter,
  bool enabled,
);

/// Measured Windows Phone 8.1 WVGA alphabet-grid geometry.
///
/// Values are reference units in a 480-unit-wide coordinate space.
@visibleForTesting
abstract final class WpAlphabetGridGeometry {
  static const referenceWidth = 480.0;
  static const horizontalMargin = 24.0;
  static const topMargin = 19.0;
  static const cellSize = 99.0;
  static const gutter = 12.0;
  static const columns = 4;

  /// Black at 0xAA: app-list pixels behind the grid read at 1/3 of their
  /// level in the WP8.1 emulator captures (white text 255 -> 85; accent
  /// (62,101,255) -> (21,34,85)). Each row carries its own band of it, which
  /// swivels with the row.
  static const rowBackdropColor = Color(0xAA000000);
}

/// Open and close motion of [WpAlphabetGrid], fitted to WP8.1 emulator
/// captures (launcher-primitives-01: 3 open, 3 Back and 3 select trials;
/// Glance frames 30-90 ms apart).
///
/// Each row swivels about its horizontal centre line as one plane centred on
/// the grid (cells and backdrop together). Opening, a row turns from edge-on,
/// top edge away from the viewer, to flat; closing, it keeps turning the same
/// way, top edge toward the viewer, to edge-on. Rows start top to bottom, one
/// [openStagger] or [closeStagger] apart.
///
/// The 90-degree start and end angles are inferred from the rows being
/// invisible before and after (a projected height of 0), not measured. The
/// durations, staggers and curves are least-squares fits to the projected row
/// heights with an unknown per-trial input latency; frame spacing limits
/// their precision (see the PR for residuals). Treat them as provisional.
@visibleForTesting
abstract final class WpAlphabetGridMotion {
  /// Per-row open time. Fit: 115 ms (provisional; cubic in-out at 110-125 ms
  /// and other in-out or ease-in curves fit almost as well).
  static const openDuration = Duration(milliseconds: 115);

  /// Delay between successive rows starting to open. Fit: 16 ms, the value
  /// in every one of the twelve best fits on a 2 ms grid (six curve
  /// families), and the best for cubic in-out on a 0.5 ms grid.
  static const openStagger = Duration(milliseconds: 16);

  /// Provisional: Silverlight `CubicEase` EaseInOut (best of the families
  /// tried at the refined step; not identifiable from these frames alone).
  static const Curve openCurve =
      SilverlightEasing.cubic(mode: SilverlightEasingMode.easeInOut);

  /// Per-row close time. Fit: 105 ms (provisional, as [openDuration]).
  static const closeDuration = Duration(milliseconds: 105);

  /// Delay between successive rows starting to close. Fit: 18 ms, found the
  /// same way as [openStagger].
  static const closeStagger = Duration(milliseconds: 18);

  /// Provisional, as [openCurve].
  static const Curve closeCurve =
      SilverlightEasing.cubic(mode: SilverlightEasingMode.easeInOut);

  /// Viewer distance in 480-unit reference pixels, from the trapezoid of a
  /// mid-swivel row (its near edge about 2% wider than at rest, its far edge
  /// about 2% narrower).
  static const perspectiveDistance = 2000.0;

  /// Edge-on angle at which a row starts (open) or ends (close), in degrees.
  static const edgeOnDegrees = 90.0;

  /// Total open time for [rows] rows.
  static Duration openTotal(int rows) =>
      openDuration + openStagger * math.max(0, rows - 1);

  /// Total close time for [rows] rows.
  static Duration closeTotal(int rows) =>
      closeDuration + closeStagger * math.max(0, rows - 1);

  /// Signed swivel angle, in degrees, of [row] at [elapsed] into an open
  /// (positive: top edge away from the viewer; 0 is flat).
  static double openAngle(int row, Duration elapsed) {
    final local = (elapsed - openStagger * row).inMicroseconds /
        openDuration.inMicroseconds;
    final p = openCurve.transform(local.clamp(0.0, 1.0));
    return edgeOnDegrees * (1 - p);
  }

  /// Signed swivel angle of [row] at [elapsed] into a close (negative: top
  /// edge toward the viewer).
  static double closeAngle(int row, Duration elapsed) {
    final local = (elapsed - closeStagger * row).inMicroseconds /
        closeDuration.inMicroseconds;
    final p = closeCurve.transform(local.clamp(0.0, 1.0));
    return -edgeOnDegrees * p;
  }
}

/// A semantic alphabet jump grid grounded in the WP8.1 WVGA study.
///
/// The default four-column grid uses 99-unit cells, 12-unit gutters, 24-unit
/// horizontal margins, and a 19-unit top margin at a width of 480. Geometry
/// scales proportionally with its available width. Disabled letters cannot be
/// activated. The caller owns list mapping, scrolling and selection state.
///
/// With [animated] set, the grid plays the WP8.1 swivel ([WpAlphabetGridMotion])
/// when it is first built with [open] true, and again whenever [open] changes:
/// rows swivel in top to bottom, and out the same way. [onOpened] and
/// [onClosed] fire when each finishes, so the app can keep the grid mounted
/// until [onClosed] and then remove it. A typical app sets [open] to false in
/// [onSelected] (while it scrolls its list) and in [onCancel]. Input is
/// ignored while closing and once closed. Without [animated], the grid shows
/// or hides at once and still reports [onOpened] and [onClosed].
class WpAlphabetGrid extends StatefulWidget {
  const WpAlphabetGrid({
    super.key,
    required this.letters,
    required this.enabledLetters,
    required this.onSelected,
    this.onCancel,
    this.cellBuilder,
    this.columns = WpAlphabetGridGeometry.columns,
    this.enabledColor,
    this.disabledColor,
    this.foregroundColor,
    this.semanticLabel = 'Alphabet jump list',
    this.open = true,
    this.animated = false,
    this.onOpened,
    this.onClosed,
    this.rowBackdropColor,
  }) : assert(columns > 0);

  /// Letters in row-major display order.
  final List<String> letters;

  /// Letters that currently map to a destination in the caller's app list.
  final Set<String> enabledLetters;

  final ValueChanged<String> onSelected;

  /// Called when the user taps grid background or invokes dismiss/Escape.
  final VoidCallback? onCancel;

  /// Optional visual cell contents. Interaction and semantics stay built in.
  final WpAlphabetCellBuilder? cellBuilder;

  final int columns;
  final Color? enabledColor;
  final Color? disabledColor;
  final Color? foregroundColor;
  final String semanticLabel;

  /// Whether the grid is shown. Changing it plays the open or close motion
  /// when [animated] is set.
  final bool open;

  /// Whether to play the WP8.1 open and close swivel.
  final bool animated;

  /// Called when the grid has finished opening.
  final VoidCallback? onOpened;

  /// Called when the grid has finished closing; the app may remove it then.
  final VoidCallback? onClosed;

  /// A band of this colour behind each row, which swivels with the row. The
  /// WP8.1 app list uses [WpAlphabetGridGeometry.rowBackdropColor] over the
  /// list; null (the default) draws none.
  final Color? rowBackdropColor;

  @override
  State<WpAlphabetGrid> createState() => _WpAlphabetGridState();
}

enum _Phase { opening, open, closing, closed }

class _WpAlphabetGridState extends State<WpAlphabetGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock;
  late _Phase _phase;

  int get _rows => widget.letters.isEmpty
      ? 0
      : (widget.letters.length + widget.columns - 1) ~/ widget.columns;

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this)
      ..addListener(_tick)
      ..addStatusListener(_status);
    if (!widget.open) {
      _phase = _Phase.closed;
    } else if (widget.animated) {
      _start(_Phase.opening);
    } else {
      _phase = _Phase.open;
      _notifyAfterFrame(widget.onOpened);
    }
  }

  @override
  void didUpdateWidget(WpAlphabetGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open) return;
    if (widget.animated) {
      _start(widget.open ? _Phase.opening : _Phase.closing);
    } else {
      _clock.stop();
      _phase = widget.open ? _Phase.open : _Phase.closed;
      _notifyAfterFrame(widget.open ? widget.onOpened : widget.onClosed);
    }
  }

  void _start(_Phase phase) {
    _phase = phase;
    final total = phase == _Phase.opening
        ? WpAlphabetGridMotion.openTotal(_rows)
        : WpAlphabetGridMotion.closeTotal(_rows);
    _clock
      ..duration =
          total == Duration.zero ? const Duration(microseconds: 1) : total
      ..forward(from: 0);
  }

  void _notifyAfterFrame(VoidCallback? callback) {
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback();
    });
  }

  void _tick() => setState(() {});

  void _status(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (_phase == _Phase.opening) {
      setState(() => _phase = _Phase.open);
      widget.onOpened?.call();
    } else if (_phase == _Phase.closing) {
      setState(() => _phase = _Phase.closed);
      widget.onClosed?.call();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  Duration get _elapsed => (_clock.duration ?? Duration.zero) * _clock.value;

  /// Swivel angle in degrees for [row]; 0 is flat.
  double _angle(int row) {
    switch (_phase) {
      case _Phase.opening:
        return WpAlphabetGridMotion.openAngle(row, _elapsed);
      case _Phase.closing:
        return WpAlphabetGridMotion.closeAngle(row, _elapsed);
      case _Phase.open:
        return 0;
      case _Phase.closed:
        return WpAlphabetGridMotion.edgeOnDegrees;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final columns = widget.columns;
    final onCancel = widget.onCancel;
    return LayoutBuilder(
      builder: (context, constraints) {
        assert(
          constraints.hasBoundedWidth,
          'WpAlphabetGrid requires a bounded width.',
        );
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : theme.referenceWidth;
        final scale = width / theme.referenceWidth;
        final margin = WpAlphabetGridGeometry.horizontalMargin * scale;
        final topMargin = WpAlphabetGridGeometry.topMargin * scale;
        final gutter = WpAlphabetGridGeometry.gutter * scale;
        final referenceCellSize = (theme.referenceWidth -
                WpAlphabetGridGeometry.horizontalMargin * 2 -
                WpAlphabetGridGeometry.gutter * (columns - 1)) /
            columns;
        final cellSize = referenceCellSize * scale;
        final rows = _rows;
        final height =
            topMargin + rows * cellSize + (rows > 0 ? (rows - 1) * gutter : 0);
        final pitch = cellSize + gutter;
        final interactive = _phase == _Phase.open || _phase == _Phase.opening;

        Widget grid = SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onCancel,
                  excludeFromSemantics: true,
                  child: const SizedBox.expand(),
                ),
              ),
              for (var row = 0; row < rows; row++)
                _row(
                  context: context,
                  row: row,
                  rows: rows,
                  width: width,
                  height: height,
                  margin: margin,
                  topMargin: topMargin,
                  gutter: gutter,
                  pitch: pitch,
                  cellSize: cellSize,
                  scale: scale,
                  theme: theme,
                ),
            ],
          ),
        );

        if (!interactive) grid = IgnorePointer(child: grid);

        grid = Semantics(
          container: true,
          explicitChildNodes: true,
          label: widget.semanticLabel,
          onDismiss: interactive ? onCancel : null,
          child: grid,
        );

        if (onCancel == null || !interactive) return grid;
        return Shortcuts(
          shortcuts: <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.escape): const DismissIntent(),
          },
          child: Actions(
            actions: <Type, Action<Intent>>{
              DismissIntent: CallbackAction<DismissIntent>(
                onInvoke: (_) {
                  onCancel();
                  return null;
                },
              ),
            },
            child: grid,
          ),
        );
      },
    );
  }

  Widget _row({
    required BuildContext context,
    required int row,
    required int rows,
    required double width,
    required double height,
    required double margin,
    required double topMargin,
    required double gutter,
    required double pitch,
    required double cellSize,
    required double scale,
    required WpPhoneThemeData theme,
  }) {
    final cellTop = topMargin + row * pitch;
    // The row's band reaches half a gutter either side of its cells; the
    // first and last bands reach the grid's edges.
    final bandTop = row == 0 ? 0.0 : cellTop - gutter / 2;
    final bandBottom =
        row == rows - 1 ? height : cellTop + cellSize + gutter / 2;
    final angle = _angle(row);
    final first = row * widget.columns;
    final last = math.min(first + widget.columns, widget.letters.length);

    Widget band = Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        if (widget.rowBackdropColor != null)
          Positioned.fill(
            child: ColoredBox(color: widget.rowBackdropColor!),
          ),
        for (var index = first; index < last; index++)
          _positionedCell(
            context: context,
            column: index - first,
            letter: widget.letters[index],
            isEnabled: widget.enabledLetters.contains(widget.letters[index]),
            margin: margin,
            top: cellTop - bandTop,
            gutter: gutter,
            cellSize: cellSize,
            scale: scale,
            theme: theme,
          ),
      ],
    );

    if (angle != 0) {
      if (angle.abs() >= WpAlphabetGridMotion.edgeOnDegrees) {
        band = Visibility.maintain(visible: false, child: band);
      } else {
        // Swivel about the cells' horizontal centre line, x at the grid's
        // centre; w = 1 - z/d draws points toward the viewer (z > 0) larger.
        final t = angle * math.pi / 180;
        final d = WpAlphabetGridMotion.perspectiveDistance * scale;
        final pivot = Offset(width / 2, cellTop - bandTop + cellSize / 2);
        final transform = Matrix4.translationValues(pivot.dx, pivot.dy, 0)
          ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / d))
          ..multiply(Matrix4.rotationX(t))
          ..multiply(Matrix4.translationValues(-pivot.dx, -pivot.dy, 0));
        band = Transform(transform: transform, child: band);
      }
    }

    return Positioned(
      key: ValueKey<String>('wp-alphabet-row-$row'),
      left: 0,
      top: bandTop,
      width: width,
      height: bandBottom - bandTop,
      child: band,
    );
  }

  Widget _positionedCell({
    required BuildContext context,
    required int column,
    required String letter,
    required bool isEnabled,
    required double margin,
    required double top,
    required double gutter,
    required double cellSize,
    required double scale,
    required WpPhoneThemeData theme,
  }) {
    final contents = widget.cellBuilder?.call(context, letter, isEnabled) ??
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: EdgeInsets.only(left: 12 * scale, bottom: 4 * scale),
            child: Text(
              letter,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: TextStyle(
                color: widget.foregroundColor ?? theme.foregroundColor,
                fontFamily: theme.fontFamily,
                fontSize: 50 * scale,
                fontWeight: FontWeight.w300,
                height: 1,
              ),
            ),
          ),
        );
    final onTap = isEnabled ? () => widget.onSelected(letter) : null;

    return Positioned(
      key: ValueKey<String>('wp-alphabet-cell-$letter'),
      left: margin + column * (cellSize + gutter),
      top: top,
      width: cellSize,
      height: cellSize,
      child: Semantics(
        container: true,
        button: true,
        enabled: isEnabled,
        label: letter,
        onTap: onTap,
        excludeSemantics: true,
        child: Material(
          color: isEnabled
              ? widget.enabledColor ?? theme.accentColor
              : widget.disabledColor ?? theme.disabledColor,
          child: InkWell(
            canRequestFocus: isEnabled,
            onTap: onTap,
            excludeFromSemantics: true,
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            hoverColor: theme.foregroundColor.withAlpha(18),
            focusColor: theme.foregroundColor.withAlpha(38),
            child: SizedBox.expand(child: contents),
          ),
        ),
      ),
    );
  }
}
