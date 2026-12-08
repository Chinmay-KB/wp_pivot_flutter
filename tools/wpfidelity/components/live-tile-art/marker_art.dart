// Marker art for the live-tile wpfidelity scenes: a Dart port of
// tools/wpfidelity/fixtures/native_live_tiles/MarkerArt.cs (`Face` and
// `Decorate`), so the Flutter faces carry the same fiducials, 3x3 grid and
// digits as the native fixture's generated images. Generated, never
// Microsoft art.
//
// The C# code draws into a pixel canvas. This port records the same integer
// fills (same clamping, same integer division) and paints them scaled to the
// box the face is shown in, unantialiased, with no Text widgets, so the
// scenes are deterministic and need no font.
//
// Not a component (no component.toml): `wpfidelity list` ignores this folder.
// Test-only tooling.
import 'package:flutter/widgets.dart';

/// Channel values are 0x00, 0x80 or 0xF8 only (they stay distinct after
/// RGB565 quantisation), as in MarkerArt.cs.
abstract final class MarkerColors {
  static const white = Color(0xFFFFFFFF);
  static const yellow = Color(0xFFF8F800);
  static const cyan = Color(0xFF00F8F8);
  static const black = Color(0xFF000000);
  static const front = Color(0xFFF80000);
  static const back = Color(0xFF0000F8);
  static const front2 = Color(0xFFF800F8);
  static const back2 = Color(0xFF008000);
  static const cycle = <Color>[
    Color(0xFF800000),
    Color(0xFF00F800),
    Color(0xFF8000F8),
    Color(0xFFF88000),
    Color(0xFF008080),
    Color(0xFF0080F8),
    Color(0xFF808000),
    Color(0xFF800080),
    Color(0xFFF80080),
  ];
}

/// Pixel sizes of the generated images (MainPage.xaml.cs: Small, Medium,
/// WideW, WideH). They are 1.6 times the tile's logical size.
abstract final class MarkerSizes {
  static const small = Size(159, 159);
  static const medium = Size(336, 336);
  static const wide = Size(691, 336);
}

// 3x5 glyphs, rows top to bottom (MarkerArt.Glyphs).
const Map<String, String> _glyphs = {
  '0': '111101101101111',
  '1': '010110010010111',
  '2': '111001111100111',
  '3': '111001111001111',
  '4': '101101111001001',
  '5': '111100111001111',
  '6': '111100111101111',
  '7': '111001001001001',
  '8': '111101111101111',
  '9': '111101111001111',
  'F': '111100110100100',
  'B': '110101110101110',
  'C': '111100100100111',
  'P': '111101111100100',
  'Q': '111101101111001',
  'I': '111010010010111',
  'W': '101101101111101',
  'S': '111100111001111',
  'M': '101111101101101',
};

/// One filled rectangle in image pixels.
class MarkerFill {
  const MarkerFill(this.rect, this.color);
  final Rect rect;
  final Color color;
}

/// The fills of a coloured marker face of [width] x [height] image pixels:
/// fiducials, 3x3 grid, digits 1..9 with [label] in the centre cell
/// (MarkerArt.Face).
List<MarkerFill> markerFaceFills(
  int width,
  int height,
  Color background,
  String label,
) {
  final fills = <MarkerFill>[];
  void fill(int x, int y, int w, int h, Color c) {
    // Canvas.Fill clamps to the canvas.
    final x0 = x < 0 ? 0 : x, y0 = y < 0 ? 0 : y;
    final x1 = x + w > width ? width : x + w;
    final y1 = y + h > height ? height : y + h;
    if (x1 > x0 && y1 > y0) {
      fills.add(MarkerFill(
        Rect.fromLTRB(x0.toDouble(), y0.toDouble(), x1.toDouble(), y1.toDouble()),
        c,
      ));
    }
  }

  void text(String s, int cx, int cy, int scale, Color c) {
    final textWidth = s.length * 4 * scale - scale;
    final x0 = cx - textWidth ~/ 2;
    final y0 = cy - 5 * scale ~/ 2;
    for (var k = 0; k < s.length; k++) {
      final g = _glyphs[s[k]];
      if (g == null) continue;
      for (var r = 0; r < 5; r++) {
        for (var q = 0; q < 3; q++) {
          if (g[r * 3 + q] == '1') {
            fill(x0 + (k * 4 + q) * scale, y0 + r * scale, scale, scale, c);
          }
        }
      }
    }
  }

  fill(0, 0, width, height, background);
  const ink = MarkerColors.white;
  final t = _max(2, height ~/ 84); // grid line thickness
  for (var k = 1; k < 3; k++) {
    fill(width * k ~/ 3 - t ~/ 2, 0, t, height, ink);
    fill(0, height * k ~/ 3 - t ~/ 2, width, t, ink);
  }
  final scale = _max(2, height ~/ 56);
  for (var r = 0; r < 3; r++) {
    for (var q = 0; q < 3; q++) {
      final n = r * 3 + q + 1;
      final s = n == 5 ? label : '$n';
      final glyphScale =
          n == 5 && label.length > 1 ? _max(2, scale * 2 ~/ label.length) : scale;
      text(s, width * (2 * q + 1) ~/ 6, height * (2 * r + 1) ~/ 6, glyphScale, ink);
    }
  }
  final f = _max(8, height ~/ 8); // fiducial size
  final inset = _max(2, f ~/ 4);
  fill(inset, inset, f, f, MarkerColors.white);
  fill(width - inset - f, inset, f, f, MarkerColors.yellow);
  fill(inset, height - inset - f, f, f, MarkerColors.cyan);
  fill(width - inset - f, height - inset - f, f, f, MarkerColors.black);
  return fills;
}

int _max(int a, int b) => a > b ? a : b;

/// A marker face filling its parent: the generated image of [imageSize]
/// pixels, scaled to the box it is shown in.
class MarkerFace extends StatelessWidget {
  const MarkerFace({
    super.key,
    required this.imageSize,
    required this.background,
    required this.label,
  });

  final Size imageSize;
  final Color background;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
        child: CustomPaint(
          painter: _MarkerPainter(
            markerFaceFills(
              imageSize.width.round(),
              imageSize.height.round(),
              background,
              label,
            ),
            imageSize,
          ),
        ),
      );
}

class _MarkerPainter extends CustomPainter {
  _MarkerPainter(this.fills, this.imageSize);

  final List<MarkerFill> fills;
  final Size imageSize;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / imageSize.width, size.height / imageSize.height);
    final paint = Paint()..isAntiAlias = false;
    for (final f in fills) {
      canvas.drawRect(f.rect, paint..color = f.color);
    }
  }

  @override
  bool shouldRepaint(_MarkerPainter old) =>
      old.fills != fills || old.imageSize != imageSize;
}
