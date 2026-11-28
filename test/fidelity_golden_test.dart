// Regression goldens for the `tester` target (#88), numeric part.
//
//   flutter test --tags golden
//
// Renders every scenario with goldens under tools/wpfidelity/goldens/ exactly
// as `wpfidelity render --target tester` does (Selawik, the reference pack's
// inputs and accent, the same sample times) and compares tree.json and
// motion.jsonl with the stored golden at the packs' precision (4 decimals).
// Frame strips are compared by `wpfidelity golden check`. Goldens recorded
// with a different Flutter version are skipped as stale, not failed.
@Tags(['golden'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart' show wpPivotFontFamily;

import '../tools/wpfidelity/flutter/probe.dart';
import '../tools/wpfidelity/flutter/scenes.dart';

const _goldens = 'tools/wpfidelity/goldens';
const _packs = 'research/packs';

String? _flutterVersion() {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    return null;
  }
  final file = File('$root/bin/cache/flutter.version.json');
  if (!file.existsSync()) return null;
  return (jsonDecode(file.readAsStringSync())
      as Map<String, dynamic>)['frameworkVersion'] as String?;
}

Object? _canonical(Object? v) {
  if (v is double) return double.parse(v.toStringAsFixed(4)) + 0.0;
  if (v is int) return v.toDouble();
  if (v is List) return v.map(_canonical).toList();
  if (v is Map) {
    return {for (final e in v.entries) e.key as String: _canonical(e.value)};
  }
  return v;
}

List<double> _stillTimes(String reference, Map<String, dynamic> strip) {
  final times = <double>{
    for (final f in strip['frames'] as List<dynamic>)
      ((f as Map<String, dynamic>)['t_ms'] as num).toDouble(),
  };
  final frames = File('$reference/frames.json');
  if (frames.existsSync()) {
    final data = jsonDecode(frames.readAsStringSync()) as Map<String, dynamic>;
    for (final f in data['frames'] as List<dynamic>) {
      times.add(((f as Map<String, dynamic>)['t_ms'] as num).toDouble());
    }
  }
  return times.where((t) => t >= 0).toList()..sort();
}

List<Map<String, dynamic>> _jsonl(File f) => f
    .readAsLinesSync()
    .where((l) => l.trim().isNotEmpty)
    .map((l) => jsonDecode(l) as Map<String, dynamic>)
    .toList();

void main() {
  final version = _flutterVersion();
  final root = Directory(_goldens);
  if (!root.existsSync()) return;
  for (final componentDir in root.listSync().whereType<Directory>()) {
    final component =
        componentDir.uri.pathSegments.where((s) => s.isNotEmpty).last;
    final tester = Directory('${componentDir.path}/tester');
    if (!tester.existsSync()) continue;
    final map = jsonDecode(
        File('tools/wpfidelity/components/$component/map.json')
            .readAsStringSync()) as Map<String, dynamic>;
    for (final scenarioDir in tester.listSync().whereType<Directory>()) {
      final scenario =
          scenarioDir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final strip =
          jsonDecode(File('${scenarioDir.path}/strip.json').readAsStringSync())
              as Map<String, dynamic>;
      final keys = strip['keys'] as Map<String, dynamic>;
      final recorded = keys['flutter'];
      // Text metrics depend on the host OS (goldens.host_platform), so goldens
      // recorded on another OS are stale too.
      final stale = version != recorded
          ? 'golden recorded with Flutter $recorded, running $version: stale, not failed'
          : keys['platform'] != Platform.operatingSystem
              ? 'golden recorded on ${keys['platform']}, running on ${Platform.operatingSystem}: stale, not failed'
              : null;
      testWidgets(
          'golden $component/$scenario (tester)${stale == null ? '' : ' [skipped: $stale]'}',
          (tester) async {
        final factory = scenes[component]!;
        final scene = factory();
        final font = await loadFonts(); // Selawik: goldens never use Segoe WP
        final reference = '$_packs/$component/$scenario';
        final meta = jsonDecode(File('$reference/pack.json').readAsStringSync())
            as Map<String, dynamic>;
        final accent = meta['accent'] as String?;
        if (accent != null) {
          scene.accent = Color(int.parse(accent.substring(1), radix: 16));
        }
        tester.view.physicalSize = const Size(480, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
              brightness: Brightness.dark,
              scaffoldBackgroundColor: Colors.black,
              fontFamily: wpPivotFontFamily),
          home: Material(
              color: Colors.black, child: Builder(builder: scene.build)),
        ));
        await tester.pumpAndSettle();
        final probe = Probe(map, scene, font);
        final tree = probe.tree();
        final inputs = _jsonl(File('$reference/inputs.jsonl'));
        final motion = await replayAndSample(
          tester,
          probe,
          inputs: inputs,
          sampleTimes:
              sampleTimes(_jsonl(File('$reference/motion.jsonl')), inputs),
          // Same event plan as the golden render: still times are frames too.
          stillTimes: _stillTimes(reference, strip),
          onStill: (_) async {},
        );
        await tester.pumpAndSettle();
        // The pack writer orders rows by (t_ms, node, property).
        motion.sort((a, b) {
          final t = (a['t_ms'] as num).compareTo(b['t_ms'] as num);
          if (t != 0) return t;
          final n = (a['node'] as String).compareTo(b['node'] as String);
          return n != 0
              ? n
              : (a['property'] as String).compareTo(b['property'] as String);
        });
        final goldenTree = jsonDecode(
            File('${scenarioDir.path}/tree.json').readAsStringSync());
        expect(_canonical(tree), _canonical(goldenTree),
            reason: 'rest tree changed');
        final goldenMotion = _jsonl(File('${scenarioDir.path}/motion.jsonl'));
        expect(motion.length, goldenMotion.length,
            reason: 'sample count changed');
        for (var i = 0; i < motion.length; i++) {
          expect(_canonical(motion[i]), _canonical(goldenMotion[i]),
              reason:
                  'motion changed at row $i (t=${goldenMotion[i]['t_ms']} ms)');
        }
      }, skip: stale != null);
    }
  }
}
