import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

/// ProgressRing at the six-dot (Large) and five-dot (Small) sizes, with a
/// toggle for IsActive.
Widget buildProgressRingDemo() => const _ProgressRingDemo();

class _ProgressRingDemo extends StatefulWidget {
  const _ProgressRingDemo();

  @override
  State<_ProgressRingDemo> createState() => _ProgressRingDemoState();
}

class _ProgressRingDemoState extends State<_ProgressRingDemo> {
  bool _active = true;

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    return ColoredBox(
      color: theme.backgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(12),
            child: WpToggleSwitch(
              header: 'IsActive',
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
          ),
          // Stretched, as the template does: six dots and the overlay.
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Center(
                  child: Text(
                    'content behind the overlay',
                    style: TextStyle(
                      fontFamily: theme.fontFamily,
                      fontSize: 22,
                      color: theme.foregroundColor,
                    ),
                  ),
                ),
                WpProgressRing(
                  isActive: _active,
                  semanticLabel: 'Loading',
                ),
              ],
            ),
          ),
          // At its 69 px minimum: five dots, no visible overlay around it.
          Center(
            child: SizedBox.square(
              dimension: 69,
              child: WpProgressRing(
                isActive: _active,
                backgroundColor: const Color(0x00000000),
              ),
            ),
          ),
          const SizedBox(height: 48),
        ],
      ),
    );
  }
}
