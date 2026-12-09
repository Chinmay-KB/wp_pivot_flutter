import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

import '../component_gallery_shell.dart';

/// Gallery page for [showWpMessageBox] and [WpSwivelTransition].
Widget buildMessageBoxDemo() => const _MessageBoxDemo();

class _MessageBoxDemo extends StatefulWidget {
  const _MessageBoxDemo();

  @override
  State<_MessageBoxDemo> createState() => _MessageBoxDemoState();
}

class _MessageBoxDemoState extends State<_MessageBoxDemo> {
  String _last = 'no result yet';

  Future<void> _show(
    String name, {
    String? title,
    required String content,
    String? primary,
    String? secondary,
    bool primaryEnabled = true,
  }) async {
    final result = await showWpMessageBox(
      context: context,
      title: title,
      content: Text(content),
      primaryButtonText: primary,
      secondaryButtonText: secondary,
      isPrimaryButtonEnabled: primaryEnabled,
    );
    if (mounted) setState(() => _last = '$name: ${result.name}');
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final rowStyle = TextStyle(
      fontFamily: theme.fontFamily,
      fontSize: 32,
      fontWeight: FontWeight.w300,
      color: theme.foregroundColor,
    );
    final noteStyle = TextStyle(
      fontFamily: theme.fontFamily,
      fontSize: 22,
      color: theme.foregroundColor.withAlpha(0x99),
    );
    Widget row(String label, VoidCallback onTap) => WpTiltEffect(
          child: Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(label, style: rowStyle),
              ),
            ),
          ),
        );
    return WpPhonePage(
      applicationTitle: 'components',
      pageTitle: 'message box',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        children: [
          row(
            'delete',
            () => _show(
              'delete',
              title: 'delete this item?',
              content: 'It will be removed from this phone.',
              primary: 'delete',
              secondary: 'cancel',
            ),
          ),
          row(
            'one button',
            () => _show(
              'one button',
              title: 'no network',
              content: "We can't connect right now. Try again later.",
              primary: 'ok',
            ),
          ),
          row(
            'disabled button',
            () => _show(
              'disabled button',
              title: 'sign in',
              content: 'Enter your password first.',
              primary: 'sign in',
              secondary: 'cancel',
              primaryEnabled: false,
            ),
          ),
          row(
            'no title',
            () => _show(
              'no title',
              content: 'Turn on location services?',
              primary: 'yes',
              secondary: 'no',
            ),
          ),
          const SizedBox(height: 24),
          Text(_last, style: noteStyle),
          const SizedBox(height: 12),
          Text(
            'Back or Escape closes with "none". A tap on the dimmed page '
            'does nothing, as on Windows Phone 8.1.',
            style: noteStyle,
          ),
        ],
      ),
    );
  }
}
