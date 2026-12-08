import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The Windows Phone 8.1 Start background image (LT-BG).
///
/// Hypothesis (LT-BG, uncaptured): in 8.1 the image shows through tiles
/// only, the gutters keep the theme background, and the image moves at its
/// own rate as Start scrolls. Also unknown: which tiles show the image
/// (assumed: those that would show the accent colour), the rate
/// ([parallax]), and whether the image stays put while a live tile's face
/// turns over it.
///
/// Geometry (a package assumption), so tiles can paint the right part: the
/// image covers this
/// widget's own box, scaled to the box's width and top-aligned
/// (`BoxFit.fitWidth`, `Alignment.topCenter`; height beyond the box is
/// cropped; what shows below a shorter image is unknown). It is
/// shifted up by [parallax] × [controller]'s offset. A `WpTile` with
/// `showsStartBackground` paints the part of that image under its own
/// rectangle, found through [WpStartBackgroundScope.box].
///
/// Contract (Freeze B, #142); the painting is implemented in #130.
class WpStartBackground extends StatefulWidget {
  const WpStartBackground({
    super.key,
    required this.image,
    required this.controller,
    this.parallax = 0.5,
    required this.child,
  });

  final ImageProvider image;

  /// Start's scroll controller, normally the one given to the `WpTileGrid`.
  final ScrollController controller;

  /// How far the image moves per pixel Start scrolls. The default equals
  /// `WpLiveTileMotion.startBackgroundParallax` (a test checks it).
  final double parallax;

  final Widget child;

  /// What a tile below finds, or null when there is no background.
  static WpStartBackgroundScope? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_StartBackgroundScope>()
      ?.state;

  @override
  State<WpStartBackground> createState() => _WpStartBackgroundState();
}

/// The background as seen by a tile below it.
abstract interface class WpStartBackgroundScope {
  ImageProvider get image;
  ScrollController get controller;
  double get parallax;

  /// The background's own box, which the image covers; null before layout.
  RenderBox? get box;
}

class _WpStartBackgroundState extends State<WpStartBackground>
    implements WpStartBackgroundScope {
  @override
  ImageProvider get image => widget.image;

  @override
  ScrollController get controller => widget.controller;

  @override
  double get parallax => widget.parallax;

  @override
  RenderBox? get box {
    if (!mounted) return null;
    final box = context.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize ? box : null;
  }

  @override
  Widget build(BuildContext context) => _StartBackgroundScope(
        state: this,
        image: widget.image,
        controller: widget.controller,
        parallax: widget.parallax,
        child: widget.child,
      );
}

class _StartBackgroundScope extends InheritedWidget {
  const _StartBackgroundScope({
    required this.state,
    required this.image,
    required this.controller,
    required this.parallax,
    required super.child,
  });

  final _WpStartBackgroundState state;
  final ImageProvider image;
  final ScrollController controller;
  final double parallax;

  @override
  bool updateShouldNotify(_StartBackgroundScope old) =>
      image != old.image ||
      controller != old.controller ||
      parallax != old.parallax;
}

/// Paints the part of the nearest [WpStartBackground]'s image under its own
/// box, following the geometry stated on [WpStartBackground]. Paints
/// nothing without a background above or before the image has loaded.
/// Used by `WpTile.showsStartBackground`; internal to the package.
class WpStartBackgroundSurface extends StatefulWidget {
  const WpStartBackgroundSurface({super.key});

  @override
  State<WpStartBackgroundSurface> createState() =>
      _WpStartBackgroundSurfaceState();
}

class _WpStartBackgroundSurfaceState extends State<WpStartBackgroundSurface> {
  ImageStream? _stream;
  ui.Image? _image;
  late final ImageStreamListener _listener = ImageStreamListener(
    (info, _) {
      if (mounted) setState(() => _image = info.image);
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = WpStartBackground.maybeOf(context);
    final stream = scope?.image.resolve(createLocalImageConfiguration(context));
    if (stream?.key == _stream?.key && stream != null) return;
    _stream?.removeListener(_listener);
    _stream = stream;
    _image = null;
    stream?.addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = WpStartBackground.maybeOf(context);
    return _SurfacePaint(
      scope: scope,
      controller: scope?.controller,
      parallax: scope?.parallax ?? 0,
      image: _image,
    );
  }
}

/// Marks a `WpTile` that shows the Start background, so faces that would
/// paint the accent colour (iconic, People placeholders) leave it clear.
/// Internal to the package.
class WpStartBackgroundTileMarker extends InheritedWidget {
  const WpStartBackgroundTileMarker({super.key, required super.child});

  /// Whether the tile around [context] shows the Start background.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WpStartBackgroundTileMarker>() !=
      null;

  @override
  bool updateShouldNotify(WpStartBackgroundTileMarker oldWidget) => false;
}

class _SurfacePaint extends LeafRenderObjectWidget {
  const _SurfacePaint({
    required this.scope,
    required this.controller,
    required this.parallax,
    required this.image,
  });

  final WpStartBackgroundScope? scope;
  final ScrollController? controller;
  final double parallax;
  final ui.Image? image;

  @override
  RenderStartBackgroundSurface createRenderObject(BuildContext context) =>
      RenderStartBackgroundSurface(
          scope: scope, controller: controller, parallax: parallax, image: image);

  @override
  void updateRenderObject(
          BuildContext context, RenderStartBackgroundSurface renderObject) =>
      renderObject
        ..scope = scope
        ..controller = controller
        ..parallax = parallax
        ..image = image;
}

/// The render object of [WpStartBackgroundSurface]. Repaints when Start
/// scrolls, because a scrolled tile is moved without repainting.
///
/// Known limit: a tile moved by layout without a scroll (a spacer above it
/// growing, an animated grid) inside a repaint boundary isn't repainted,
/// so it keeps showing the image part from its old position.
class RenderStartBackgroundSurface extends RenderBox {
  RenderStartBackgroundSurface({
    WpStartBackgroundScope? scope,
    ScrollController? controller,
    double parallax = 0,
    ui.Image? image,
  })  : _scope = scope,
        _controller = controller,
        _parallax = parallax,
        _image = image;

  /// Gives the background's box; the values below are read from the widget
  /// so that a new controller or parallax takes effect.
  WpStartBackgroundScope? _scope;
  set scope(WpStartBackgroundScope? value) {
    if (identical(value, _scope)) return;
    _scope = value;
    markNeedsPaint();
  }

  ScrollController? _controller;
  set controller(ScrollController? value) {
    if (identical(value, _controller)) return;
    if (attached) _controller?.removeListener(markNeedsPaint);
    _controller = value;
    if (attached) _controller?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  double _parallax;
  set parallax(double value) {
    if (value == _parallax) return;
    _parallax = value;
    markNeedsPaint();
  }

  ui.Image? _image;
  set image(ui.Image? value) {
    if (identical(value, _image)) return;
    _image = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controller?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _controller?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  /// Where the background image lies in this box's coordinates, or null
  /// when there is nothing to paint.
  Rect? get imageRect {
    final scope = _scope;
    final image = _image;
    final background = scope?.box;
    if (scope == null || image == null || background == null) return null;
    final controller = _controller;
    final scroll =
        controller != null && controller.hasClients ? controller.offset : 0.0;
    final width = background.size.width;
    final height = width * image.height / image.width;
    final origin = localToGlobal(Offset.zero, ancestor: background);
    return Rect.fromLTWH(0, -_parallax * scroll, width, height)
        .shift(-origin);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final rect = imageRect;
    final image = _image;
    if (rect == null || image == null) return;
    final canvas = context.canvas
      ..save()
      ..clipRect(offset & size);
    paintImage(
      canvas: canvas,
      rect: rect.shift(offset),
      image: image,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
    );
    canvas.restore();
  }
}
