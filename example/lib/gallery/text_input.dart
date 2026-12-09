import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

import '../component_gallery_shell.dart';

/// The text input page: WpTextBox and WpPasswordBox, laid out like the
/// Toolkit's PhoneTextBox sample.
Widget buildTextInputDemo() => const _TextInputDemo();

class _TextInputDemo extends StatefulWidget {
  const _TextInputDemo();

  @override
  State<_TextInputDemo> createState() => _TextInputDemoState();
}

class _TextInputDemoState extends State<_TextInputDemo> {
  final _search = TextEditingController();
  String _status = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WpPhonePage(
        applicationTitle: 'components',
        pageTitle: 'text input',
        body: ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          children: [
            const WpTextBox(hint: 'First Name'),
            const WpTextBox(
              hint: 'Last Name',
              maxLength: 40,
              lengthIndicatorVisible: true,
              lengthIndicatorThreshold: 10,
            ),
            const WpTextBox(
              header: 'Subject',
              maxLength: 200,
              lengthIndicatorVisible: true,
            ),
            WpTextBox(
              hint: 'Search',
              controller: _search,
              actionIcon:
                  const Icon(Icons.search, size: 26, color: Color(0xff000000)),
              actionIconSemanticLabel: 'search',
              onActionIconTap: () =>
                  setState(() => _status = 'search: ${_search.text}'),
            ),
            const WpPasswordBox(header: 'Password'),
            const WpTextBox(header: 'Read only', readOnly: true),
            const WpTextBox(header: 'Disabled', hint: 'Hint', enabled: false),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _status,
                style: const TextStyle(
                  color: Color(0x99ffffff),
                  fontSize: 20,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      );
}
