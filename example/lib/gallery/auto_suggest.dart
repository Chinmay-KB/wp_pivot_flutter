import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

import '../component_gallery_shell.dart';

/// The auto-suggest page: a WpAutoSuggestBox over a list of cities, filtered
/// by prefix as the Toolkit's AutoCompleteBox does by default.
Widget buildAutoSuggestDemo() => const _AutoSuggestDemo();

const _cities = <String>[
  'Amsterdam',
  'Athens',
  'Auckland',
  'Bangalore',
  'Barcelona',
  'Beijing',
  'Berlin',
  'Bogotá',
  'Boston',
  'Brussels',
  'Cairo',
  'Chicago',
  'Delhi',
  'Dublin',
  'Helsinki',
  'Hong Kong',
  'Istanbul',
  'Lisbon',
  'London',
  'Madrid',
  'Melbourne',
  'Mexico City',
  'Montreal',
  'Moscow',
  'Mumbai',
  'Nairobi',
  'New York',
  'Oslo',
  'Paris',
  'Prague',
  'Redmond',
  'Rome',
  'San Francisco',
  'São Paulo',
  'Seattle',
  'Seoul',
  'Shanghai',
  'Singapore',
  'Stockholm',
  'Sydney',
  'Tokyo',
  'Toronto',
  'Vancouver',
  'Vienna',
  'Warsaw',
  'Zurich',
];

class _AutoSuggestDemo extends StatefulWidget {
  const _AutoSuggestDemo();

  @override
  State<_AutoSuggestDemo> createState() => _AutoSuggestDemoState();
}

class _AutoSuggestDemoState extends State<_AutoSuggestDemo> {
  List<String> _suggestions = const [];
  String _chosen = '';

  void _filter(String text) {
    final prefix = text.toLowerCase();
    setState(() {
      _suggestions = text.isEmpty
          ? const []
          : _cities.where((c) => c.toLowerCase().startsWith(prefix)).toList();
    });
  }

  @override
  Widget build(BuildContext context) => WpPhonePage(
        applicationTitle: 'components',
        pageTitle: 'auto suggest',
        body: ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          children: [
            WpAutoSuggestBox<String>(
              header: 'City',
              hint: 'Type a city',
              suggestions: _suggestions,
              onTextChanged: _filter,
              onSuggestionChosen: (city) => setState(() => _chosen = city),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _chosen.isEmpty ? '' : 'chosen: $_chosen',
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
