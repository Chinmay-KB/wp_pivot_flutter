// wpfidelity Flutter probe (#77): dump the reference-pack schema from the
// render tree, so the diff compares structured data, not pixels.
//
// Used by render_test.dart (driven by `wpfidelity render`). Test-only code:
// it lives outside lib/ and never ships in the package.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart' show wpPivotFontFamily;

/// Reads one painted part from inside an instance subtree. Returns the node
/// fields of tree.schema.json (bounds, opacity, transform, fill, background,
/// border, text), or null when the part is not present.
typedef PartAdapter = Map<String, Object?>? Function(Element instance);

/// A component scene mirroring its native fixture page.
abstract class ProbeScene {
  /// The page, at 480x800 logical px and device pixel ratio 1. Each control
  /// instance carries a `ValueKey<String>` named in map.json `instances`.
  Widget build(BuildContext context);

  /// Adapters for map.json parts declared as `adapter:<name>`.
  Map<String, PartAdapter> get adapters;

  /// The device accent recorded in the reference pack (`pack.json` accent).
  /// The accent is a phone setting, not part of the control, so scenes pass
  /// it to the widget instead of relying on the widget's default. Set by
  /// render_test.dart before the scene is built.
  Color? accent;
}

/// Font the candidate is rendered with.
enum ProbeFont { segoeWp, selawikFallback }

String fontLabel(ProbeFont font) =>
    font == ProbeFont.segoeWp ? 'segoe-wp' : 'selawik-fallback';

/// Load Segoe WP from [segoeDir] under the package font family when present,
/// otherwise the package's Selawik. Returns which one was loaded.
Future<ProbeFont> loadFonts({String? segoeDir}) async {
  final segoe = <String>[
    'SegoeWP-Light.ttf',
    'SegoeWP-Semilight.ttf',
    'SegoeWP.ttf',
    'SegoeWP-Semibold.ttf',
    'SegoeWP-Bold.ttf',
    'SegoeWP-Black.ttf',
  ];
  final dir = segoeDir == null || segoeDir.isEmpty ? null : Directory(segoeDir);
  final present = dir == null
      ? <File>[]
      : segoe
          .map((n) => File('${dir.path}/$n'))
          .where((f) => f.existsSync())
          .toList();
  final useSegoe = present.length == segoe.length;
  final files = useSegoe
      ? present
      : [
          'selawksl.ttf',
          'selawk.ttf',
          'selawksb.ttf',
        ].map((n) => File('assets/fonts/$n')).toList();
  // Register under every family name the widgets may request, so one switch
  // swaps the whole scene between Segoe WP and the Selawik fallback.
  for (final family in [wpPivotFontFamily, 'Segoe WP', 'Selawik']) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(
        Future.value(ByteData.sublistView(file.readAsBytesSync())),
      );
    }
    await loader.load();
  }
  return useSegoe ? ProbeFont.segoeWp : ProbeFont.selawikFallback;
}

/// #AARRGGBB, upper case (pack schema colour form).
String colorHex(Color c) {
  // `value` is deprecated in newer Flutter but is the only accessor on the
  // package's minimum SDK (3.22).
  // ignore: deprecated_member_use
  return '#${c.value.toRadixString(16).padLeft(8, '0').toUpperCase()}';
}

List<double> rectList(Rect r) => [r.left, r.top, r.width, r.height];

/// Effective opacity of a render object: product of opacity layers above it.
double effectiveOpacity(RenderObject object) {
  var opacity = 1.0;
  RenderObject? node = object;
  while (node != null) {
    if (node is RenderOpacity) opacity *= node.opacity;
    if (node is RenderAnimatedOpacity) opacity *= node.opacity.value;
    if (node is RenderSliverOpacity) opacity *= node.opacity;
    node = node.parent;
  }
  return opacity;
}

Rect globalRect(RenderBox box) => box.localToGlobal(Offset.zero) & box.size;

Element? findDescendant(Element root, bool Function(Element e) test) {
  Element? found;
  void visit(Element e) {
    if (found != null) return;
    if (test(e)) {
      found = e;
      return;
    }
    e.visitChildElements(visit);
  }

  root.visitChildElements(visit);
  return found;
}

Element? findByKey(Element root, String key) =>
    findDescendant(root, (e) => e.widget.key == ValueKey<String>(key));

/// Node fields for a keyed widget: bounds, opacity, decoration and text.
Map<String, Object?> genericNode(Element element, ProbeFont font) {
  final render = element.renderObject;
  if (render is! RenderBox || !render.hasSize) return {};
  final out = <String, Object?>{
    'type': element.widget.runtimeType.toString(),
    'bounds': rectList(globalRect(render)),
    'opacity': effectiveOpacity(render),
  };
  RenderParagraph? paragraph;
  if (render is RenderParagraph) {
    paragraph = render;
  } else {
    final child = findDescendant(
      element,
      (e) => e.renderObject is RenderParagraph,
    );
    paragraph = child?.renderObject as RenderParagraph?;
  }
  if (paragraph != null) out['text'] = textOf(paragraph, font);
  if (render is RenderDecoratedBox && render.decoration is BoxDecoration) {
    final d = render.decoration as BoxDecoration;
    if (d.color != null) out['background'] = colorHex(d.color!);
    final border = d.border;
    if (border is Border) {
      out['border'] = {
        'color': colorHex(border.top.color),
        'widths': [
          border.left.width,
          border.top.width,
          border.right.width,
          border.bottom.width,
        ],
      };
    }
  }
  return out;
}

Map<String, Object?> textOf(RenderParagraph paragraph, ProbeFont font) {
  final span = paragraph.text;
  final style = span.style ?? const TextStyle();
  final origin = paragraph.localToGlobal(Offset.zero);
  // RenderParagraph.getDistanceToBaseline may only be called during layout;
  // lay out an equivalent TextPainter at the paragraph's width instead.
  final painter = TextPainter(
    text: span,
    textDirection: paragraph.textDirection,
    textAlign: paragraph.textAlign,
    textScaler: paragraph.textScaler,
    maxLines: paragraph.maxLines,
    ellipsis: paragraph.overflow == TextOverflow.ellipsis ? '…' : null,
    locale: paragraph.locale,
    strutStyle: paragraph.strutStyle,
    textWidthBasis: paragraph.textWidthBasis,
    textHeightBehavior: paragraph.textHeightBehavior,
  )..layout(maxWidth: paragraph.size.width);
  final baseline = painter.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  painter.dispose();
  return {
    'content': span.toPlainText(),
    'font_family': font == ProbeFont.segoeWp ? 'Segoe WP' : 'Selawik',
    'font_size': style.fontSize ?? 14.0,
    'font_weight': (style.fontWeight ?? FontWeight.w400).value,
    'foreground': colorHex(style.color ?? const Color(0xFF000000)),
    'baseline': origin.dy + baseline,
    'line_bounds': rectList(origin & paragraph.size),
  };
}

/// Map.json-driven snapshot of every mapped node.
class Probe {
  Probe(this.map, this.scene, this.font);

  final Map<String, dynamic> map;
  final ProbeScene scene;
  final ProbeFont font;

  Map<String, dynamic> get instances =>
      map['instances'] as Map<String, dynamic>;
  Map<String, dynamic> get parts => map['parts'] as Map<String, dynamic>;

  // Element lookups are cached while the element stays mounted: sampling
  // runs every millisecond of motion, and a tree search per sample dominates.
  final Map<String, Element> _instanceCache = {};
  final Map<String, Element?> _partCache = {};

  Element? instanceElement(WidgetTester tester, String instance) {
    final cached = _instanceCache[instance];
    if (cached != null && cached.mounted) return cached;
    final key =
        (instances[instance] as Map<String, dynamic>)['flutter'] as String;
    final found = find.byKey(ValueKey<String>(key)).evaluate();
    if (found.isEmpty) return null;
    return _instanceCache[instance] = found.first;
  }

  Element? _keyed(Element root, String instance, String name) {
    final id = '$instance/$name';
    final cached = _partCache[id];
    if (cached != null && cached.mounted) return cached;
    return _partCache[id] = findByKey(root, name);
  }

  Map<String, Object?>? node(
    WidgetTester tester,
    String instance,
    String part,
  ) {
    final root = instanceElement(tester, instance);
    if (root == null) return null;
    final how = (parts[part] as Map<String, dynamic>)['flutter'] as String;
    final colon = how.indexOf(':');
    final kind = how.substring(0, colon);
    final name = how.substring(colon + 1);
    Map<String, Object?>? fields;
    switch (kind) {
      case 'root':
        fields = genericNode(root, font);
      case 'key':
        final element = _keyed(root, instance, name);
        fields = element == null ? null : genericNode(element, font);
      case 'adapter':
        final adapter = scene.adapters[name];
        if (adapter == null) throw StateError('No adapter $name in the scene');
        fields = adapter(root);
    }
    if (fields == null || !fields.containsKey('bounds')) return null;
    // Keep only what map.json says this part checks (plus identity, bounds,
    // opacity and transform), so the candidate carries no stray fields.
    final checks =
        (((parts[part] as Map<String, dynamic>)['checks'] as List?) ?? const [])
            .cast<String>();
    const optional = ['fill', 'background', 'border', 'text'];
    final kept = Map<String, Object?>.of(fields)
      ..removeWhere((k, v) => optional.contains(k) && !checks.contains(k));
    return {
      'id': '$instance.$part',
      'flutter': how,
      'type': fields['type'] ?? kind,
      ...kept,
      'visible': true,
    }..removeWhere((k, v) => v == null);
  }

  /// tree.json at this instant.
  Map<String, Object?> tree(WidgetTester tester) {
    final nodes = <Map<String, Object?>>[];
    for (final instance in instances.keys) {
      for (final part in parts.keys) {
        final n = node(tester, instance, part);
        if (n != null) nodes.add(n);
      }
    }
    return {'schema_version': 1, 'nodes': nodes};
  }

  /// Motion rows for every mapped `motion` property at time [tMs].
  List<Map<String, Object?>> sample(WidgetTester tester, double tMs) {
    final rows = <Map<String, Object?>>[];
    for (final instance in instances.keys) {
      for (final entry in parts.entries) {
        final props = ((entry.value as Map<String, dynamic>)['motion'] as List?)
                ?.cast<String>() ??
            const [];
        if (props.isEmpty) continue;
        final n = node(tester, instance, entry.key);
        if (n == null) continue;
        final transform = (n['transform'] as Map<String, Object?>?) ?? const {};
        for (final prop in props) {
          final value = prop == 'opacity'
              ? n['opacity']
              : (transform[prop] ?? _identity(prop));
          rows.add({
            't_ms': tMs,
            'node': '$instance.${entry.key}',
            'property': prop,
            'value': value,
            'source': 'sampled',
          });
        }
      }
    }
    return rows;
  }

  static double _identity(String prop) => prop.startsWith('scale') ? 1.0 : 0.0;
}

/// Replays [inputs] (reference inputs.jsonl rows) and samples the scene at
/// every reference motion time, on Flutter's fake clock with t=0 at the first
/// pointer down. Returns the motion rows; calls [onTime] at each instant so
/// callers can capture stills.
Future<List<Map<String, Object?>>> replayAndSample(
  WidgetTester tester,
  Probe probe, {
  required List<Map<String, dynamic>> inputs,
  required List<double> sampleTimes,
  List<double> stillTimes = const [],
  Future<void> Function(double tMs)? onStill,
}) async {
  final events = <(double, int, Map<String, dynamic>?)>[
    // Order at equal times: input first (priority 0), then sample (1), then still (2).
    for (final i in inputs) ((i['t_ms'] as num).toDouble(), 0, i),
    for (final t in sampleTimes) (t, 1, null),
    for (final t in stillTimes) (t, 2, null),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  final rows = <Map<String, Object?>>[];
  final gestures = <int, TestGesture>{};
  var now =
      events.isEmpty ? 0.0 : (events.first.$1 < 0 ? events.first.$1 : 0.0);
  for (final (t, kind, input) in events) {
    if (t > now) {
      await tester.pump(Duration(microseconds: ((t - now) * 1000).round()));
      now = t;
    }
    if (kind == 0) {
      final pointer = (input!['pointer'] as num).toInt();
      final at = Offset(
        (input['x'] as num).toDouble(),
        (input['y'] as num).toDouble(),
      );
      switch (input['event']) {
        case 'down':
          gestures[pointer] = await tester.startGesture(
            at,
            pointer: pointer + 1,
          );
        case 'move':
          await gestures[pointer]?.moveTo(at);
        case 'up':
          await gestures.remove(pointer)?.up();
        case 'cancel':
          await gestures.remove(pointer)?.cancel();
      }
    } else if (kind == 1) {
      rows.addAll(probe.sample(tester, t));
    } else if (onStill != null) {
      await onStill(t);
    }
  }
  return rows;
}

/// PNG bytes of the boundary at device pixel ratio 1.
Future<List<int>> capturePng(WidgetTester tester, GlobalKey boundary) async {
  final render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final ui.Image image = await render.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

String jsonLine(Object? value) => jsonEncode(value);
