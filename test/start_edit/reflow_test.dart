import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';
import 'package:wp_pivot_flutter/src/start_edit/reflow.dart';

const _s = WpTileSize.small;
const _m = WpTileSize.medium;
const _w = WpTileSize.wide;

WpStartSlot _slot(String key, int row, int column, WpTileSize size) =>
    WpStartSlot(key: ValueKey(key), row: row, column: column, size: size);

/// Positions by key, for compact expectations.
Map<Object, (int, int, WpTileSize)> _at(List<WpStartSlot> slots) => {
      for (final slot in slots)
        (slot.key as ValueKey<Object?>).value!: (slot.row, slot.column, slot.size),
    };

/// The calibration Start of the WP8.1 trials (start-screen-interactions-02).
List<WpStartSlot> _nativeStart() => [
      _slot('phone', 0, 0, _m),
      _slot('messaging', 0, 2, _s),
      _slot('ie', 0, 3, _s),
      _slot('mail', 1, 2, _s),
      _slot('store', 1, 3, _s),
      _slot('people', 2, 0, _m),
      _slot('music', 2, 2, _s),
      _slot('xbox', 2, 3, _s),
      _slot('office', 3, 2, _s),
      _slot('onenote', 3, 3, _s),
      _slot('calendar', 4, 0, _m),
      _slot('kids', 4, 2, _m),
      _slot('photos', 6, 0, _w),
    ];

/// A typical Start: a wide tile, two mediums, a block of four smalls, a medium.
final _start = <WpStartSlot>[
  _slot('wide', 0, 0, _w),
  _slot('a', 2, 0, _m),
  _slot('b', 2, 2, _m),
  _slot('s1', 4, 0, _s),
  _slot('s2', 4, 1, _s),
  _slot('s3', 5, 0, _s),
  _slot('s4', 5, 1, _s),
  _slot('c', 4, 2, _m),
  _slot('d', 6, 0, _m),
];

void _expectValid(List<WpStartSlot> slots, int columns) {
  final cells = <(int, int)>{};
  for (final slot in slots) {
    expect(slot.column + slot.size.columnSpan, lessThanOrEqualTo(columns),
        reason: '$slot');
    for (var r = slot.row; r < slot.row + slot.size.rowSpan; r++) {
      for (var c = slot.column; c < slot.column + slot.size.columnSpan; c++) {
        expect(cells.add((r, c)), isTrue, reason: '$slot overlaps');
      }
    }
  }
}

const _cells = [(0, 0), (0, 2), (1, 1), (3, 3), (5, 0), (20, 1), (-2, 9), (0, -1)];

bool _fits(int row, int column, WpTileSize size, int columns) =>
    row >= 0 && column >= 0 && column + size.columnSpan <= columns;

/// Every in-grid change for [slots] at 4 columns.
List<WpStartChange> _changesFor(List<WpStartSlot> slots) => [
      const WpStartPin(ValueKey('new')),
      const WpStartPin(ValueKey('new small'), size: _s),
      const WpStartPin(ValueKey('new wide'), size: _w),
      const WpStartSetColumns(4),
      const WpStartSetColumns(6),
      for (final slot in slots) ...[
        WpStartUnpin(slot.key),
        for (final size in WpTileSize.values)
          if (_fits(slot.row, slot.column, size, 4)) WpStartResize(slot.key, size),
        for (final (r, c) in _cells)
          if (_fits(r, c, slot.size, 4)) WpStartMove(slot.key, row: r, column: c),
      ],
    ];

/// Every out-of-grid move and resize for [slots] at 4 columns.
List<WpStartChange> _outsideFor(List<WpStartSlot> slots) => [
      for (final slot in slots) ...[
        for (final size in WpTileSize.values)
          if (!_fits(slot.row, slot.column, size, 4)) WpStartResize(slot.key, size),
        for (final (r, c) in _cells)
          if (!_fits(r, c, slot.size, 4)) WpStartMove(slot.key, row: r, column: c),
      ],
    ];

void main() {
  group('invariants (hold under any rule)', () {
    final layouts = <String, List<WpStartSlot>>{
      'empty': const [],
      'typical': _start,
      'holey': [
        _slot('x', 0, 0, _s),
        _slot('y', 0, 3, _s),
        _slot('z', 3, 1, _m),
        _slot('q', 7, 0, _w),
      ],
    };

    for (final MapEntry(key: name, value: slots) in layouts.entries) {
      test('$name: valid, pure, deterministic, keys and sizes kept', () {
        final frozen = List<WpStartSlot>.unmodifiable(slots);
        for (final change in _changesFor(slots)) {
          final a = wpStartReflow(frozen, change);
          final b = wpStartReflow(frozen, change);
          expect(a, b, reason: 'deterministic: $change');
          final columns = change is WpStartSetColumns ? change.columns : 4;
          _expectValid(a, columns);
          final expected = {for (final s in slots) s.key: s.size};
          switch (change) {
            case WpStartPin(:final key, :final size):
              expected[key] = size;
            case WpStartUnpin(:final key):
              expected.remove(key);
            case WpStartResize(:final key, :final size):
              expected[key] = size;
            case WpStartMove() || WpStartSetColumns():
              break;
          }
          expect({for (final s in a) s.key: s.size}, expected, reason: '$change');
          expect(a.length, expected.length, reason: '$change');
        }
      });
    }

    test('random layouts stay valid under every change', () {
      final random = math.Random(132);
      for (var trial = 0; trial < 60; trial++) {
        final slots = <WpStartSlot>[];
        for (var i = 0; i < 12; i++) {
          final size = WpTileSize.values[random.nextInt(3)];
          final grown = wpStartReflow(slots, WpStartPin(ValueKey(i), size: size));
          slots
            ..clear()
            ..addAll(grown);
        }
        _expectValid(slots, 4);
        for (final change in _changesFor(slots)) {
          final columns = change is WpStartSetColumns ? change.columns : 4;
          _expectValid(wpStartReflow(slots, change), columns);
        }
        for (final change in _outsideFor(slots)) {
          expect(() => wpStartReflow(slots, change), throwsArgumentError);
        }
      }
    });

    test('a change that moves nothing returns equal slots', () {
      expect(wpStartReflow(_start, const WpStartSetColumns(4)), _start);
      for (final slot in _start) {
        expect(wpStartReflow(_start, WpStartResize(slot.key, slot.size)), _start);
        expect(
          wpStartReflow(
              _start, WpStartMove(slot.key, row: slot.row, column: slot.column)),
          _start,
        );
      }
    });

    test('throws ArgumentError for the specified errors', () {
      void throwsFor(List<WpStartSlot> slots, WpStartChange change,
              {int columns = 4}) =>
          expect(() => wpStartReflow(slots, change, columns: columns),
              throwsArgumentError,
              reason: '$change on $slots');
      const pin = WpStartPin(ValueKey('n'));
      throwsFor([_slot('a', 0, 0, _s), _slot('a', 0, 1, _s)], pin);
      throwsFor([_slot('a', 0, 0, _m), _slot('b', 1, 1, _s)], pin);
      throwsFor([_slot('a', 0, 3, _m)], pin);
      throwsFor([_slot('a', 0, 2, _w)], pin);
      throwsFor(_start, const WpStartPin(ValueKey('a')));
      throwsFor(_start, const WpStartUnpin(ValueKey('missing')));
      throwsFor(_start, const WpStartResize(ValueKey('missing'), _s));
      throwsFor(_start, const WpStartMove(ValueKey('missing'), row: 0, column: 0));
      // Outside the grid (Freeze B): the caller clamps first.
      throwsFor(_start, const WpStartMove(ValueKey('a'), row: -1, column: 0));
      throwsFor(_start, const WpStartMove(ValueKey('a'), row: 0, column: -1));
      throwsFor(_start, const WpStartMove(ValueKey('a'), row: 0, column: 3));
      throwsFor(_start, const WpStartMove(ValueKey('wide'), row: 8, column: 1));
      throwsFor(_start, const WpStartResize(ValueKey('b'), _w));
      expect(_outsideFor(_start), isNotEmpty);
      for (final change in _outsideFor(_start)) {
        throwsFor(_start, change);
      }
      // At 6 columns the same resize fits.
      expect(
          _at(wpStartReflow(_start, const WpStartResize(ValueKey('b'), _w),
              columns: 6))['b'],
          (2, 2, _w));
      // 6-column slots are invalid at 4 columns.
      throwsFor([_slot('a', 0, 4, _m)], const WpStartSetColumns(4));
      expect(wpStartReflow([_slot('a', 0, 4, _m)], const WpStartSetColumns(4),
          columns: 6), [_slot('a', 0, 0, _m)]);
    });
  });

  // WP8.1 emulator, 480x800, study start-screen-interactions-02. Each layout
  // is the native Start of that trial, read from its frames; each expectation
  // is the native end state. Rows are cells of 111 px (99 + 12 gutter).
  group('evidence (WP8.1 emulator trials)', () {
    // resize_people_r01 frame 0 (and resize_phone_r01 after its shrink).
    final smallPeople = <WpStartSlot>[
      _slot('people', 0, 0, _s),
      _slot('messaging', 0, 2, _s),
      _slot('ie', 0, 3, _s),
      _slot('mail', 1, 2, _s),
      _slot('store', 1, 3, _s),
      _slot('phone', 2, 0, _m),
      _slot('music', 2, 2, _s),
      _slot('xbox', 2, 3, _s),
      _slot('office', 3, 2, _s),
      _slot('onenote', 3, 3, _s),
      _slot('calendar', 4, 0, _m),
      _slot('kids', 4, 2, _m),
      _slot('photos', 6, 0, _w),
    ];
    // resize_people_r01 end state, which is resize_people_wide_r02 frame 0.
    final widePeople = [
      _slot('people', 0, 0, _w),
      for (final slot in smallPeople.skip(1))
        _slot((slot.key as ValueKey<String>).value, slot.row + 2, slot.column, slot.size),
    ];

    // edit_interactions_reflow-01/resize_phone_r01 (the trial of the same id in
    // edit_interactions_resize-confirmation-02 shows no resize).
    test('resize_phone_r01: medium to small, no other tile moves', () {
      final mediumPeople = [_slot('people', 0, 0, _m), ...smallPeople.skip(1)];
      expect(wpStartReflow(mediumPeople, const WpStartResize(ValueKey('people'), _s)),
          smallPeople);
    });

    test('resize_people_r01: small to wide pushes every later tile down two rows', () {
      final after = _at(wpStartReflow(smallPeople, const WpStartResize(ValueKey('people'), _w)));
      expect(after['people'], (0, 0, _w));
      // The smalls of columns 2-3 go from rows 0-3 to rows 2-5.
      expect(after['messaging'], (2, 2, _s));
      expect(after['store'], (3, 3, _s));
      expect(after['music'], (4, 2, _s));
      expect(after['onenote'], (5, 3, _s));
      // Phone moves down too, though its cells were free: rows 2-3 of
      // columns 0-1 are left empty.
      expect(after['phone'], (4, 0, _m));
      expect(after['calendar'], (6, 0, _m));
      expect(after['kids'], (6, 2, _m));
      // Photos was below the frame; it follows the same rule (assumed).
      expect(after['photos'], (8, 0, _w));
      expect(_at(widePeople), after);
    });

    test('resize_people_wide_r02: wide to medium, the hole in rows 0-1 stays', () {
      final after = wpStartReflow(widePeople, const WpStartResize(ValueKey('people'), _m));
      expect(after, [_slot('people', 0, 0, _m), ...widePeople.skip(1)]);
    });

    test('resize_people_medium_r03: medium to small empties row 1, which collapses', () {
      final mediumPeople = [_slot('people', 0, 0, _m), ...widePeople.skip(1)];
      final after = _at(wpStartReflow(mediumPeople, const WpStartResize(ValueKey('people'), _s)));
      expect(after['people'], (0, 0, _s));
      // Measured: the smalls rows 2-5 -> 1-4, Phone 4 -> 3, Calendar 6 -> 5.
      expect(after['messaging'], (1, 2, _s));
      expect(after['onenote'], (4, 3, _s));
      expect(after['phone'], (3, 0, _m));
      expect(after['calendar'], (5, 0, _m));
      expect(after['kids'], (5, 2, _m));
    });

    test('live_reorder_phone_to_people_r01-r03: medium onto medium swaps', () {
      final start = [
        _slot('phone', 0, 0, _m),
        _slot('messaging', 0, 2, _s),
        _slot('ie', 0, 3, _s),
        _slot('mail', 1, 2, _s),
        _slot('store', 1, 3, _s),
        _slot('people', 2, 0, _m),
        _slot('music', 2, 2, _s),
        _slot('xbox', 2, 3, _s),
        _slot('office', 3, 2, _s),
        _slot('onenote', 3, 3, _s),
        _slot('calendar', 4, 0, _m),
        _slot('kids', 4, 2, _m),
        _slot('photos', 6, 0, _w),
      ];
      final after = _at(wpStartReflow(start, const WpStartMove(ValueKey('phone'), row: 2, column: 0)));
      expect(after['people'], (0, 0, _m));
      expect(after['phone'], (2, 0, _m));
      // Calendar unmoved, and so is everything else.
      expect(after['calendar'], (4, 0, _m));
      for (final slot in start.where((s) => s.column >= 2 || s.row >= 4)) {
        expect(after[(slot.key as ValueKey<String>).value], (slot.row, slot.column, slot.size));
      }
    });

    // drop_phone_on_calendar_r01: the same layout before release (from stop
    // +180 ms) and at rest after Home.
    test('drop_phone_on_calendar_r01: down onto a same-size tile shifts the tiles between up', () {
      final start = _nativeStart();
      final after = _at(wpStartReflow(start, const WpStartMove(ValueKey('phone'), row: 4, column: 0)));
      expect(after, {
        ..._at(start),
        'people': (0, 0, _m),
        'calendar': (2, 0, _m),
        'phone': (4, 0, _m),
      });
    });

    // dwell_visit_row1_r01 and slow_drag_across_tiles_r01 frame 30 (before
    // release): the medium tile at row 0 held at row 1 moves every tile
    // from row 1 on, in reading order, down one row, both columns pairs,
    // and leaves its own place and row 1 of columns 2-3 empty.
    test('move: overlapping a tile pushes it and every later tile down', () {
      final start = [
        _slot('phone', 0, 0, _m),
        _slot('messaging', 0, 2, _s),
        _slot('ie', 0, 3, _s),
        _slot('mail', 1, 2, _s),
        _slot('store', 1, 3, _s),
        _slot('people', 2, 0, _m),
        _slot('music', 2, 2, _s),
        _slot('xbox', 2, 3, _s),
        _slot('office', 3, 2, _s),
        _slot('onenote', 3, 3, _s),
        _slot('calendar', 4, 0, _m),
        _slot('kids', 4, 2, _m),
        _slot('photos', 6, 0, _w),
      ];
      final after = _at(wpStartReflow(start, const WpStartMove(ValueKey('phone'), row: 1, column: 0)));
      expect(after['phone'], (1, 0, _m));
      expect(after['messaging'], (0, 2, _s));
      expect(after['ie'], (0, 3, _s));
      for (final slot in start.where((s) => s.row >= 1)) {
        expect(after[(slot.key as ValueKey<String>).value], (slot.row + 1, slot.column, slot.size),
            reason: '${slot.key}');
      }
    });

    // drop_row1_phone_r01 (released at row 1), then drop_row1_phone_inverse_r01,
    // restore_mail_up_r01 and restore_store_up_r01, each read at rest after
    // Home (after-*-rest.png beside each run): a move onto empty cells leaves
    // every other tile where it is, holes included; a move that empties a row
    // removes it.
    test('move: native drop sequence, at rest after each', () {
      final start = _nativeStart();
      var now = wpStartReflow(start, const WpStartMove(ValueKey('phone'), row: 1, column: 0));
      expect(_at(now), {
        for (final slot in start)
          (slot.key as ValueKey<String>).value: slot.key == const ValueKey('phone')
              ? (1, 0, _m)
              : (slot.row + (slot.row >= 1 ? 1 : 0), slot.column, slot.size),
      });
      final dropped = _at(now);
      now = wpStartReflow(now, const WpStartMove(ValueKey('phone'), row: 0, column: 0));
      expect(_at(now), {...dropped, 'phone': (0, 0, _m)});
      final back = _at(now);
      now = wpStartReflow(now, const WpStartMove(ValueKey('mail'), row: 1, column: 2));
      expect(_at(now), {...back, 'mail': (1, 2, _s)});
      now = wpStartReflow(now, const WpStartMove(ValueKey('store'), row: 1, column: 3));
      expect(_at(now), _at(start));
    });

    // resize_phone_r01, resize_people_r01, resize_people_wide_r02: one tap each.
    test('resize cycle: medium, small, wide, medium', () {
      expect(wpStartNextSize(_m), _s);
      expect(wpStartNextSize(_s), _w);
      expect(wpStartNextSize(_w), _m);
    });
  });

  // Everything below pins the PROVISIONAL rule documented on wpStartReflow.
  // None of it is native evidence yet (LT-REFLOW, capture asked on #127),
  // except where a spike is named.
  group('provisional rule', () {
    test('pin: after the last tile in reading order (S0: at the end)', () {
      expect(_at(wpStartReflow(const [], const WpStartPin(ValueKey('n'))))['n'],
          (0, 0, _m));
      final pinned = wpStartReflow(_start, const WpStartPin(ValueKey('n')));
      expect(pinned.last, _slot('n', 6, 2, _m));
      expect(pinned.sublist(0, _start.length), _start);
      // An earlier hole stays empty.
      final holey = [_slot('x', 0, 2, _m), _slot('y', 2, 0, _s)];
      expect(wpStartReflow(holey, const WpStartPin(ValueKey('n'))).last,
          _slot('n', 2, 1, _m));
    });

    test('unpin: tiles under the hole slide up; holes elsewhere stay', () {
      final after = _at(wpStartReflow(_start, const WpStartUnpin(ValueKey('a'))));
      expect(after.containsKey('a'), isFalse);
      // s1..s4 sat under a; they slide up into its place, d follows.
      expect(after['s1'], (2, 0, _s));
      expect(after['s3'], (3, 0, _s));
      expect(after['d'], (4, 0, _m));
      // b and c are in other columns and stay.
      expect(after['b'], (2, 2, _m));
      expect(after['c'], (4, 2, _m));

      // A hole above the vacated space isn't closed.
      final holey = [
        _slot('top', 0, 2, _m),
        _slot('gone', 2, 0, _m),
        _slot('under', 4, 0, _m),
      ];
      expect(_at(wpStartReflow(holey, const WpStartUnpin(ValueKey('gone'))))['under'],
          (2, 0, _m));
    });

    test('resize: a size equal to the current one changes nothing', () {
      expect(wpStartReflow(_start, const WpStartResize(ValueKey('a'), _m)), _start);
    });

    test('resize: a grow never collapses rows, even past an empty row', () {
      // Rows 1-2 are empty before the change. Growing x pushes y to row 2
      // and z from row 3 to row 5, which empties row 3: it must not collapse.
      final start = [
        _slot('x', 0, 0, _s),
        _slot('y', 0, 1, _s),
        _slot('z', 3, 0, _s),
      ];
      final after = _at(wpStartReflow(start, const WpStartResize(ValueKey('x'), _m)));
      expect(after['x'], (0, 0, _m));
      expect(after['y'], (2, 1, _s));
      expect(after['z'], (5, 0, _s));
    });

    test('resize: growth into empty cells moves nothing', () {
      final after = wpStartReflow(
          [_slot('x', 0, 0, _s), _slot('y', 2, 0, _m)], const WpStartResize(ValueKey('x'), _m));
      expect(after, [_slot('x', 0, 0, _m), _slot('y', 2, 0, _m)]);
    });

    test('move: same-size occupant swaps (S5 and the evidence group)', () {
      final after = _at(wpStartReflow(
          _start, const WpStartMove(ValueKey('d'), row: 2, column: 2)));
      expect(after['d'], (2, 2, _m));
      expect(after['b'], (6, 0, _m));
    });

    test('move: up onto a same-size tile swaps (moving up is unresolved)', () {
      final after = _at(wpStartReflow(
          _nativeStart(), const WpStartMove(ValueKey('calendar'), row: 0, column: 0)));
      expect(after['calendar'], (0, 0, _m));
      expect(after['phone'], (4, 0, _m));
      expect(after['people'], (2, 0, _m));
    });

    test('move: down onto a same-size tile with a tile straddling the columns swaps', () {
      final slots = [
        _slot('a', 0, 0, _m),
        _slot('wide', 2, 0, _w),
        _slot('b', 4, 0, _m),
      ];
      expect(_at(wpStartReflow(slots, const WpStartMove(ValueKey('a'), row: 4, column: 0))),
          {'a': (4, 0, _m), 'wide': (2, 0, _w), 'b': (0, 0, _m)});
    });

    test('move: onto a different size pushes it and later tiles down', () {
      final after = _at(wpStartReflow(
          _start, const WpStartMove(ValueKey('s4'), row: 2, column: 2)));
      expect(after['s4'], (2, 2, _s));
      expect(after['b'], (3, 2, _m));
      expect(after['c'], (5, 2, _m));
    });

    // The evidence push would leave rows 0-1 empty here, and the collapse
    // would undo the move: the 2.5.0 rule applies, as on 2.5.0.
    test('move: when the push would empty a row, the 2.5.0 rule applies', () {
      final wide = [_slot('a', 0, 0, _w), _slot('b', 2, 0, _m)];
      expect(_at(wpStartReflow(wide, const WpStartMove(ValueKey('a'), row: 2, column: 0))),
          {'a': (2, 0, _w), 'b': (4, 0, _m)});
      expect(_at(wpStartReflow(wide, const WpStartMove(ValueKey('a'), row: 3, column: 0))),
          {'a': (3, 0, _w), 'b': (5, 0, _m)});
      final taller = [...wide, _slot('c', 2, 2, _m), _slot('d', 4, 0, _m)];
      expect(_at(wpStartReflow(taller, const WpStartMove(ValueKey('a'), row: 2, column: 0))),
          {'a': (2, 0, _w), 'b': (4, 0, _m), 'c': (4, 2, _m), 'd': (6, 0, _m)});
    });

    test('move: a row below the others is pulled up to their bottom', () {
      final after = _at(wpStartReflow(
          _start, const WpStartMove(ValueKey('a'), row: 40, column: 2)));
      expect(after['a'], (8, 2, _m));
    });

    test('set columns: re-packs in reading order', () {
      final six = _at(wpStartReflow(_start, const WpStartSetColumns(6)));
      expect(six['wide'], (0, 0, _w));
      // a fits beside the wide tile, at or after it in reading order.
      expect(six['a'], (0, 4, _m));
      expect(six['b'], (2, 0, _m));
      expect(six['s1'], (2, 2, _s));
    });
  });
}
