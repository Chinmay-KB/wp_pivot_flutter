import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

/// Toolkit ExpanderView and MultiselectList, after the Toolkit samples: a
/// few threads that open, and an inbox whose check boxes slide in when the
/// start edge is touched or "select" is pressed.
Widget buildListsDemo() => const _ListsDemo();

const _threads = <(String, String, List<String>)>[
  ('Ellen', '3 messages', ['lunch tomorrow?', 'the new place', 'at noon']),
  ('Ryan', '2 messages', ['did you see the game', 'unbelievable ending']),
  ('Kim', 'no new messages', <String>[]),
];

const _mail = <(String, String, String)>[
  ('Anna', 'Quarterly numbers', '9:41a'),
  ('Ben', 'Re: weekend plans', '8:15a'),
  ('Carla', 'Photos from the trip', 'Tue'),
  ('Dmitri', 'Invoice #2041', 'Mon'),
  ('Eve', 'Your order has shipped', 'Sun'),
  ('Farid', 'Lunch?', 'Sat'),
];

class _ListsDemo extends StatefulWidget {
  const _ListsDemo();

  @override
  State<_ListsDemo> createState() => _ListsDemoState();
}

class _ListsDemoState extends State<_ListsDemo> {
  final _selection = WpMultiselectController<String>();

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final fg = theme.foregroundColor;
    final subtle = fg.withAlpha(0x99);
    return ColoredBox(
      color: theme.backgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // TK sample: the ExpanderViews sit in a ListBox with margin 12.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (name, summary, lines) in _threads)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: WpExpanderView(
                      semanticLabel: name,
                      nonExpandable: lines.isEmpty,
                      nonExpandableHeader: Text(
                        name,
                        style: TextStyle(
                            fontSize: 42.667,
                            fontWeight: FontWeight.w300,
                            color: fg),
                      ),
                      header: Text(
                        name,
                        style: TextStyle(
                            fontSize: 42.667,
                            fontWeight: FontWeight.w300,
                            color: fg),
                      ),
                      expander: Text(
                        summary,
                        style: TextStyle(fontSize: 20, color: subtle),
                      ),
                      items: <Widget>[
                        for (final line in lines)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(line,
                                style: TextStyle(fontSize: 25.333, color: fg)),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child:
                      Text('inbox', style: TextStyle(fontSize: 32, color: fg)),
                ),
                ListenableBuilder(
                  listenable: _selection,
                  builder: (context, _) => WpButton(
                    onPressed: () => _selection.selectionEnabled =
                        !_selection.selectionEnabled,
                    child: Text(_selection.selectionEnabled
                        ? 'cancel (${_selection.selected.length})'
                        : 'select'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: WpMultiselectList<String>(
              controller: _selection,
              hintPanelHeight: 90,
              items: [for (final m in _mail) m.$1],
              itemInfoBuilder: (context, sender) => Padding(
                padding: const EdgeInsets.fromLTRB(0, 9, 24, 0),
                child: SizedBox(
                  width: 74,
                  child: Text(
                    _mail.firstWhere((m) => m.$1 == sender).$3,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 20, color: subtle),
                  ),
                ),
              ),
              itemBuilder: (context, sender) {
                final subject = _mail.firstWhere((m) => m.$1 == sender).$2;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(sender,
                          style: TextStyle(
                              fontSize: 42.667,
                              fontWeight: FontWeight.w300,
                              color: fg)),
                      Text(subject,
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: theme.accentColor)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
