import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';
import 'wp_tilt_effect.dart';

// Sources, in the order they decide a value:
// - SDK: the Windows Phone 8.1 SDK's design XAML, `MenuFlyoutPresenter` and
//   `MenuFlyoutItem` styles and their theme resources (Include/abi/Xaml/
//   Design/generic.xaml and themeresources.xaml). Values are read, not copied
//   files; they are in 8.1 view pixels.
// - TK: Windows Phone Toolkit `ContextMenu` (ContextMenu.cs, MenuItem.cs,
//   Themes/Generic.xaml; WP8 build), Copyright (c) Microsoft Corporation,
//   distributed under the Microsoft Public License (MS-PL). See
//   licenses/MS-PL.txt in the package source distribution. The background
//   zoom, the dim, placement and dismissal are derived from it.
// - Provisional: neither source gives the value; it is an assumption until
//   a capture of the WP8.1 app list's context menu.

/// Geometry of [WpContextMenu]: SDK values in 8.1 view pixels, converted
/// with [viewPixelScale] at use.
@visibleForTesting
abstract final class WpContextMenuGeometry {
  /// 480-unit reference units per 8.1 view pixel. **Provisional:** a WVGA
  /// device lays out 400 view pixels across 480 (a ratio of 1.2, not found
  /// in Microsoft's documentation). The SDK's own tokens agree only roughly:
  /// `PhoneBorderThickness` 3 (8.0) against 2.5 (8.1) gives 1.2,
  /// `PhoneTouchTargetOverhang` 12 against 9.5 gives 1.26. Against the TK
  /// menu: item padding 8.5 × 1.2 = 10.2 (TK 10), font 25.5 × 1.2 = 30.6
  /// (TK 32).
  static const viewPixelScale = 1.2;

  /// SDK `MenuFlyoutPresenter.FontSize`: `TextStyleExtraLargeFontSize`.
  static const fontSize = 25.5;

  /// SDK `MenuFlyoutPresenter.CharacterSpacing`, in 1/1000 em.
  static const characterSpacing = -15.0;

  /// SDK `MenuFlyoutPresenter.FontFamily`: `PhoneFontFamilySemiLight`. The
  /// package draws it with its OFL substitute at this weight.
  static const fontWeight = FontWeight.w300;

  /// SDK `MenuFlyoutPortraitThemePadding` (19,13.5,0,26): the items' margin
  /// inside the panel.
  static const padding = EdgeInsets.fromLTRB(19, 13.5, 0, 26);

  /// SDK `MenuFlyoutItemThemePadding` (0,8.5), above and below each item.
  static const itemPadding = 8.5;

  /// SDK `MenuFlyoutPortraitBorderThemeThickness` (0,1.5): a foreground line
  /// at the top and the bottom, each followed inward by a background-coloured
  /// line of the same thickness (the template's `CenterBorder`).
  static const border = 1.5;

  /// SDK `FlyoutThemeMinHeight`.
  static const minHeight = 43.0;

  /// SDK `MenuFlyoutItemDisabledForegroundThemeBrush`: `PhoneDisabledColor`,
  /// #66 alpha of the foreground.
  static const disabledAlpha = 0x66;
}

/// Motion of [WpContextMenu].
@visibleForTesting
abstract final class WpContextMenuMotion {
  /// SDK `TopPortrait`/`BottomPortrait`: `OuterScaleTransform.ScaleX` 0 → 1,
  /// a `DoubleAnimation` with no easing (linear), from 0 to 0.38 s.
  static const widen = Duration(milliseconds: 380);

  /// SDK: `InnerScaleTransform.ScaleY` holds 0 until 0.38 s, then rises
  /// linearly to 1 at 0.50 s, and the border becomes two-sided at 0.50 s.
  static const open = Duration(milliseconds: 500);

  /// TK `OpenPopup`: the page behind scales from 1 to 0.94 about its centre.
  static const backgroundScale = 0.94;

  /// TK `OpenPopup`: 0.42 s.
  static const background = Duration(milliseconds: 420);

  /// TK `OpenPopup`: `ExponentialEase { EasingMode = EaseInOut }`, default
  /// exponent 2.
  static const backgroundCurve =
      SilverlightEasing.exponential(mode: SilverlightEasingMode.easeInOut);

  /// TK `OpenPopup` (`IsFadeEnabled`, default true): a background-coloured
  /// layer over the scaled page fades from 0 to 0.3 opacity.
  static const backgroundDim = 0.3;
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

/// The page a [WpContextMenu] opens over.
///
/// Put it around the page (or the part of it that should recede). While a
/// menu is open it does what the Toolkit's `ContextMenu` does to the page:
/// - the page scales from 1 to 0.94 about its centre over 0.42 s and a
///   background-coloured layer fades in to 0.3 over it;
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
/// review", "uninstall"): a full-width panel in the background colour with
/// a foreground line above and below, items in large semilight text. It
/// opens as the 8.1 `MenuFlyout` does: a line grows across from the touch
/// point (0.38 s), then the panel unfolds away from the owner (to 0.50 s).
/// Behind it the page recedes and dims ([WpContextMenuArea]).
///
/// Dismissed by tapping outside the menu, by an item, or by back; the menu
/// vanishes at once and the page returns over 0.42 s (TK). Needs a
/// [WpContextMenuArea] above it.
///
/// Provisional (neither source gives it):
/// - the hold delay: Flutter's long-press timeout;
/// - the item line height: the font's natural line height;
/// - the menu is laid out with both borders from the start; the SDK lays it
///   out with the owner-side border only until 0.50 s;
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
        if (!mounted || !area.mounted || boundary is! RenderRepaintBoundary) return;
        area._open(_Session(
          owner: boundary,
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
    required this.items,
    required this.touch,
    required this.setOwnerHidden,
    this.onOpened,
    this.onClosed,
  });

  final RenderRepaintBoundary owner;
  final List<WpContextMenuItem> items;
  final Offset touch;
  final ValueChanged<bool> setOwnerHidden;
  final VoidCallback? onOpened;
  final VoidCallback? onClosed;

  ui.Image? image;
  Rect ownerRect = Rect.zero;
  Offset localTouch = Offset.zero;
  bool menuVisible = true;
}

class _WpContextMenuAreaState extends State<WpContextMenuArea>
    with TickerProviderStateMixin {
  late final AnimationController _background = AnimationController(
    vsync: this,
    duration: WpContextMenuMotion.background,
  );
  late final AnimationController _menu = AnimationController(
    vsync: this,
    duration: WpContextMenuMotion.open,
  );
  _Session? _session;

  @override
  void dispose() {
    _endSession();
    _background.dispose();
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
      ..localTouch = box.globalToLocal(session.touch)
      // The owner as it is now, before it is hidden: mid-press, so with any
      // press pose (tilt) it has, which the copy keeps until the page has
      // returned. Whether the native copy keeps the pose is unknown.
      ..image = owner.toImageSync(pixelRatio: View.of(context).devicePixelRatio);
    session.setOwnerHidden(true);
    setState(() => _session = session);
    _background.forward(from: 0);
    _menu.forward(from: 0);
    session.onOpened?.call();
  }

  /// TK `ClosePopup`: the menu goes to `Closed` at once; the page animation
  /// runs in reverse, then the overlay is removed.
  void _close() {
    final session = _session;
    if (session == null || !session.menuVisible) return;
    setState(() => session.menuVisible = false);
    _menu.stop();
    _background.reverse().whenCompleteOrCancel(() {
      if (identical(_session, session) && _background.isDismissed) {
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
      animation: _background,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        key: WpContextMenu.pageKey,
        scale: 1 -
            (1 - WpContextMenuMotion.backgroundScale) *
                WpContextMenuMotion.backgroundCurve.transform(_background.value),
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
                animation: _background,
                builder: (context, _) => IgnorePointer(
                  child: ColoredBox(
                    key: WpContextMenu.dimKey,
                    color: theme.backgroundColor.withAlpha((255 *
                            WpContextMenuMotion.backgroundDim *
                            WpContextMenuMotion.backgroundCurve.transform(_background.value))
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

/// The menu, placed and animated. Its height is computed from the text
/// metrics, so placement is known before layout.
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
    // Package convention: geometry scales with width / referenceWidth; SDK
    // values are view pixels, times viewPixelScale.
    final unit = bounds.width / theme.referenceWidth * WpContextMenuGeometry.viewPixelScale;
    final fontSize = WpContextMenuGeometry.fontSize * unit;
    // Not inherited, so the measured line height is the laid-out one.
    final style = TextStyle(
      inherit: false,
      fontFamily: theme.fontFamily,
      fontSize: fontSize,
      fontWeight: WpContextMenuGeometry.fontWeight,
      letterSpacing: WpContextMenuGeometry.characterSpacing / 1000 * fontSize,
      color: theme.foregroundColor,
    );
    final textScaler = MediaQuery.textScalerOf(context);
    final painter = TextPainter(
      text: TextSpan(text: 'Mg', style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final lineHeight = painter.height;
    painter.dispose();
    final line = WpContextMenuGeometry.border * unit;
    final padding = WpContextMenuGeometry.padding * unit;
    final itemPadding = WpContextMenuGeometry.itemPadding * unit;
    final itemHeight = lineHeight + 2 * itemPadding;
    final panelHeight = math.max(
      WpContextMenuGeometry.minHeight * unit,
      padding.vertical + session.items.length * itemHeight,
    );
    final menuHeight = panelHeight + 4 * line;
    final place = wpContextMenuPlacement(
      bounds: bounds,
      owner: session.ownerRect,
      touchY: session.localTouch.dy,
      menuHeight: menuHeight,
    );
    // TK SetRenderTransform: the horizontal origin is the touch point.
    // The 8.1 template doesn't set one (provisional).
    final originX = (session.localTouch.dx / bounds.width).clamp(0.0, 1.0);

    final panel = Container(
      key: WpContextMenu.panelKey,
      height: panelHeight,
      color: theme.backgroundColor,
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
              lineHeight: lineHeight,
              padding: itemPadding,
              onTap: onItemTap,
            ),
        ],
      ),
    );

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
              final elapsed = progress.value * WpContextMenuMotion.open.inMicroseconds;
              final widen = WpContextMenuMotion.widen.inMicroseconds;
              final scaleX = math.min(1.0, elapsed / widen);
              final scaleY = ((elapsed - widen) /
                      (WpContextMenuMotion.open.inMicroseconds - widen))
                  .clamp(0.0, 1.0);
              final bothSides = progress.value >= 1;
              final showTop = !place.reversed || bothSides;
              final showBottom = place.reversed || bothSides;
              Widget lines(Key key, bool visible, bool foregroundFirst) => Opacity(
                    key: key,
                    opacity: visible ? 1 : 0,
                    child: Column(
                      children: [
                        for (final fg in [foregroundFirst, !foregroundFirst])
                          SizedBox(
                            height: line,
                            width: double.infinity,
                            child: ColoredBox(
                                color: fg ? theme.foregroundColor : theme.backgroundColor),
                          ),
                      ],
                    ),
                  );
              return Transform(
                key: WpContextMenu.menuKey,
                alignment: FractionalOffset(originX, 0),
                transform: Matrix4.diagonal3Values(scaleX, 1, 1),
                child: Column(
                  children: <Widget>[
                    lines(WpContextMenu.topLineKey, showTop, true),
                    Transform(
                      alignment: place.reversed ? Alignment.bottomLeft : Alignment.topLeft,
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
    required this.lineHeight,
    required this.padding,
    required this.onTap,
  });

  final WpContextMenuItem item;
  final TextStyle style;
  final TextScaler textScaler;
  final double lineHeight;
  final double padding;
  final ValueChanged<WpContextMenuItem> onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = item.onTap != null;
    // TK MenuItem: TiltEffect on. The 8.1 item uses PointerDownThemeAnimation,
    // whose values are not in the XAML (provisional).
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
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: padding),
            child: SizedBox(
              height: lineHeight,
              child: Text(
                item.text,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                textScaler: textScaler,
                style: enabled
                    ? style
                    : style.copyWith(
                        color: style.color!.withAlpha(WpContextMenuGeometry.disabledAlpha)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
