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

    test('resize: top-left kept; growth pushes down, shrink closes up', () {
      // a: medium -> wide at column 0 pushes b and the tiles under b down.
      final grown = _at(wpStartReflow(_start, const WpStartResize(ValueKey('a'), _w)));
      expect(grown['a'], (2, 0, _w));
      expect(grown['b'], (4, 2, _m));
      expect(grown['c'], (6, 2, _m));
      expect(grown['s1'], (4, 0, _s));
      // c: medium -> small; d is in other columns, nothing is under c.
      final shrunk = _at(wpStartReflow(_start, const WpStartResize(ValueKey('c'), _s)));
      expect(shrunk['c'], (4, 2, _s));
      expect(shrunk['d'], (6, 0, _m));
    });

    test('move: same-size occupant swaps (S5, one attempt)', () {
      final after = _at(wpStartReflow(
          _start, const WpStartMove(ValueKey('d'), row: 2, column: 2)));
      expect(after['d'], (2, 2, _m));
      expect(after['b'], (6, 0, _m));
    });

    test('move: onto a different size pushes down and closes up', () {
      final after = _at(wpStartReflow(
          _start, const WpStartMove(ValueKey('s4'), row: 2, column: 2)));
      expect(after['s4'], (2, 2, _s));
      expect(after['b'], (3, 2, _m));
      expect(after['c'], (5, 2, _m));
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
