import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

/// Button, ToggleButton, CheckBox, RadioButton and HyperlinkButton, enabled
/// and disabled, on the dark theme.
Widget buildButtonsDemo() => const _ButtonsDemo();

class _ButtonsDemo extends StatefulWidget {
  const _ButtonsDemo();

  @override
  State<_ButtonsDemo> createState() => _ButtonsDemoState();
}

class _ButtonsDemoState extends State<_ButtonsDemo> {
  int _presses = 0;
  bool _bold = false;
  bool _wifi = true;
  bool? _sync;
  String _ring = 'loud';

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    return ColoredBox(
      color: theme.backgroundColor,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
        children: <Widget>[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: <Widget>[
              WpButton(
                onPressed: () => setState(() => _presses++),
                child: Text('pressed $_presses'),
              ),
              const WpButton(onPressed: null, child: Text('disabled')),
            ],
          ),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: <Widget>[
              WpToggleButton(
                value: _bold,
                onChanged: (v) => setState(() => _bold = v),
                child: const Text('bold'),
              ),
              const WpToggleButton(
                value: true,
                onChanged: null,
                child: Text('locked'),
              ),
            ],
          ),
          WpCheckBox(
            value: _wifi,
            onChanged: (v) => setState(() => _wifi = v!),
            label: const Text('Wi-Fi networking'),
          ),
          WpCheckBox(
            value: _sync,
            tristate: true,
            onChanged: (v) => setState(() => _sync = v),
            label: const Text('sync (three states)'),
          ),
          const WpCheckBox(
            value: true,
            onChanged: null,
            label: Text('disabled'),
          ),
          for (final ring in const ['loud', 'vibrate', 'silent'])
            WpRadioButton<String>(
              value: ring,
              groupValue: _ring,
              onChanged: (v) => setState(() => _ring = v),
              label: Text(ring),
            ),
          const WpRadioButton<String>(
            value: 'off',
            groupValue: 'off',
            onChanged: null,
            label: Text('disabled'),
          ),
          WpHyperlinkButton(
            onPressed: () => setState(() => _presses = 0),
            child: const Text('reset the count'),
          ),
          const WpHyperlinkButton(onPressed: null, child: Text('disabled')),
        ],
      ),
    );
  }
}
