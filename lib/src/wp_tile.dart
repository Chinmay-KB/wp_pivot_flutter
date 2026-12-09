import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'live_tile/start_background.dart';
import 'live_tile/tile_size.dart';
import 'wp_phone_theme.dart';
import 'wp_tile_grid_scale.dart';
import 'wp_tilt_effect.dart';

/// A reusable Windows Phone tile surface.
///
/// The parent determines the tile's width and height, so the same primitive can
/// represent square or rectangular tiles. [editing] is controlled by the
/// caller; this widget does not persist, pin, unpin, or resize application data.
class WpTile extends StatefulWidget {
  const WpTile({
    super.key,
    required this.child,
    this.label,
    this.semanticLabel,
    this.color,
    this.onTap,
    this.onLongPress,
    this.editing = false,
    this.onUnpin,
    this.onResize,
    this.size = WpTileSize.medium,
    this.showsStartBackground = false,
  });

  final Widget child;

  /// Optional text rendered along the tile's lower edge.
  final String? label;

  /// Accessibility label. Falls back to [label] when omitted.
  final String? semanticLabel;

  /// Tile surface color. Defaults to [WpPhoneThemeData.accentColor].
  final Color? color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Whether caller-controlled edit affordances are visible.
  final bool editing;

  /// Called from the 45-reference-unit unpin affordance when provided.
  final VoidCallback? onUnpin;

  /// Called from the 46-reference-unit resize affordance when provided.
  final VoidCallback? onResize;

  /// The tile's Start size. Sets the reference scale (the parent's width
  /// divided by the size's reference width) and where the edit affordances
  /// sit: their offsets from the tile's top-right and bottom-right corners
  /// were measured on a medium tile, and are assumed to hold for small and
  /// wide (#132).
  final WpTileSize size;

  /// Whether the tile's surface shows the `WpStartBackground` above it
  /// instead of [color] (Windows Phone 8.1 transparent tiles, LT-BG, a
  /// hypothesis until captured). The caller sets it for tiles that would show
  /// the accent colour. Without a `WpStartBackground` above, [color] is
  /// used.
  ///
  /// The tile paints the part of the background image under its own
  /// rectangle, so the image stays put as Start scrolls (by the
  /// background's parallax) while tiles move over it. Press tilt applies
  /// to the painted surface. Contract: Freeze B, #142.
  final bool showsStartBackground;

  @override
  State<WpTile> createState() => _WpTileState();
}

class _WpTileState extends State<WpTile> {
  final LayerLink _layerLink = LayerLink();
  final OverlayPortalController _overlayController = OverlayPortalController();
  bool _syncScheduled = false;

  bool get _showsEditOverlay =>
      widget.editing && (widget.onUnpin != null || widget.onResize != null);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleOverlaySync();
  }

  @override
  void didUpdateWidget(covariant WpTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleOverlaySync();
  }

  void _scheduleOverlaySync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (!mounted) return;
      if (_showsEditOverlay) {
        _overlayController.show();
      } else {
        _overlayController.hide();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final effectiveLabel = widget.semanticLabel ?? widget.label;
    final interactive = widget.onTap != null || widget.onLongPress != null;
    final showsBackground = widget.showsStartBackground &&
        WpStartBackground.maybeOf(context) != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        assert(
          constraints.hasBoundedWidth && constraints.hasBoundedHeight,
          'WpTile requires a parent-provided width and height.',
        );
        final referenceWidth = _referenceExtent(widget.size.columnSpan);
        // In a grid, its scale: mid-resize the tile's own width is between
        // two sizes and would scale the buttons by up to about 2.
        final referenceScale = WpTileGridScale.maybeOf(context) ??
            constraints.maxWidth / referenceWidth;
        // The buttons sit on the tile's corners as laid out, which mid-resize
        // differ from its size class's.
        final corner = Offset(constraints.maxWidth, constraints.maxHeight);
        return OverlayPortal(
          controller: _overlayController,
          overlayChildBuilder: (context) => Stack(
            children: <Widget>[
              if (widget.onUnpin != null)
                _editFollower(
                  center: Offset(corner.dx, 0),
                  visualSize: _editButtonDiameter * referenceScale,
                  semanticLabel: _editLabel('Unpin', effectiveLabel),
                  foregroundColor: theme.foregroundColor,
                  glyphColor: theme.backgroundColor,
                  onPressed: widget.onUnpin!,
                  glyph: _TileEditGlyph.unpin,
                ),
              if (widget.onResize != null)
                _editFollower(
                  center: corner,
                  visualSize: _editButtonDiameter * referenceScale,
                  semanticLabel: _editLabel('Resize', effectiveLabel),
                  foregroundColor: theme.foregroundColor,
                  glyphColor: theme.backgroundColor,
                  onPressed: widget.onResize!,
                  glyph: _resizeGlyph(widget.size),
                ),
            ],
          ),
          child: CompositedTransformTarget(
            link: _layerLink,
            child: WpTiltEffect(
              enabled: interactive,
              child: Semantics(
                container: true,
                button: interactive,
                enabled: interactive,
                label: effectiveLabel,
                excludeSemantics: effectiveLabel != null,
                onTap: widget.onTap,
                onLongPress: widget.onLongPress,
                child: Material(
                  color: showsBackground
                      ? const Color(0x00000000)
                      : widget.color ?? theme.accentColor,
                  child: InkWell(
                    excludeFromSemantics: true,
                    onTap: widget.onTap,
                    onLongPress: widget.onLongPress,
                    splashFactory: NoSplash.splashFactory,
                    highlightColor: Colors.transparent,
                    hoverColor: theme.foregroundColor.withAlpha(18),
                    focusColor: theme.foregroundColor.withAlpha(38),
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        if (showsBackground) const WpStartBackgroundSurface(),
                        if (showsBackground)
                          WpStartBackgroundTileMarker(child: widget.child)
                        else
                          widget.child,
                        if (widget.label != null)
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 6,
                            child: Text(
                              widget.label!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: theme.foregroundColor,
                                fontFamily: theme.fontFamily,
                                fontSize: 18,
                                fontWeight: FontWeight.w400,
                                height: 1,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _editFollower({
    required Offset center,
    required double visualSize,
    required String semanticLabel,
    required Color foregroundColor,
    required Color glyphColor,
    required VoidCallback onPressed,
    required _TileEditGlyph glyph,
  }) {
    final hitSize = visualSize < 44 ? 44.0 : visualSize;
    return CompositedTransformFollower(
      link: _layerLink,
      showWhenUnlinked: false,
      offset: center - Offset(hitSize / 2, hitSize / 2),
      child: _TileEditButton(
        hitSize: hitSize,
        visualSize: visualSize,
        semanticLabel: semanticLabel,
        foregroundColor: foregroundColor,
        glyphColor: glyphColor,
        onPressed: onPressed,
        glyph: glyph,
      ),
    );
  }

  static String _editLabel(String action, String? tileLabel) {
    return tileLabel == null ? action : '$action $tileLabel';
  }
}

/// The arrow names the size the next tap produces (WP8.1 cycle medium →
/// small → wide → medium; see `wpStartNextSize`).
_TileEditGlyph _resizeGlyph(WpTileSize size) => switch (size) {
      WpTileSize.medium => _TileEditGlyph.shrinkToSmall,
      WpTileSize.small => _TileEditGlyph.growToWide,
      WpTileSize.wide => _TileEditGlyph.shrinkToMedium,
    };

/// Edit buttons at rest are centred on the tile's top-right (unpin) and
/// bottom-right (resize) corners, 42 reference units across. Measured on the
/// WP8.1 emulator at 480 × 800 with the selected tile settled at full size
/// (start-screen-interactions-02: resize_people_wide_r02,
/// resize_people_medium_r03, resize_phone_r01). The earlier +16/−22 offsets
/// were read against a tile still lifted under the finger.
const double _editButtonDiameter = 42;

/// Reference extent of [cells] grid cells: 99-unit cells, 12-unit gutters.
double _referenceExtent(int cells) => cells * 99.0 + (cells - 1) * 12.0;

enum _TileEditGlyph { unpin, shrinkToSmall, growToWide, shrinkToMedium }

class _TileEditButton extends StatelessWidget {
  const _TileEditButton({
    required this.hitSize,
    required this.visualSize,
    required this.semanticLabel,
    required this.foregroundColor,
    required this.glyphColor,
    required this.onPressed,
    required this.glyph,
  });

  final double hitSize;
  final double visualSize;
  final String semanticLabel;
  final Color foregroundColor;
  final Color glyphColor;
  final VoidCallback onPressed;
  final _TileEditGlyph glyph;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: hitSize,
        child: Center(
          child: Material(
            color: glyphColor,
            shape: CircleBorder(
              side: BorderSide(color: foregroundColor, width: 3),
            ),
            child: InkWell(
              onTap: onPressed,
              excludeFromSemantics: true,
              customBorder: const CircleBorder(),
              splashFactory: NoSplash.splashFactory,
              child: SizedBox.square(
                key: ValueKey(
                  'wp-tile-edit-visual-${glyph == _TileEditGlyph.unpin ? 'unpin' : 'resize'}',
                ),
                dimension: visualSize,
                child: CustomPaint(
                  painter: _TileEditGlyphPainter(
                    glyph,
                    foregroundColor,
                    glyphColor,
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

class _TileEditGlyphPainter extends CustomPainter {
  const _TileEditGlyphPainter(this.glyph, this.color, this.background);

  final _TileEditGlyph glyph;
  final Color color;

  /// Fill behind the glyph; carves the gap where the pin crosses the slash.
  final Color background;

  // Geometry in units of a 42-unit button centred on the origin, traced from
  // the WP8.1 emulator frames listed on [_editButtonDiameter].
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / _editButtonDiameter;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(unit);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    switch (glyph) {
      case _TileEditGlyph.unpin:
        _paintUnpin(canvas, stroke);
      case _TileEditGlyph.shrinkToMedium:
        canvas
          ..drawLine(const Offset(-9, 0), const Offset(11.5, 0), stroke)
          ..drawPath(
            Path()
              ..moveTo(1.5, -8)
              ..lineTo(-9.5, 0)
              ..lineTo(1.5, 8),
            stroke,
          );
      case _TileEditGlyph.shrinkToSmall:
        _paintCornerArrow(canvas, stroke);
      case _TileEditGlyph.growToWide:
        canvas.rotate(math.pi);
        _paintCornerArrow(canvas, stroke);
    }
    canvas.restore();
  }

  /// ↖: a right-angle head at the top-left corner and a diagonal shaft.
  static void _paintCornerArrow(Canvas canvas, Paint stroke) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(7, -6.5)
          ..lineTo(-6.5, -6.5)
          ..lineTo(-6.5, 7),
        stroke,
      )
      ..drawLine(const Offset(-5, -5), const Offset(8.5, 8.5), stroke);
  }

  /// A pushpin, needle down-left, across a slash from top-left to
  /// bottom-right that breaks around the pin.
  void _paintUnpin(Canvas canvas, Paint stroke) {
    canvas.drawLine(
      const Offset(-14, -14),
      const Offset(13.5, 13.5),
      stroke..strokeWidth = 4.5,
    );
    canvas
      ..save()
      ..translate(-1.5, -0.5)
      ..rotate(34 * math.pi / 180)
      ..scale(1.25);
    final pin = Path()
      ..moveTo(-3, -11)
      ..lineTo(3, -11)
      ..lineTo(3, -4)
      ..lineTo(7, 0)
      ..lineTo(7, 2)
      ..lineTo(-7, 2)
      ..lineTo(-7, 0)
      ..lineTo(-3, -4)
      ..close();
    canvas
      ..drawPath(
        pin,
        Paint()
          ..color = background
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawLine(
        const Offset(0, 2),
        const Offset(0, 12),
        Paint()
          ..color = background
          ..strokeWidth = 4,
      )
      ..drawPath(pin, Paint()..color = color)
      ..drawLine(
        const Offset(0, 2),
        const Offset(0, 12),
        Paint()
          ..color = color
          ..strokeWidth = 2,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _TileEditGlyphPainter oldDelegate) {
    return glyph != oldDelegate.glyph ||
        color != oldDelegate.color ||
        background != oldDelegate.background;
  }
}
