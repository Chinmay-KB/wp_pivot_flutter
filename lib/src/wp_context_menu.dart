import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';
import 'wp_tilt_effect.dart';

// Sources, in the order they decide a value:
// - NATIVE: WP8.1 emulator captures of the app list's hold menu (Calculator,
//   menu below, and Cortana, menu above; three trials each; Glance frames
//   about 60 ms apart; D:\wpwork\captures\tiles_context_menu_02, not in git).
//   Values are 480-wide screen pixels.
// - TK: Windows Phone Toolkit `ContextMenu` (ContextMenu.cs, MenuItem.cs,
//   Themes/Generic.xaml; WP8 build), Copyright (c) Microsoft Corporation,
//   distributed under the Microsoft Public License (MS-PL). See
//   licenses/MS-PL.txt in the package source distribution. Its values are
//   also 480-wide pixels, and the captures agree with its colours, padding,
//   item height, line structure, placement and touch-point origin.
// - Provisional: a fit or an assumption the frames cannot pin down.
//
// The WP8.1 SDK's `MenuFlyout` (a background-coloured panel, 8.1 view
// pixels) is not what the app list draws, so none of its values are used.

/// Geometry of [WpContextMenu], in 480-unit reference pixels.
@visibleForTesting
abstract final class WpContextMenuGeometry {
  /// Item text size. NATIVE, provisional: the menu's glyphs match the app
  /// list's 25-pixel labels in the same frames to within a pixel ('a' 12/12,
  /// 'n' 13/13, 'r' 8/8, 'o' 16/15, 't' 9.5/8.5 wide) and its x-height is
  /// 17 against 16, so about 26 (TK `PhoneFontSizeLarge`, 32, is too large).
  static const fontSize = 26.0;

  /// TK `MenuItem.FontFamily`: `PhoneFontFamilySemiLight`, drawn with the
  /// package's OFL substitute at this weight.
  static const fontWeight = FontWeight.w300;

  /// Padding above and below the items. NATIVE: the white starts 64 pixels
  /// above the first baseline and ends 48 below the last (one- and two-item
  /// menus), so top + bottom = 44 around 2-pixel lines; the split is TK's
  /// top (18), leaving 26 below (TK 28).
  static const padding = EdgeInsets.fromLTRB(0, 18, 0, 26);

  /// Item pitch. NATIVE: baselines 64 apart in a two-item menu ("pin to
  /// start", "uninstall"; three trials). TK: 62 (10 + 42 + 10).
  static const itemHeight = 64.0;

  /// Text start. TK `MenuItem.Padding` left 25; NATIVE: ink from x=26.
  static const itemLeft = 25.0;

  /// Text baseline below the item's top: 64 - 2 (line) - 18 (padding).
  static const baseline = 44.0;

  /// TK: each side of the panel has two 2-pixel lines: outside, the
  /// `BorderBrush` (the page background colour), then the panel colour.
  /// NATIVE: the white reaches 2 pixels past the panel on each side, and
  /// stops 2 pixels short of the owner.
  static const line = 2.0;

  /// TK `MenuItem` `Disabled` state: the text at 0.5 opacity.
  static const disabledOpacity = 0.5;
}

/// Motion of [WpContextMenu].
@visibleForTesting
abstract final class WpContextMenuMotion {
  /// TK `Open`: the menu's `ScaleX` grows 0 → 1, linear, over 0.3 s, about
  /// the touch point. NATIVE: the line's extent grows about 3.3 widths a
  /// second, its two sides in the ratio of the touch point's distances to
  /// the edges.
  static const widen = Duration(milliseconds: 300);

  /// NATIVE (fit, provisional): then the panel unfolds away from the owner
  /// over 180 ms (TK: linear over 0.12 s, which the frames rule out: they
  /// show the unfold for three or four frames, slowing at the end). Fitted
  /// with the widen to all six trials; the best start is 0-10 ms after the
  /// widen ends, taken as 0.
  static const unfold = Duration(milliseconds: 180);

  /// NATIVE (fit, provisional): Silverlight `SineEase` EaseOut; linear over
  /// 140 ms fits next best.
  static const Curve unfoldCurve =
      SilverlightEasing.sine(mode: SilverlightEasingMode.easeOut);

  /// NATIVE: the page behind scales to 0.95 about its centre (label extents
  /// in all six trials; TK 0.94).
  static const backgroundScale = 0.95;

  /// NATIVE: the page reads at 0.6 of its brightness (white text 255 → 153);
  /// a background-coloured layer at 0.4 (TK 0.3).
  static const backgroundDim = 0.4;

  /// NATIVE (fit): the page recedes over 460 ms, starting with the menu,
  /// accelerating: Silverlight `ExponentialEase` EaseIn, exponent 2 (TK:
  /// 0.42 s, EaseInOut). The scale follows the dim frame for frame.
  static const background = Duration(milliseconds: 460);

  /// NATIVE (fit): see [background].
  static const Curve backgroundCurve =
      SilverlightEasing.exponential(mode: SilverlightEasingMode.easeIn);

  /// NATIVE (fit): after a dismissal the page returns over 300 ms, also
  /// accelerating (the same curve, played forward, not reversed).
  static const backgroundReturn = Duration(milliseconds: 300);

  /// NATIVE (fit): see [backgroundReturn].
  static const Curve backgroundReturnCurve =
      SilverlightEasing.exponential(mode: SilverlightEasingMode.easeIn);

  /// Total open time.
  static Duration get open => widen + unfold;
}

/// One entry of a [WpContextMenu], such as "pin to start".
@immutable
class WpContextMenuItem {
  const WpContextMenuItem({required this.text, this.onTap, this.semanticLabel});

  final String text;

  /// Runs after the menu starts closing (TK `MenuItem.OnClick` closes the
  /// menu, then raises `Click`). Null shows the item disabled.
  final VoidCallback? onTap;

  final String? semanticLabel;
}

/// Where a portrait menu goes: TK `AdjustContextMenuPositionForPortraitMode`.
///
/// Below the owner when it fits, else above it (reversed), else at [touchY]
/// (above it if needed), else aligned to the bottom of [bounds] (and to its
/// top if the menu is taller than [bounds]). Returns the menu's top and
/// whether it is reversed (it unfolds upward).
@visibleForTesting
({double top, bool reversed}) wpContextMenuPlacement({
  required Rect bounds,
  required Rect owner,
  required double? touchY,
  required double menuHeight,
}) {
  final lowestTop = bounds.bottom - menuHeight;
  final highestBottom = bounds.top + menuHeight;
  var notEnoughRoom = false;
  var y = 0.0;
  var reversed = false;
  if (bounds.height <= menuHeight) {
    notEnoughRoom = true;
  } else if (owner.bottom <= lowestTop) {
    y = owner.bottom;
  } else if (owner.top >= highestBottom) {
    y = owner.top - menuHeight;
    reversed = true;
  } else if (touchY != null && touchY >= 0) {
    y = touchY;
    if (y <= lowestTop) {
      reversed = false;
    } else if (y >= highestBottom) {
      y -= menuHeight;
      reversed = true;
    } else {
      notEnoughRoom = true;
    }
  } else {
    notEnoughRoom = true;
  }
  if (notEnoughRoom) {
    y = lowestTop;
    reversed = true;
    if (y <= bounds.top) {
      y = bounds.top;
      reversed = false;
    }
  }
  return (top: y, reversed: reversed);
}

/// A [WpContextMenu] child that reports which part of itself the menu
/// should sit against.
///
/// Natively the held element can differ from the visual box an app builds
/// around it: in the WP8.1 app list it starts 5 pixels lower than a
/// [WpAppListRow]'s 74-pixel slot and is 73 pixels tall (#176), so the menu
/// sits 5 pixels lower than it would against the slot. A [WpContextMenu]
/// whose direct child implements this places the menu against
/// [contextMenuOwnerRect]; any other child is placed against its own box.
abstract interface class WpContextMenuOwner {
  /// The owner's rectangle in the child's own coordinates, for the child
  /// laid out at [size]. It may reach outside the child.
  Rect contextMenuOwnerRect(Size size);
}

/// The page a [WpContextMenu] opens over.
///
/// Put it around the page (or the part of it that should recede). While a
/// menu is open it does what the WP8.1 app list does to the page:
/// - the page scales to 0.95 about its centre and a background-coloured
///   layer fades in to 0.4 over it, over 460 ms, accelerating; after a
///   dismissal both return over 300 ms, also accelerating;
/// - the menu's owner is drawn on top, unscaled and undimmed, from a
///   snapshot taken when the menu opens (the live owner is hidden);
/// - the menu spans the area's full width, below or above the owner.
///
/// Unlike the Toolkit, which freezes the page in a bitmap, the page stays
/// live while it is scaled; it gets no input while a menu is open.
/// Portrait only.
class WpContextMenuArea extends StatefulWidget {
  const WpContextMenuArea({super.key, required this.child});

  final Widget child;

  @override
  State<WpContextMenuArea> createState() => _WpContextMenuAreaState();
}

/// A widget that opens a Windows Phone context menu when held.
///
/// Reproduces the WP8.1 app list's hold menu ("pin to start", "rate and
/// review", "uninstall"), measured on the emulator: a full-width panel in
/// the theme's foreground colour (white in the dark theme) with items in
/// the background colour, 64 pixels each, text from x=25. It opens as the
/// Toolkit's `ContextMenu` does: a line grows across from the touch point
/// (300 ms, linear), then the panel unfolds away from the owner (180 ms).
/// Behind it the page recedes and dims ([WpContextMenuArea]).
///
/// Dismissed by tapping outside the menu, by an item, or by back; the menu
/// vanishes at once and the page returns. Needs a [WpContextMenuArea] above
/// it.
///
/// The menu starts 2 pixels below its owner's rectangle (or ends 2 pixels
/// above it). That rectangle is the child's box, or the one the child
/// reports if it is a [WpContextMenuOwner]; [WpAppListRow] reports the WP8.1
/// app list's (1 pixel above the icon, 73 pixels tall).
///
/// Provisional:
/// - the hold delay: Flutter's long-press timeout (natively the menu starts
///   about 0.7 s after the touch-down event is sent, including an unknown
///   input latency);
/// - the text size (26), the unfold's length and curve (fits);
/// - a sideloaded app's two-item menu natively has a blank 64-pixel slot
///   after its last item (cause unknown); the menu lays out only [items];
/// - the menu opens one frame after the hold (the owner is snapshot once
///   painted).
///
/// Not implemented from the Toolkit: closing when the finger lifts within
/// 0.3 s of the menu opening, Escape, closing on an orientation or size
/// change, landscape placement, and the `IsZoomEnabled`/`IsFadeEnabled`
/// switches.
class WpContextMenu extends StatefulWidget {
  const WpContextMenu({
    super.key,
    required this.items,
    required this.child,
    this.enabled = true,
    this.onOpened,
    this.onClosed,
  });

  final List<WpContextMenuItem> items;
  final Widget child;

  /// When false, holding does nothing.
  final bool enabled;
  final VoidCallback? onOpened;

  /// Called when the page has returned and the owner is live again.
  final VoidCallback? onClosed;

  /// Keys for tests and measurement.
  static const menuKey = ValueKey<String>('wp-context-menu');
  static const panelKey = ValueKey<String>('wp-context-menu-panel');
  static const pageKey = ValueKey<String>('wp-context-menu-page');
  static const dimKey = ValueKey<String>('wp-context-menu-dim');
  static const ownerKey = ValueKey<String>('wp-context-menu-owner');
  static const topLineKey = ValueKey<String>('wp-context-menu-line-top');
  static const bottomLineKey = ValueKey<String>('wp-context-menu-line-bottom');
  static ValueKey<String> itemKey(int index) =>
      ValueKey<String>('wp-context-menu-item-$index');

  @override
  State<WpContextMenu> createState() => _WpContextMenuState();
}

class _WpContextMenuState extends State<WpContextMenu> {
  final _boundary = GlobalKey();
  bool _hidden = false;

  void _setHidden(bool hidden) {
    if (mounted && hidden != _hidden) setState(() => _hidden = hidden);
  }

  void _onLongPressStart(LongPressStartDetails details) {
    final area = context.findAncestorStateOfType<_WpContextMenuAreaState>();
    assert(area != null, 'WpContextMenu needs a WpContextMenuArea above it.');
    if (area == null || widget.items.isEmpty) return;
    // The owner usually needs a repaint here (its press pose changed), and a
    // snapshot needs a painted boundary: open after the next frame. So the
    // menu starts one frame after the hold.
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        final boundary = _boundary.currentContext?.findRenderObject();
        if (!mounted || !area.mounted || boundary is! RenderRepaintBoundary) {
          return;
        }
        final Object child = widget.child;
        area._open(_Session(
          owner: boundary,
          ownerBounds: child is WpContextMenuOwner
              ? child.contextMenuOwnerRect(boundary.size)
              : Offset.zero & boundary.size,
          items: widget.items,
          touch: details.globalPosition,
          setOwnerHidden: _setHidden,
          onOpened: widget.onOpened,
          onClosed: widget.onClosed,
        ));
      })
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPressStart: widget.enabled ? _onLongPressStart : null,
      child: Opacity(
        opacity: _hidden ? 0 : 1,
        child: RepaintBoundary(key: _boundary, child: widget.child),
      ),
    );
  }
}

class _Session {
  _Session({
    required this.owner,
    required this.ownerBounds,
    required this.items,
    required this.touch,
    required this.setOwnerHidden,
    this.onOpened,
    this.onClosed,
  });

  final RenderRepaintBoundary owner;

  /// Where the menu is placed against, in the owner's coordinates.
  final Rect ownerBounds;
  final List<WpContextMenuItem> items;
  final Offset touch;
  final ValueChanged<bool> setOwnerHidden;
  final VoidCallback? onOpened;
  final VoidCallback? onClosed;

  ui.Image? image;

  /// The snapshot's rectangle in the area.
  Rect ownerRect = Rect.zero;

  /// [ownerBounds] in the area: what placement uses.
  Rect placementRect = Rect.zero;
  Offset localTouch = Offset.zero;
  bool menuVisible = true;
}

class _WpContextMenuAreaState extends State<WpContextMenuArea>
    with TickerProviderStateMixin {
  late final AnimationController _background = AnimationController(
    vsync: this,
    duration: WpContextMenuMotion.background,
  );
  late final AnimationController _return = AnimationController(
    vsync: this,
    duration: WpContextMenuMotion.backgroundReturn,
  );
  late final AnimationController _menu = AnimationController(
    vsync: this,
    duration: WpContextMenuMotion.open,
  );
  late final Listenable _page = Listenable.merge([_background, _return]);
  _Session? _session;

  double _returnFrom = 0;

  double get _amount {
    final session = _session;
    if (session == null) return 0;
    if (session.menuVisible) {
      return WpContextMenuMotion.backgroundCurve.transform(_background.value);
    }
    return _returnFrom *
        (1 -
            WpContextMenuMotion.backgroundReturnCurve.transform(_return.value));
  }

  @override
  void dispose() {
    _endSession();
    _background.dispose();
    _return.dispose();
    _menu.dispose();
    super.dispose();
  }

  void _open(_Session session) {
    if (_session != null) _endSession();
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    final owner = session.owner;
    final origin = owner.localToGlobal(Offset.zero, ancestor: box);
    session
      ..ownerRect = origin & owner.size
      ..placementRect = session.ownerBounds.shift(origin)
      ..localTouch = box.globalToLocal(session.touch)
      // The owner as it is now, before it is hidden: mid-press, so with any
      // press pose (tilt) it has, which the copy keeps until the page has
      // returned. Whether the native copy keeps the pose is unknown.
      ..image =
          owner.toImageSync(pixelRatio: View.of(context).devicePixelRatio);
    session.setOwnerHidden(true);
    setState(() => _session = session);
    _return.value = 0;
    _background.forward(from: 0);
    _menu.forward(from: 0);
    session.onOpened?.call();
  }

  /// TK `ClosePopup`, NATIVE: the menu vanishes at once and the page
  /// returns ([WpContextMenuMotion.backgroundReturn]), then the overlay is
  /// removed.
  void _close() {
    final session = _session;
    if (session == null || !session.menuVisible) return;
    _returnFrom = _amount;
    setState(() => session.menuVisible = false);
    _menu.stop();
    _background.stop();
    _return.forward(from: 0).whenCompleteOrCancel(() {
      if (identical(_session, session) && _return.isCompleted) {
        _endSession();
        if (mounted) setState(() {});
      }
    });
  }

  void _endSession() {
    final session = _session;
    if (session == null) return;
    _session = null;
    session.image?.dispose();
    session.setOwnerHidden(false);
    session.onClosed?.call();
  }

  void _onItemTap(WpContextMenuItem item) {
    _close();
    item.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final session = _session;
    final page = AnimatedBuilder(
      animation: _page,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        key: WpContextMenu.pageKey,
        scale: 1 - (1 - WpContextMenuMotion.backgroundScale) * _amount,
        child: child,
      ),
    );
    return PopScope(
      canPop: session == null,
      // onPopInvokedWithResult needs Flutter 3.24; the package supports 3.22.
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (!didPop) _close();
      },
      child: ColoredBox(
        // TK: a layer of PhoneBackgroundBrush behind the scaled page.
        color: theme.backgroundColor,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            IgnorePointer(ignoring: session != null, child: page),
            if (session != null) ...[
              AnimatedBuilder(
                animation: _page,
                builder: (context, _) => IgnorePointer(
                  child: ColoredBox(
                    key: WpContextMenu.dimKey,
                    color: theme.backgroundColor.withAlpha(
                        (255 * WpContextMenuMotion.backgroundDim * _amount)
                            .round()),
                  ),
                ),
              ),
              // TK: a release anywhere outside the menu closes it.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _close,
                child: const SizedBox.expand(),
              ),
              Positioned.fromRect(
                rect: session.ownerRect,
                child: IgnorePointer(
                  child: RawImage(
                    key: WpContextMenu.ownerKey,
                    image: session.image,
                    fit: BoxFit.fill,
                  ),
                ),
              ),
              if (session.menuVisible)
                LayoutBuilder(
                  builder: (context, constraints) => _MenuLayer(
                    bounds: Offset.zero & constraints.biggest,
                    session: session,
                    progress: _menu,
                    theme: theme,
                    onItemTap: _onItemTap,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The menu, placed and animated. Its height follows from the item count,
/// so placement is known before layout.
class _MenuLayer extends StatelessWidget {
  const _MenuLayer({
    required this.bounds,
    required this.session,
    required this.progress,
    required this.theme,
    required this.onItemTap,
  });

  final Rect bounds;
  final _Session session;
  final Animation<double> progress;
  final WpPhoneThemeData theme;
  final ValueChanged<WpContextMenuItem> onItemTap;

  @override
  Widget build(BuildContext context) {
    // Package convention: geometry scales with width / referenceWidth.
    final unit = bounds.width / theme.referenceWidth;
    final fontSize = WpContextMenuGeometry.fontSize * unit;
    // TK: the panel is white in the dark theme and black in the light one,
    // with text in the page background colour: the theme's colours swapped.
    final panelColor = theme.foregroundColor;
    final style = TextStyle(
      inherit: false,
      fontFamily: theme.fontFamily,
      fontSize: fontSize,
      fontWeight: WpContextMenuGeometry.fontWeight,
      color: theme.backgroundColor,
    );
    final textScaler = MediaQuery.textScalerOf(context);
    final line = WpContextMenuGeometry.line * unit;
    final padding = WpContextMenuGeometry.padding * unit;
    final itemHeight = WpContextMenuGeometry.itemHeight * unit;
    final panelHeight = padding.vertical + session.items.length * itemHeight;
    final menuHeight = panelHeight + 4 * line;
    final place = wpContextMenuPlacement(
      bounds: bounds,
      owner: session.placementRect,
      touchY: session.localTouch.dy,
      menuHeight: menuHeight,
    );
    // TK SetRenderTransform: the horizontal origin is the touch point.
    final originX = (session.localTouch.dx / bounds.width).clamp(0.0, 1.0);

    final panel = Container(
      key: WpContextMenu.panelKey,
      height: panelHeight,
      color: panelColor,
      padding: padding,
      alignment: Alignment.topLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < session.items.length; i++)
            _Item(
              key: WpContextMenu.itemKey(i),
              item: session.items[i],
              style: style,
              textScaler: textScaler,
              height: itemHeight,
              left: WpContextMenuGeometry.itemLeft * unit,
              baseline: WpContextMenuGeometry.baseline * unit,
              onTap: onItemTap,
            ),
        ],
      ),
    );

    // The background-coloured line outside, the panel's inside.
    Widget lines(Key key, bool visible, bool top) {
      final outerFirst = top;
      return Opacity(
        key: key,
        opacity: visible ? 1 : 0,
        child: Column(
          children: [
            for (final outer in [outerFirst, !outerFirst])
              SizedBox(
                height: line,
                width: double.infinity,
                child: ColoredBox(
                  color: outer ? theme.backgroundColor : panelColor,
                ),
              ),
          ],
        ),
      );
    }

    return Stack(
      children: <Widget>[
        Positioned(
          left: bounds.left,
          top: place.top,
          width: bounds.width,
          height: menuHeight,
          child: AnimatedBuilder(
            animation: progress,
            child: panel,
            builder: (context, panel) {
              final elapsed =
                  progress.value * WpContextMenuMotion.open.inMicroseconds;
              final widen = WpContextMenuMotion.widen.inMicroseconds;
              final unfold = WpContextMenuMotion.unfold.inMicroseconds;
              final scaleX = math.min(1.0, elapsed / widen);
              final scaleY = WpContextMenuMotion.unfoldCurve
                  .transform(((elapsed - widen) / unfold).clamp(0.0, 1.0));
              // TK: the far side's lines appear as the unfold ends.
              final done = progress.value >= 1;
              final showTop = !place.reversed || done;
              final showBottom = place.reversed || done;
              return Transform(
                key: WpContextMenu.menuKey,
                alignment: FractionalOffset(originX, 0),
                transform: Matrix4.diagonal3Values(scaleX, 1, 1),
                child: Column(
                  children: <Widget>[
                    lines(WpContextMenu.topLineKey, showTop, true),
                    Transform(
                      alignment: place.reversed
                          ? Alignment.bottomLeft
                          : Alignment.topLeft,
                      transform: Matrix4.diagonal3Values(1, scaleY, 1),
                      child: panel,
                    ),
                    lines(WpContextMenu.bottomLineKey, showBottom, false),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    super.key,
    required this.item,
    required this.style,
    required this.textScaler,
    required this.height,
    required this.left,
    required this.baseline,
    required this.onTap,
  });

  final WpContextMenuItem item;
  final TextStyle style;
  final TextScaler textScaler;
  final double height;
  final double left;
  final double baseline;
  final ValueChanged<WpContextMenuItem> onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = item.onTap != null;
    // TK MenuItem: TiltEffect on.
    return WpTiltEffect(
      enabled: enabled,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: item.semanticLabel ?? item.text,
        onTap: enabled ? () => onTap(item) : null,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => onTap(item) : null,
          child: SizedBox(
            height: height,
            child: ClipRect(
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: EdgeInsets.only(left: left),
                  child: Baseline(
                    baseline: baseline,
                    baselineType: TextBaseline.alphabetic,
                    child: Text(
                      item.text,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      textScaler: textScaler,
                      style: enabled
                          ? style
                          : style.copyWith(
                              color: style.color!.withAlpha(
                                (255 * WpContextMenuGeometry.disabledOpacity)
                                    .round(),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
