import 'package:flutter/widgets.dart';

import 'reflow.dart';

/// Exit orders for Start's turnstile when [tapped] launches an app, keyed by
/// tile, for `WpStaggeredSceneTransition.order`; `maxOrder` is the largest
/// value.
///
/// [tapped] leaves last: a hypothesis from the plan's behaviour catalogue
/// (LT-LAUNCH, #134); no capture on file shows it. The others leave by their
/// top row, top first, and tiles whose tops share a row leave together: also
/// an assumption. Both wait for the LT-LAUNCH capture (#127). Pass only the tiles that
/// are on screen; tiles scrolled away don't need an order.
///
/// Throws an [ArgumentError] when [tapped] isn't in [slots].
Map<LocalKey, int> wpStartLaunchOrder(
  List<WpStartSlot> slots,
  LocalKey tapped,
) {
  if (!slots.any((slot) => slot.key == tapped)) {
    throw ArgumentError.value(tapped, 'tapped', 'is not in slots');
  }
  final rows = {
    for (final slot in slots)
      if (slot.key != tapped) slot.row,
  }.toList()
    ..sort();
  return {
    for (final slot in slots)
      slot.key: slot.key == tapped ? rows.length : rows.indexOf(slot.row),
  };
}
