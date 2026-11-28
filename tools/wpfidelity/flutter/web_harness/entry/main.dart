// wpfidelity web harness: the `chrome` render target (#86, #87).
//
// A stepped binding runs frames only when the host asks, at the host's
// timestamp (the mechanism chosen in #86). `wpfRun(requestJson)` renders one
// scenario of a registered component scene with the shared probe core and
// returns tree, motion and stills, mirroring render_test.dart for `tester`.
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart' show wpPivotFontFamily;

import '../../probe_core.dart'; // tools/wpfidelity/flutter/probe_core.dart
import '../../scenes.dart';

/// Stepped frame clock base: far beyond the engine's warm-up timestamps so
/// stepped frames are monotonic after takeover.
const double baseMs = 1000000;

class SteppedBinding extends WidgetsFlutterBinding {
  static SteppedBinding ensureInitialized() {
    SteppedBinding();
    return WidgetsBinding.instance as SteppedBinding;
  }

  bool stepping = false;
  bool _allow = true;
  Duration _stamp = Duration.zero;

  @override
  void scheduleFrame() {
    if (_allow || !stepping) super.scheduleFrame();
  }

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    if (stepping) {
      _allow = false;
      super.handleBeginFrame(_stamp);
    } else {
      super.handleBeginFrame(rawTimeStamp);
    }
  }

  Future<void> step(double ms) {
    stepping = true;
    _stamp = Duration(microseconds: (ms * 1000).round());
    _allow = true;
    super.scheduleFrame();
    return endOfFrame;
  }
}

final boundary = GlobalKey();
final config = ValueNotifier<(String, Widget?)>((wpPivotFontFamily, null));
late final SteppedBinding binding;

void main() {
  binding = SteppedBinding.ensureInitialized();
  globalContext['wpfReady'] = false.toJS;
  // Errors come back as {"error", "stack"} so the host can report them.
  globalContext['wpfRun'] = ((JSString request) =>
      run(jsonDecode(request.toDart) as Map<String, dynamic>)
          .then((r) => jsonEncode(r).toJS,
              onError: (Object e, StackTrace s) =>
                  jsonEncode({'error': '$e', 'stack': '$s'}).toJS)
          .toJS).toJS;
  runApp(const HarnessApp());
  binding.addPostFrameCallback((_) => globalContext['wpfReady'] = true.toJS);
}

/// Fetch bytes with the browser's fetch (dart:io networking is unavailable on the web).
Future<ByteData> fetchBytes(String url) async {
  final response = await (globalContext.callMethod<JSPromise<JSObject>>(
          'fetch'.toJS, url.toJS))
      .toDart;
  final buffer = await response
      .callMethod<JSPromise<JSArrayBuffer>>('arrayBuffer'.toJS)
      .toDart;
  return ByteData.view(buffer.toDart);
}

/// Segoe WP faces served by the host from the local font directory (never
/// part of the build), registered as the 'Segoe WP' family.
Future<ProbeFont> loadSegoe(List<String> faces) async {
  if (faces.isEmpty) return ProbeFont.selawikFallback;
  final loader = FontLoader('Segoe WP');
  for (final face in faces) {
    loader.addFont(fetchBytes('segoe/$face'));
  }
  await loader.load();
  return ProbeFont.segoeWp;
}

Future<String> capture() async {
  final render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await render.toImage(pixelRatio: 1);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return base64Encode(data!.buffer.asUint8List());
}

Future<void> settle() async {
  for (var i = 0; i < 120; i++) {
    binding.scheduleFrame();
    await binding.endOfFrame;
    if (!binding.hasScheduledFrame &&
        !binding.transientCallbackCount.isNegative &&
        binding.transientCallbackCount == 0) {
      break;
    }
  }
}

Future<Map<String, Object?>> run(Map<String, dynamic> request) async {
  final component = request['component'] as String;
  final factory = scenes[component];
  if (factory == null) throw StateError('No scene registered for $component');
  final scene = factory();
  final accentHex = request['accent'] as String?;
  if (accentHex != null)
    scene.accent = Color(int.parse(accentHex.substring(1), radix: 16));
  final font = await loadSegoe(
      ((request['segoe_faces'] as List?) ?? const []).cast<String>());
  config.value = (
    font == ProbeFont.segoeWp ? 'Segoe WP' : wpPivotFontFamily,
    Builder(builder: scene.build)
  );
  await settle();

  final probe = Probe(request['map'] as Map<String, dynamic>, scene, font);
  final tree = probe.tree();
  final inputs =
      ((request['inputs'] as List?) ?? const []).cast<Map<String, dynamic>>();
  final motion = ((request['reference_motion'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();
  final stillTimes = ((request['still_times'] as List?) ?? const [])
      .map((t) => (t as num).toDouble())
      .toList();
  final frames = <Map<String, Object?>>[];

  await binding.step(baseMs - 1000); // take the clock before any input (#86)
  if (request['rest_still'] == true) {
    frames.add({
      'file': 'frames/rest.png',
      't_ms': -1.0,
      'kind': 'rest',
      'png': await capture()
    });
  }
  final events = replayPlan(
    inputs: inputs,
    sampleTimes: sampleTimes(motion, inputs,
        grid: (request['sample_grid_ms'] as num?)?.toDouble() ?? 1.0),
    stillTimes: stillTimes.where((t) => t >= 0).toList(),
  );
  final rows = <Map<String, Object?>>[];
  var now =
      events.isEmpty ? 0.0 : (events.first.tMs < 0 ? events.first.tMs : 0.0);
  await binding.step(baseMs + now);
  for (final event in events) {
    if (event.tMs > now) {
      now = event.tMs;
      await binding.step(baseMs + now);
    }
    switch (event.kind) {
      case 0:
        final input = event.input!;
        final stamp =
            Duration(microseconds: ((baseMs + event.tMs) * 1000).round());
        final pointer = (input['pointer'] as num).toInt() + 1;
        final position = Offset(
            (input['x'] as num).toDouble(), (input['y'] as num).toDouble());
        const kind = PointerDeviceKind.touch;
        final PointerEvent pe = switch (input['event']) {
          'down' => PointerDownEvent(
              timeStamp: stamp,
              pointer: pointer,
              device: pointer,
              kind: kind,
              position: position),
          'move' => PointerMoveEvent(
              timeStamp: stamp,
              pointer: pointer,
              device: pointer,
              kind: kind,
              position: position),
          'cancel' => PointerCancelEvent(
              timeStamp: stamp,
              pointer: pointer,
              device: pointer,
              kind: kind,
              position: position),
          _ => PointerUpEvent(
              timeStamp: stamp,
              pointer: pointer,
              device: pointer,
              kind: kind,
              position: position),
        };
        if (input['event'] == 'down') {
          GestureBinding.instance.handlePointerEvent(PointerAddedEvent(
              timeStamp: stamp,
              pointer: pointer,
              device: pointer,
              kind: kind,
              position: position));
        }
        GestureBinding.instance.handlePointerEvent(pe);
      case 1:
        rows.addAll(probe.sample(event.tMs));
      default:
        final name =
            'frames/t${event.tMs.toStringAsFixed(1).replaceAll('.', '_')}.png';
        frames.add({
          'file': name,
          't_ms': event.tMs,
          'kind': 'rendered',
          'png': await capture()
        });
    }
  }
  return {
    'tree': tree,
    'motion': rows,
    'frames': frames,
    'font': fontLabel(font),
    'samples': rows.length
  };
}

class HarnessApp extends StatelessWidget {
  const HarnessApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<(String, Widget?)>(
      valueListenable: config,
      builder: (context, value, _) => RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
              brightness: Brightness.dark,
              scaffoldBackgroundColor: Colors.black,
              fontFamily: value.$1),
          home: Material(
              color: Colors.black, child: value.$2 ?? const SizedBox.expand()),
        ),
      ),
    );
  }
}
