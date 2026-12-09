import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

/// List pickers: one that expands in place and one that opens a full-screen
/// list.
Widget buildListPickerDemo() => const _ListPickerDemo();

class _ListPickerDemo extends StatefulWidget {
  const _ListPickerDemo();

  @override
  State<_ListPickerDemo> createState() => _ListPickerDemoState();
}

class _ListPickerDemoState extends State<_ListPickerDemo> {
  static const _colours = <String>['red', 'green', 'blue', 'yellow'];
  static const _countries = <String>[
    'australia',
    'brazil',
    'canada',
    'denmark',
    'egypt',
    'finland',
    'germany',
    'india',
    'japan',
    'kenya',
    'mexico',
    'norway',
  ];

  String? _colour = 'green';
  String? _country;
  String _size = 'medium';

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      children: [
        WpListPicker<String>(
          header: 'colour',
          items: _colours,
          value: _colour,
          onChanged: (value) => setState(() => _colour = value),
        ),
        WpListPicker<String>(
          header: 'country',
          placeholderText: 'choose a country',
          items: _countries,
          value: _country,
          onChanged: (value) => setState(() => _country = value),
        ),
        WpComboBox<String>(
          header: 'size',
          items: const ['small', 'medium', 'large'],
          value: _size,
          onChanged: (value) => setState(() => _size = value),
        ),
        const WpListPicker<String>(
          header: 'disabled',
          items: ['one', 'two'],
          value: 'one',
          onChanged: null,
        ),
      ],
    );
  }
}
