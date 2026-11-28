// wpfidelity Flutter probe for the `tester` target (#77): font loading from
// disk, replay with TestGesture on the fake clock, and PNG capture. The
// structured probe itself is in probe_core.dart, shared with the Chrome target.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart' show wpPivotFontFamily;

import 'probe_core.dart';

export 'probe_core.dart';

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
  final events = replayPlan(
    inputs: inputs,
    sampleTimes: sampleTimes,
    stillTimes: stillTimes,
  );
  final rows = <Map<String, Object?>>[];
  final gestures = <int, TestGesture>{};
  var now =
      events.isEmpty ? 0.0 : (events.first.tMs < 0 ? events.first.tMs : 0.0);
  for (final event in events) {
    final t = event.tMs, kind = event.kind, input = event.input;
    if (t > now) {
      // Pump to absolute microsecond targets, so rounding never accumulates
      // (the web target steps to absolute times too: #87).
      final elapsed = (now * 1000).round();
      await tester.pump(Duration(microseconds: (t * 1000).round() - elapsed));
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
      rows.addAll(probe.sample(t));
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
