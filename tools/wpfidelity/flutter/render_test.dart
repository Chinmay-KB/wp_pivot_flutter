// Entry point for `wpfidelity render` (#77, #78). Not part of the normal
// `flutter test` suite: run explicitly with
//
//   flutter test --no-pub tools/wpfidelity/flutter/render_test.dart \
//     --dart-define=WPF_REQUEST=<request.json>
//
// request.json: {"component", "map": <map.json object>, "segoe_wp_dir",
//   "scenarios": [{"scenario", "reference": <pack dir>, "out": <dir>}]}
//
// For each scenario this writes raw candidate files into "out": tree.json,
// motion.jsonl, inputs.jsonl, frames/*.png, frames.json and render.json. The
// Python side canonicalises them into a candidate pack.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart' show wpPivotFontFamily;

import 'probe.dart';
import 'scenes.dart';

const requestPath = String.fromEnvironment('WPF_REQUEST');

List<Map<String, dynamic>> _jsonl(File file) => file
    .readAsLinesSync()
    .where((l) => l.trim().isNotEmpty)
    .map((l) => jsonDecode(l) as Map<String, dynamic>)
    .toList();

void main() {
  if (requestPath.isEmpty) {
    test(
      'wpfidelity render needs --dart-define=WPF_REQUEST',
      () {},
      skip: 'run through `wpfidelity render`',
    );
    return;
  }
  final request =
      jsonDecode(File(requestPath).readAsStringSync()) as Map<String, dynamic>;
  final component = request['component'] as String;
  final map = request['map'] as Map<String, dynamic>;

  for (final raw in request['scenarios'] as List<dynamic>) {
    final scenario = raw as Map<String, dynamic>;
    testWidgets('render $component/${scenario['scenario']}', (tester) async {
      final factory = scenes[component];
      if (factory == null) {
        throw StateError('No scene registered for $component');
      }
      final scene = factory();
      final font = await loadFonts(
        segoeDir: request['segoe_wp_dir'] as String?,
      );
      tester.view.physicalSize = const Size(480, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final referenceMeta = jsonDecode(
        File('${scenario['reference']}/pack.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final accentHex = referenceMeta['accent'] as String?;
      if (accentHex != null) {
        scene.accent = Color(int.parse(accentHex.substring(1), radix: 16));
      }

      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              brightness: Brightness.dark,
              scaffoldBackgroundColor: Colors.black,
              fontFamily: wpPivotFontFamily,
            ),
            home: Material(
              color: Colors.black,
              child: Builder(builder: scene.build),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final reference = Directory(scenario['reference'] as String);
      final out = Directory(scenario['out'] as String)
        ..createSync(recursive: true);
      final probe = Probe(map, scene, font);

      File('${out.path}/tree.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(probe.tree(tester)),
      );

      final inputs = _jsonl(File('${reference.path}/inputs.jsonl'));
      final referenceMotion = _jsonl(File('${reference.path}/motion.jsonl'));
      // Sample at every reference time, plus a fine grid inside active
      // windows (reference motion and inputs, +/- two frames), so the diff
      // can align onsets and interpolate the candidate pointwise (native
      // onsets jitter by up to one frame; see wpfidelity/motion.py). Outside
      // those windows the reference times alone still catch stray motion.
      final grid = (request['sample_grid_ms'] as num?)?.toDouble() ?? 1.0;
      const pad = 34.0;
      final refTimes =
          referenceMotion.map((r) => (r['t_ms'] as num).toDouble()).toSet();
      final windows = <(double, double)>[
        for (final i in inputs)
          (
            (i['t_ms'] as num).toDouble() - pad,
            (i['t_ms'] as num).toDouble() + pad
          ),
      ];
      final last = <String, Map<String, dynamic>>{};
      for (final r in referenceMotion) {
        final id = '${r['node']}/${r['property']}';
        final previous = last[id];
        if (previous != null && previous['value'] != r['value']) {
          final t0 = (previous['t_ms'] as num).toDouble();
          final t1 = (r['t_ms'] as num).toDouble();
          windows.add((t0 - pad, t1 + pad));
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
      final times = timeSet.toList()..sort();
      final framesFile = File('${reference.path}/frames.json');
      final stills = <double>[];
      if (framesFile.existsSync()) {
        final frames =
            jsonDecode(framesFile.readAsStringSync()) as Map<String, dynamic>;
        for (final f in frames['frames'] as List<dynamic>) {
          final t = ((f as Map<String, dynamic>)['t_ms'] as num).toDouble();
          if (t >= 0) stills.add(t);
        }
      }
      final rendered = <Map<String, Object?>>[];
      if (framesFile.existsSync()) {
        Directory('${out.path}/frames').createSync();
        // The rest still (t < 0 in the reference) is the scene before any input.
        final png = await capturePng(tester, boundary);
        File('${out.path}/frames/rest.png').writeAsBytesSync(png);
        rendered.add({'file': 'frames/rest.png', 't_ms': -1.0, 'kind': 'rest'});
      }
      final motion = await replayAndSample(
        tester,
        probe,
        inputs: inputs,
        sampleTimes: times,
        stillTimes: stills,
        onStill: (t) async {
          final name =
              'frames/t${t.toStringAsFixed(1).replaceAll('.', '_')}.png';
          File('${out.path}/$name')
              .writeAsBytesSync(await capturePng(tester, boundary));
          rendered.add({'file': name, 't_ms': t, 'kind': 'rendered'});
        },
      );
      await tester.pumpAndSettle();

      File('${out.path}/motion.jsonl').writeAsStringSync(
        motion.map(jsonLine).join('\n') + (motion.isEmpty ? '' : '\n'),
      );
      File('${out.path}/inputs.jsonl').writeAsStringSync(
        inputs.map(jsonLine).join('\n') + (inputs.isEmpty ? '' : '\n'),
      );
      File('${out.path}/render.json').writeAsStringSync(
        jsonEncode({
          'font': fontLabel(font),
          'accent': accentHex,
          'frames': rendered,
          'samples': times.length,
        }),
      );
    });
  }
}
