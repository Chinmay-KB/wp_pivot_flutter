// Provenance guard (#134): a motion constant marked measured must name a
// reference pack that exists in the repository.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_value.dart';

void main() {
  test('every measured constant names an existing reference pack', () {
    for (final value in WpLiveTileMotion.all) {
      if (value.provenance != WpMotionProvenance.measured) continue;
      final pack = File('${value.source}/pack.json');
      expect(pack.existsSync(), isTrue,
          reason: '${value.name} is measured from ${value.source}, which has no pack.json');
    }
  });

  test('a provisional constant never cites a pack as if measured', () {
    for (final value in WpLiveTileMotion.all) {
      if (value.provenance != WpMotionProvenance.provisional) continue;
      expect(value.source, isNot(startsWith('research/packs/')), reason: value.name);
    }
  });
}
