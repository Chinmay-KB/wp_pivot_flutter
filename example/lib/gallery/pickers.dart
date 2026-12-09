import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

/// Date picker, time picker and a bare looping selector.
Widget buildPickersDemo() => const _PickersDemo();

class _PickersDemo extends StatefulWidget {
  const _PickersDemo();

  @override
  State<_PickersDemo> createState() => _PickersDemoState();
}

class _PickersDemoState extends State<_PickersDemo> {
  DateTime _date = DateTime(2014, 4, 14);
  TimeOfDay _time = const TimeOfDay(hour: 7, minute: 30);
  TimeOfDay _alarm = const TimeOfDay(hour: 22, minute: 15);
  int _number = 5;
  static const _numbers =
      WpLoopingSelectorListSource<int>([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      children: [
        WpDatePicker(
          header: 'date',
          value: _date,
          onChanged: (value) => setState(() => _date = value),
        ),
        WpTimePicker(
          header: 'time',
          value: _time,
          onChanged: (value) => setState(() => _time = value),
        ),
        WpTimePicker(
          header: '24-hour, every 15 minutes',
          value: _alarm,
          use24HourFormat: true,
          minuteIncrement: 15,
          onChanged: (value) => setState(() => _alarm = value),
        ),
        WpDatePicker(
          header: 'disabled',
          value: _date,
          onChanged: null,
        ),
        const SizedBox(height: 24),
        Center(
          child: SizedBox(
            height: 444,
            child: WpLoopingSelector<int>(
              dataSource: _numbers,
              value: _number,
              semanticLabel: 'number',
              onChanged: (value) => setState(() => _number = value),
              itemBuilder: (context, value) =>
                  WpLoopingSelectorItem(primary: '$value', secondary: ' '),
            ),
          ),
        ),
      ],
    );
  }
}
