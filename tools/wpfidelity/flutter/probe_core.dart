// wpfidelity probe core (#77, #87): dump the reference-pack schema from the
// render tree. No flutter_test and no dart:io, so both targets use it: the
// flutter test target (probe.dart) and the Chrome web harness.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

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
    // Stable labels: release web builds minify runtimeType names (#87).
    'type': render is RenderParagraph ? 'Text' : 'Box',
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

  Element? instanceElement(String instance) {
    final cached = _instanceCache[instance];
    if (cached != null && cached.mounted) return cached;
    final key =
        (instances[instance] as Map<String, dynamic>)['flutter'] as String;
    final root = WidgetsBinding.instance.rootElement;
    if (root == null) return null;
    final found = findByKey(root, key);
    if (found == null) return null;
    return _instanceCache[instance] = found;
  }

  Element? _keyed(Element root, String instance, String name) {
    final id = '$instance/$name';
    final cached = _partCache[id];
    if (cached != null && cached.mounted) return cached;
    return _partCache[id] = findByKey(root, name);
  }

  Map<String, Object?>? node(String instance, String part) {
    final root = instanceElement(instance);
    if (root == null) return null;
    final how = (parts[part] as Map<String, dynamic>)['flutter'] as String;
    final colon = how.indexOf(':');
    final kind = how.substring(0, colon);
    final name = how.substring(colon + 1);
    Map<String, Object?>? fields;
    switch (kind) {
      case 'root':
        fields = {...genericNode(root, font), 'type': 'Root'};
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
  Map<String, Object?> tree() {
    final nodes = <Map<String, Object?>>[];
    for (final instance in instances.keys) {
      for (final part in parts.keys) {
        final n = node(instance, part);
        if (n != null) nodes.add(n);
      }
    }
    return {'schema_version': 1, 'nodes': nodes};
  }

  /// Motion rows for every mapped `motion` property at time [tMs].
  List<Map<String, Object?>> sample(double tMs) {
    final rows = <Map<String, Object?>>[];
    for (final instance in instances.keys) {
      for (final entry in parts.entries) {
        final props = ((entry.value as Map<String, dynamic>)['motion'] as List?)
                ?.cast<String>() ??
            const [];
        if (props.isEmpty) continue;
        final n = node(instance, entry.key);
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

/// One step of a replay: an input, a motion sample, or a still, at t_ms.
class ReplayEvent {
  const ReplayEvent(this.tMs, this.kind, [this.input]);

  final double tMs;

  /// 0 input, 1 motion sample, 2 still. Inputs come first at equal times.
  final int kind;
  final Map<String, dynamic>? input;
}

/// Inputs, samples and stills in replay order (t = 0 is the first pointer down).
List<ReplayEvent> replayPlan({
  required List<Map<String, dynamic>> inputs,
  required List<double> sampleTimes,
  List<double> stillTimes = const [],
}) =>
    <ReplayEvent>[
      for (final i in inputs) ReplayEvent((i['t_ms'] as num).toDouble(), 0, i),
      for (final t in sampleTimes) ReplayEvent(t, 1),
      for (final t in stillTimes) ReplayEvent(t, 2),
    ]..sort(
        (a, b) =>
            a.tMs != b.tMs ? a.tMs.compareTo(b.tMs) : a.kind.compareTo(b.kind),
      );

/// The sample times a candidate needs: every reference time, plus a fine
/// grid inside active windows (reference motion and inputs, +/- two frames),
/// so the diff can align onsets and interpolate the candidate (#78).
List<double> sampleTimes(
  List<Map<String, dynamic>> referenceMotion,
  List<Map<String, dynamic>> inputs, {
  double grid = 1.0,
}) {
  const pad = 34.0;
  final refTimes =
      referenceMotion.map((r) => (r['t_ms'] as num).toDouble()).toSet();
  final windows = <(double, double)>[
    for (final i in inputs)
      (
        (i['t_ms'] as num).toDouble() - pad,
        (i['t_ms'] as num).toDouble() + pad,
      ),
  ];
  final last = <String, Map<String, dynamic>>{};
  for (final r in referenceMotion) {
    final id = '${r['node']}/${r['property']}';
    final previous = last[id];
    if (previous != null && previous['value'] != r['value']) {
      windows.add((
        (previous['t_ms'] as num).toDouble() - pad,
        (r['t_ms'] as num).toDouble() + pad,
      ));
    }
    last[id] = r;
  }
  final timeSet = {...refTimes};
  if (refTimes.isNotEmpty && grid > 0) {
    final lo = refTimes.reduce((a, b) => a < b ? a : b);
    final hi = refTimes.reduce((a, b) => a > b ? a : b);
    for (var t = (lo / grid).ceil() * grid; t <= hi; t += grid) {
      if (windows.any((w) => t >= w.$1 && t <= w.$2)) {
        timeSet.add(double.parse(t.toStringAsFixed(3)));
      }
    }
  }
  return timeSet.toList()..sort();
}
