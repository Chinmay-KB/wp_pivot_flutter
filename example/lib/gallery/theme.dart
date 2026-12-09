import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

/// The theme layer: dark or light, any of the twenty accents, and a few
/// controls drawn with the chosen theme.
Widget buildThemeDemo() => const _ThemeDemo();

class _ThemeDemo extends StatefulWidget {
  const _ThemeDemo();

  @override
  State<_ThemeDemo> createState() => _ThemeDemoState();
}

class _ThemeDemoState extends State<_ThemeDemo> {
  bool _light = false;
  WpAccentColor _accent = WpAccentColor.cobalt;
  bool _toggle = true;
  bool _check = true;
  String? _colour = 'green';

  @override
  Widget build(BuildContext context) {
    final base =
        _light ? const WpPhoneThemeData.light() : const WpPhoneThemeData.dark();
    final theme = base.withAccent(_accent);
    return WpPhoneTheme(
      data: theme,
      child: ColoredBox(
        color: theme.backgroundColor,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            WpToggleSwitch(
              header: 'light theme',
              value: _light,
              onChanged: (value) => setState(() => _light = value),
            ),
            const SizedBox(height: 12),
            Text(
              'accent: ${_accent.name}',
              style: TextStyle(
                color: theme.textMidColor,
                fontFamily: theme.fontFamily,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final accent in WpAccentColor.values)
                  Semantics(
                    button: true,
                    selected: accent == _accent,
                    label: accent.name,
                    child: GestureDetector(
                      onTap: () => setState(() => _accent = accent),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: accent.color,
                          border: accent == _accent
                              ? Border.all(
                                  color: theme.foregroundColor, width: 3)
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            WpListPicker<String>(
              header: 'colour',
              items: const ['red', 'green', 'blue'],
              value: _colour,
              onChanged: (value) => setState(() => _colour = value),
            ),
            const SizedBox(height: 12),
            WpToggleSwitch(
              header: 'toggle',
              value: _toggle,
              onChanged: (value) => setState(() => _toggle = value),
            ),
            WpCheckBox(
              label: const Text('check box'),
              value: _check,
              onChanged: (value) => setState(() => _check = value ?? false),
            ),
            const SizedBox(height: 12),
            WpButton(onPressed: () {}, child: const Text('button')),
          ],
        ),
      ),
    );
  }
}
