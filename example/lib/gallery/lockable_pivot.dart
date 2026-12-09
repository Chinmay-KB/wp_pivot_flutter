import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart';

/// A Pivot whose swiping can be locked, as the Toolkit LockablePivot does:
/// the other headers fade out and the selection holds.
Widget buildLockablePivotDemo() => const _LockablePivotDemo();

class _LockablePivotDemo extends StatefulWidget {
  const _LockablePivotDemo();

  @override
  State<_LockablePivotDemo> createState() => _LockablePivotDemoState();
}

class _LockablePivotDemoState extends State<_LockablePivotDemo> {
  bool _locked = false;
  double _volume = .4;

  Widget _page(String name) => ListView(
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          WpToggleSwitch(
            header: 'Lock the pivot',
            value: _locked,
            onChanged: (v) => setState(() => _locked = v),
          ),
          // Locked, horizontal drags go to the slider only.
          WpSlider(
            value: _volume,
            onChanged: (v) => setState(() => _volume = v),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '$name: swipe to change pages, or lock to stay here.',
              style: const TextStyle(color: Colors.white, fontSize: 20),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    const titles = ['inbox', 'unread', 'flagged', 'urgent'];
    return WpPivotView(
      title: 'MAIL',
      tabTitles: titles,
      isLocked: _locked,
      children: [for (final t in titles) _page(t)],
    );
  }
}
