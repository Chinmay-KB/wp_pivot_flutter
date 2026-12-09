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

/// Start as the earlier trials left it: the layout of the upward trials
/// (edit_interactions_up-calibration-02).
List<WpStartSlot> _upStart() => [
      _slot('people', 0, 0, _m),
      _slot('messaging', 0, 2, _s),
      _slot('ie', 0, 3, _s),
      _slot('mail', 1, 2, _s),
      _slot('store', 1, 3, _s),
      _slot('phone', 2, 0, _m),
      _slot('music', 2, 2, _s),
      _slot('xbox', 2, 3, _s),
      _slot('kids', 3, 2, _m),
      _slot('calendar', 4, 0, _m),
      _slot('photos', 6, 0, _w),
    ];

/// [slots] by key, every tile [rows] lower except [except], then [changes].
Map<Object, (int, int, WpTileSize)> _shifted(List<WpStartSlot> slots, int rows,
        {Set<String> except = const {}, Map<String, (int, int, WpTileSize)> changes = const {}}) =>
    {
      for (final slot in slots)
        (slot.key as ValueKey<String>).value: except.contains((slot.key as ValueKey<String>).value)
            ? (slot.row, slot.column, slot.size)
            : (slot.row + rows, slot.column, slot.size),
      ...changes,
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

    // The upward trials (edit_interactions_up-visit-*), 3 trials each, held
    // 2.5 s (up_visit_calendar_to_row0_r01 only 219 ms) and released at
    // home: the layout before release (wpStartMovePreview), read from the
    // hold frames in rows of the 0.9 plane, Photos included (the last row on
    // screen). Where the drop lands below the asked row, the other tiles are
    // drawn that many rows higher, so the gap stays under the finger; and a
    // tile pushed out of the grid's top shows above it. The expectations are
    // those layouts numbered from row 0.
    group('upward and two-tile moves (preview, 3 trials each)', () {
      Map<Object, (int, int, WpTileSize)> move(String key, int row, int column) =>
          _at(wpStartMovePreview(_upStart(), WpStartMove(ValueKey(key), row: row, column: column)));
      final start = _at(_upStart());
      test('up_visit_phone_to_row0: directly above, same size: a swap', () {
        expect(move('phone', 0, 0), {...start, 'phone': (0, 0, _m), 'people': (2, 0, _m)});
      });
      test('up_visit_music_to_row1: directly above, small: a swap', () {
        expect(move('music', 1, 2), {...start, 'music': (1, 2, _s), 'mail': (2, 2, _s)});
      });
      test('up_visit_kids_to_row1: directly above, onto four smalls: they move down into its home', () {
        expect(move('kids', 1, 2), {
          ...start,
          'kids': (1, 2, _m),
          'mail': (3, 2, _s),
          'store': (3, 3, _s),
          'music': (4, 2, _s),
          'xbox': (4, 3, _s),
        });
      });
      // On screen the tile under the target went up by the moved tile's
      // height, out of the grid's top; nothing else moved, Photos included:
      // Calendar's rows stay until release.
      test('up_visit_calendar_to_row0: up onto a same-size tile further up: it moves up out of the way', () {
        expect(move('calendar', 0, 0), _shifted(_upStart(), 2, changes: {'people': (0, 0, _m), 'calendar': (2, 0, _m)}));
      });
      test('up_visit_music_to_row0: the same for a small', () {
        expect(move('music', 0, 2), _shifted(_upStart(), 1, changes: {'messaging': (0, 2, _s), 'music': (1, 2, _s)}));
      });
      // Over the four smalls two rows up: they went up by Kid's Corner's
      // height (Mail and Store showing their lower parts above the grid's
      // top), Music and Xbox stayed, Kid's Corner's place stayed empty and
      // the left column didn't move. The push this replaced predicted
      // otherwise.
      test('up_visit_kids_to_row0: up its columns onto smalls: they move up out of the way', () {
        expect(move('kids', 0, 2), _shifted(_upStart(), 2, changes: {
          'kids': (2, 2, _m),
          'messaging': (0, 2, _s),
          'ie': (0, 3, _s),
          'mail': (1, 2, _s),
          'store': (1, 3, _s),
        }));
      });
      // On screen: People, Messaging and Mail one row up; Phone, Music, Xbox
      // and Kid's Corner one row down; Photos too (a sliver at the screen's
      // bottom), so the empty row under Kid's Corner stays until release.
      test('up_visit_calendar_to_row1: over two tiles, it lands below the upper one and pushes', () {
        expect(move('calendar', 1, 0), {
          ...start,
          'calendar': (2, 0, _m),
          'phone': (4, 0, _m),
          'music': (4, 2, _s),
          'xbox': (4, 3, _s),
          'kids': (5, 2, _m),
          'photos': (8, 0, _w),
        });
      });
      // The row-3 dwell (dwell_visit_row3_r01) in this layout. On screen:
      // Messaging, Mail, Music, Phone and Kid's Corner one row up; Calendar
      // and Photos one row down.
      test('down_visit_people_to_row3: over two tiles, it lands below the upper one and pushes', () {
        expect(move('people', 3, 0), {...start, 'people': (4, 0, _m), 'calendar': (6, 0, _m), 'photos': (8, 0, _w)});
      });
    });

    // up_drop_kids_to_row1_r01 then down_drop_kids_to_row3_r01, at rest after
    // Home: dropped at row 1 the layout was the preview's; dropped back on
    // the four smalls directly below its home, they moved up into it and
    // Start was as before (masked diff 0 against the calibration).
    test(
        'up_drop_kids_to_row1_r01 and back: the smalls move into the home both ways, at rest',
        () {
      final up = wpStartReflow(
          _upStart(), const WpStartMove(ValueKey('kids'), row: 1, column: 2));
      expect(_at(up), {
        ..._at(_upStart()),
        'kids': (1, 2, _m),
        'mail': (3, 2, _s),
        'store': (3, 3, _s),
        'music': (4, 2, _s),
        'xbox': (4, 3, _s),
      });
      expect(
          _at(wpStartReflow(
              up, const WpStartMove(ValueKey('kids'), row: 3, column: 2))),
          _at(_upStart()));
    });

    // After release, rows the move emptied go (provisional: no drop of these
    // was read at rest), as for a move onto empty cells.
    test('after release, the rows the move emptied go (provisional)', () {
      final up = wpStartReflow(_upStart(), const WpStartMove(ValueKey('calendar'), row: 0, column: 0));
      expect(_at(up)['photos'], (7, 0, _w));
      final straddle = wpStartReflow(_upStart(), const WpStartMove(ValueKey('calendar'), row: 1, column: 0));
      expect(_at(straddle)['photos'], (7, 0, _w));
    });

    // A chain of drops read at rest (edit_interactions_rest-drop-*, one trial
    // each, from the calibration of the upward trials), then two visits on
    // the layout it left (edit_interactions_l3-visit-*, 3 trials each).
    group('drops at rest, chained (edit_interactions_rest-drop-*)', () {
      // Kid's Corner from row 3 dropped at row 0, over the four smalls: they
      // moved up out of the way; renumbered, columns 0-1 of rows 0-1 stay
      // empty. Photos read from scrolled shots.
      final l1 = [
        _slot('messaging', 0, 2, _s),
        _slot('ie', 0, 3, _s),
        _slot('mail', 1, 2, _s),
        _slot('store', 1, 3, _s),
        _slot('people', 2, 0, _m),
        _slot('kids', 2, 2, _m),
        _slot('phone', 4, 0, _m),
        _slot('music', 4, 2, _s),
        _slot('xbox', 4, 3, _s),
        _slot('calendar', 6, 0, _m),
        _slot('photos', 8, 0, _w),
      ];
      test('rest_drop_kids_to_row0_r01: up its columns onto four smalls', () {
        expect(_at(wpStartReflow(_upStart(), const WpStartMove(ValueKey('kids'), row: 0, column: 2))), _at(l1));
      });

      // Messaging from row 0 dropped at row 3, inside Kid's Corner's lower
      // half: it landed at row 4 and pushed every tile starting at row 4 or
      // below down a row, Phone at (4,0) included, though it comes before
      // (4,2) in reading order. No row emptied.
      final l2 = [
        _slot('ie', 0, 3, _s),
        _slot('mail', 1, 2, _s),
        _slot('store', 1, 3, _s),
        _slot('people', 2, 0, _m),
        _slot('kids', 2, 2, _m),
        _slot('messaging', 4, 2, _s),
        _slot('phone', 5, 0, _m),
        _slot('music', 5, 2, _s),
        _slot('xbox', 5, 3, _s),
        _slot('calendar', 7, 0, _m),
        _slot('photos', 9, 0, _w),
      ];
      test('rest_drop_messaging_to_row3_r01: lands below the tile it straddles; the push is by row', () {
        expect(_at(wpStartReflow(l1, const WpStartMove(ValueKey('messaging'), row: 3, column: 2))), _at(l2));
      });

      // Music from row 5 dropped at (1,2) onto Mail: Mail slid left into the
      // free cell (1,1), during the hold and at rest. After release Phone,
      // Xbox and Calendar also moved up a row, into the empty cells above
      // them: every tile from row 5 fitted a row higher (rows close up).
      test('rest_drop_music_to_row1_r01: a small onto a small slides it left into a free cell', () {
        final after = _at(wpStartMovePreview(l2, const WpStartMove(ValueKey('music'), row: 1, column: 2)));
        expect(after, {..._at(l2), 'mail': (1, 1, _s), 'music': (1, 2, _s)});
      });

      // The layout at rest after it: the rows closed up after release.
      final l3 = [
        _slot('ie', 0, 3, _s),
        _slot('mail', 1, 1, _s),
        _slot('music', 1, 2, _s),
        _slot('store', 1, 3, _s),
        _slot('people', 2, 0, _m),
        _slot('kids', 2, 2, _m),
        _slot('phone', 4, 0, _m),
        _slot('messaging', 4, 2, _s),
        _slot('xbox', 4, 3, _s),
        _slot('calendar', 6, 0, _m),
        _slot('photos', 8, 0, _w),
      ];
      test('rest_drop_music_to_row1_r01 at rest: the tiles from row 5 rise a row after release', () {
        expect(_at(wpStartReflow(l2, const WpStartMove(ValueKey('music'), row: 1, column: 2))), _at(l3));
      });

      // IE, alone in row 0, dropped at (2,3) on Kid's Corner's top row: every
      // tile from row 2 went down a row and row 0 stayed empty during the
      // hold; after release it was removed. Calendar and Photos read from
      // scrolled shots.
      test('rest_drop_ie_to_row2_r01: a push whose move empties a row; the row goes after release', () {
        const move = WpStartMove(ValueKey('ie'), row: 2, column: 3);
        expect(_at(wpStartMovePreview(l3, move)), {
          for (final slot in l3) (slot.key as ValueKey<String>).value: (slot.row + (slot.row >= 2 ? 1 : 0), slot.column, slot.size),
          'ie': (2, 3, _s),
        });
        expect(_at(wpStartReflow(l3, move)), {
          for (final slot in l3) (slot.key as ValueKey<String>).value: (slot.row >= 2 ? slot.row : slot.row - 1, slot.column, slot.size),
          'ie': (1, 3, _s),
        });
      });

      test('visit_messaging_onto_music r01-r03: the smalls between slide left too', () {
        expect(_at(wpStartMovePreview(l3, const WpStartMove(ValueKey('messaging'), row: 1, column: 2))),
            {..._at(l3), 'mail': (1, 0, _s), 'music': (1, 1, _s), 'messaging': (1, 2, _s)});
      });
      // A slide that leaves the moved tile's row empty: the row goes after
      // release, as for every other move, and b, which then fits a row
      // higher, rises too (provisional: no trial shows it).
      test('a slide that empties a row removes it after release (provisional)', () {
        final start = [
          _slot('a', 0, 0, _m),
          _slot('m', 0, 3, _s),
          _slot('t', 1, 3, _s),
          _slot('x', 3, 3, _s),
          _slot('b', 4, 0, _m),
        ];
        const move = WpStartMove(ValueKey('x'), row: 1, column: 3);
        expect(_at(wpStartMovePreview(start, move)), {..._at(start), 't': (1, 2, _s), 'x': (1, 3, _s)});
        expect(_at(wpStartReflow(start, move)), {..._at(start), 't': (1, 2, _s), 'x': (1, 3, _s), 'b': (2, 0, _m)});
      });

      test('visit_xbox_onto_store r01-r03: the same from the last cell of the row', () {
        expect(_at(wpStartMovePreview(l3, const WpStartMove(ValueKey('xbox'), row: 1, column: 3))),
            {..._at(l3), 'mail': (1, 0, _s), 'music': (1, 1, _s), 'store': (1, 2, _s), 'xbox': (1, 3, _s)});
      });
    });

    // drop_phone_on_people_up_r01, at rest after Home: Phone from row 4 onto
    // People at row 0, Calendar between. People ended at row 0, Phone at 2,
    // Calendar at 4, and the other column two rows lower.
    test('drop_phone_on_people_up_r01: up onto a same-size tile further up, at rest', () {
      final start = [
        _slot('people', 0, 0, _m),
        _slot('messaging', 0, 2, _s),
        _slot('ie', 0, 3, _s),
        _slot('mail', 1, 2, _s),
        _slot('store', 1, 3, _s),
        _slot('calendar', 2, 0, _m),
        _slot('music', 2, 2, _s),
        _slot('xbox', 2, 3, _s),
        _slot('office', 3, 2, _s),
        _slot('onenote', 3, 3, _s),
        _slot('phone', 4, 0, _m),
        _slot('kids', 4, 2, _m),
        _slot('photos', 6, 0, _w),
      ];
      // Photos was below the screen: not read.
      final after = _at(wpStartReflow(start, const WpStartMove(ValueKey('phone'), row: 0, column: 0)))..remove('photos');
      expect(after, _shifted(start, 2, changes: {'people': (0, 0, _m), 'phone': (2, 0, _m), 'calendar': (4, 0, _m)})..remove('photos'));
    });

    // restore2_onenote_r01 (accidental), at rest after Home: Kid's Corner
    // from row 5 to row 3, directly above its home, onto Office and OneNote:
    // both ended at row 5, Calendar stayed, Photos moved up a row.
    test('restore2_onenote_r01: directly above its home, onto two smalls', () {
      final start = [
        _slot('people', 0, 0, _m),
        _slot('messaging', 0, 2, _s),
        _slot('ie', 0, 3, _s),
        _slot('mail', 1, 2, _s),
        _slot('store', 1, 3, _s),
        _slot('phone', 2, 0, _m),
        _slot('music', 2, 2, _s),
        _slot('xbox', 2, 3, _s),
        _slot('office', 3, 2, _s),
        _slot('onenote', 4, 3, _s),
        _slot('calendar', 4, 0, _m),
        _slot('kids', 5, 2, _m),
        _slot('photos', 7, 0, _w),
      ];
      expect(_at(wpStartReflow(start, const WpStartMove(ValueKey('kids'), row: 3, column: 2))), {
        ..._at(start),
        'kids': (3, 2, _m),
        'office': (5, 2, _s),
        'onenote': (5, 3, _s),
        'photos': (6, 0, _w),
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

  // Rearranging edge cases, 2026-12-09 (start-screen-interactions-02,
  // edit_interactions_edge-edge-*), each read at rest after Home and, for the
  // hold, from the frames. L0 is the layout the session started from
  // (edit_interactions_edge-state-00).
  group('edge cases at rest (edit_interactions_edge-*)', () {
    List<WpStartSlot> l0() => [
          _slot('mail', 0, 1, _s),
          _slot('music', 0, 2, _s),
          _slot('store', 0, 3, _s),
          _slot('ie', 1, 3, _s),
          _slot('people', 2, 0, _m),
          _slot('kids', 2, 2, _m),
          _slot('phone', 4, 0, _m),
          _slot('messaging', 4, 2, _s),
          _slot('xbox', 4, 3, _s),
          _slot('calendar', 6, 0, _m),
          _slot('photos', 8, 0, _w),
          _slot('queue', 10, 0, _m),
          _slot('grid', 11, 2, _m),
          _slot('office', 12, 0, _s),
          _slot('onenote', 12, 1, _s),
        ];
    // L1: IE dropped from (1,3) onto (0,0); row 1 emptied and went
    // (edge_setup_ie_to_00_r01).
    List<WpStartSlot> l1() => [
          _slot('ie', 0, 0, _s),
          _slot('mail', 0, 1, _s),
          _slot('music', 0, 2, _s),
          _slot('store', 0, 3, _s),
          _slot('people', 1, 0, _m),
          _slot('kids', 1, 2, _m),
          _slot('phone', 3, 0, _m),
          _slot('messaging', 3, 2, _s),
          _slot('xbox', 3, 3, _s),
          _slot('calendar', 5, 0, _m),
          _slot('photos', 7, 0, _w),
          _slot('queue', 9, 0, _m),
          _slot('grid', 10, 2, _m),
          _slot('office', 11, 0, _s),
          _slot('onenote', 11, 1, _s),
        ];
    test('edge_setup_ie_to_00_r01: L0 to L1', () {
      expect(_at(wpStartReflow(l0(), const WpStartMove(ValueKey('ie'), row: 0, column: 0))), _at(l1()));
    });

    // Music from (0,2) dropped inside Kid's Corner's lower half: it lands at
    // (4,2) and pushes by row (as rest_drop_messaging_to_row3_r01), leaving
    // row 4 of columns 0-1 free. Then Messaging from (5,2) up onto empty
    // (0,2): its row stays covered by Phone and Xbox, which, and every tile
    // below, fit a row higher. They stayed during the hold and rose after
    // release, in 4 of 4 trials (r01 and r03; r02 and r04 with Music and
    // Messaging swapped): L0 with Music and Messaging swapped.
    test('edge_block_push_music + edge_block_up_messaging r01-r04: rows close up after release', () {
      final pushed = wpStartReflow(l0(), const WpStartMove(ValueKey('music'), row: 3, column: 2));
      expect(_at(pushed), {
        for (final slot in l0())
          (slot.key as ValueKey<String>).value: (slot.row + (slot.row >= 4 ? 1 : 0), slot.column, slot.size),
        'music': (4, 2, _s),
      });
      const up = WpStartMove(ValueKey('messaging'), row: 0, column: 2);
      expect(_at(wpStartMovePreview(pushed, up)), {..._at(pushed), 'messaging': (0, 2, _s)},
          reason: 'during the hold nothing else moves');
      expect(_at(wpStartReflow(pushed, up)), {..._at(l0()), 'messaging': (0, 2, _s), 'music': (4, 2, _s)});
    });

    // L1, Messaging from (3,2) onto Music (0,2) in a row of four smalls: no
    // free cell, so no slide; Music went up a row out of the grid and the
    // rows were numbered again, during the hold and at rest (r01-r03).
    final lifted = {
      for (final slot in l1())
        (slot.key as ValueKey<String>).value: (slot.row + 1, slot.column, slot.size),
      'music': (0, 2, _s),
      'messaging': (1, 2, _s),
    };
    test('edge_nofree_messaging_onto_music r01-r03: a small onto a small with no free cell lifts it', () {
      const move = WpStartMove(ValueKey('messaging'), row: 0, column: 2);
      expect(_at(wpStartMovePreview(l1(), move)), lifted);
      expect(_at(wpStartReflow(l1(), move)), lifted);
    });

    // Then Messaging from (1,2) down onto empty (4,2): every tile from row 1,
    // Messaging included, rose a row after release, giving L1 (r01-r03).
    test('edge_nofree_restore_messaging_down r01-r03: rows close up with the dropped tile in the block', () {
      final start = [
        for (final MapEntry(:key, value: (row, column, size)) in lifted.entries) _slot(key, row, column, size),
      ];
      expect(_at(wpStartReflow(start, const WpStartMove(ValueKey('messaging'), row: 4, column: 2))), _at(l1()));
    });

    // L1, Calendar from (5,0) held at (2,0), over People's lower half: it
    // lands at row 3 and pushes by row. Rows 7-8 are empty during the hold
    // and gone at rest (Photos read at row 7 in scrolled shots; r01-r03).
    test('edge_straddle_calendar_to_row2 r01-r03: an upward straddle dropped', () {
      const move = WpStartMove(ValueKey('calendar'), row: 2, column: 0);
      final pushed = {
        for (final slot in l1())
          (slot.key as ValueKey<String>).value: (slot.row + (slot.row >= 3 ? 2 : 0), slot.column, slot.size),
        'calendar': (3, 0, _m),
      };
      expect(_at(wpStartMovePreview(l1(), move)), pushed);
      expect(_at(wpStartReflow(l1(), move)), {
        for (final MapEntry(:key, value: (row, column, size)) in pushed.entries)
          key: (row >= 9 ? row - 2 : row, column, size),
      });
    });

    // L2: People from (1,0) onto empty (5,2) (edge_med_setup_people_down_r01).
    List<WpStartSlot> l2() => [
          for (final slot in l1())
            if (slot.key != const ValueKey('people')) slot,
          _slot('people', 5, 2, _m),
        ];
    test('edge_med_setup_people_down_r01: onto empty cells, nothing else moves', () {
      expect(_at(wpStartReflow(l1(), const WpStartMove(ValueKey('people'), row: 5, column: 2))), _at(l2()));
    });

    // People from (5,2) up onto Kid's Corner (1,2), with columns 0-1 of rows
    // 1-2 free: Kid's Corner slid left to (1,0), during the hold and at
    // rest; nothing else moved (r01-r03).
    test('edge_med_people_onto_kids r01-r03: a medium onto a medium slides it left', () {
      const move = WpStartMove(ValueKey('people'), row: 1, column: 2);
      final slid = {..._at(l2()), 'people': (1, 2, _m), 'kids': (1, 0, _m)};
      expect(_at(wpStartMovePreview(l2(), move)), slid);
      expect(_at(wpStartReflow(l2(), move)), slid);
    });

    // After the straddle (Calendar (3,0), Phone (5,0), Messaging (5,2), Xbox
    // (5,3)): Phone directly above its home onto Calendar. With rows 3-4 of
    // columns 2-3 free, Calendar slid right, during the hold and at rest;
    // row 6, emptied, went after release (srest_phone_up_r01, one trial).
    // With Messaging and Xbox moved up beside Calendar first, the two swapped
    // (s2_phone_up r02-r03).
    test('edge_srest_phone_up_r01 and edge_s2_phone_up r02-r03: aside when free, else a swap', () {
      final straddled = wpStartReflow(l1(), const WpStartMove(ValueKey('calendar'), row: 2, column: 0));
      const up = WpStartMove(ValueKey('phone'), row: 3, column: 0);
      expect(_at(wpStartMovePreview(straddled, up)), {..._at(straddled), 'phone': (3, 0, _m), 'calendar': (3, 2, _m)});
      expect(_at(wpStartReflow(straddled, up)), {
        for (final MapEntry(:key, value: (row, column, size)) in _at(straddled).entries)
          key: (row >= 7 ? row - 1 : row, column, size),
        'phone': (3, 0, _m),
        'calendar': (3, 2, _m),
      });
      final beside = [
        for (final slot in straddled)
          if (slot.key == const ValueKey('messaging'))
            _slot('messaging', 3, 2, _s)
          else if (slot.key == const ValueKey('xbox'))
            _slot('xbox', 3, 3, _s)
          else
            slot,
      ];
      expect(_at(wpStartReflow(beside, up)), _at(l1()));
    });

    // srest_xbox_up_r01 (its hold landed on Calendar): Calendar from (4,2)
    // held at (2,2), over Kid's Corner's lower half, landed at row 3 and
    // pushed by row by 2 during the hold (Phone at 6); after release Phone
    // rose to 5 and Xbox to 6, Photos to 7 (scrolled shots): two boundaries
    // closed.
    test('srest_xbox_up_r01: a push of two rows closes back over two boundaries', () {
      final start = [
        ...l1().where((s) => !{'phone', 'messaging', 'xbox', 'calendar', 'photos', 'queue', 'grid', 'office', 'onenote'}
            .contains((s.key as ValueKey<String>).value)),
        _slot('messaging', 3, 2, _s),
        _slot('phone', 4, 0, _m),
        _slot('calendar', 4, 2, _m),
        _slot('xbox', 6, 3, _s),
        _slot('photos', 7, 0, _w),
        _slot('queue', 9, 0, _m),
        _slot('grid', 10, 2, _m),
        _slot('office', 11, 0, _s),
        _slot('onenote', 11, 1, _s),
      ];
      const move = WpStartMove(ValueKey('calendar'), row: 2, column: 2);
      expect(_at(wpStartMovePreview(start, move)), containsPair('phone', (6, 0, _m)));
      expect(_at(wpStartReflow(start, move)), {
        ..._at(start),
        'calendar': (3, 2, _m),
        'messaging': (5, 2, _s),
        'phone': (5, 0, _m),
        'xbox': (6, 3, _s),
      });
    });

    // n4_calendar_to_50_r01 (Start scrolled first): Calendar from (9,0)
    // dropped at (5,0), on Photos' top row: push by row, then Office and
    // OneNote rose two rows after release (scrolled shots): L1.
    test('n4_calendar_to_50_r01: after a push, tiles further down rise into the space', () {
      final start = [
        ...l1().where((s) => !{'xbox', 'calendar', 'photos', 'queue', 'grid', 'office', 'onenote'}
            .contains((s.key as ValueKey<String>).value)),
        _slot('xbox', 3, 3, _s),
        _slot('photos', 5, 0, _w),
        _slot('queue', 7, 0, _m),
        _slot('grid', 8, 2, _m),
        _slot('calendar', 9, 0, _m),
        _slot('office', 11, 0, _s),
        _slot('onenote', 11, 1, _s),
      ];
      expect(_at(wpStartReflow(start, const WpStartMove(ValueKey('calendar'), row: 5, column: 0))), _at(l1()));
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

    // Directly below its home, onto tiles within its columns: they move up
    // into the home (the mirror of down_drop_kids_to_row3_r01).
    test('move: directly below its home, the tiles there move up into it', () {
      final wide = [_slot('a', 0, 0, _w), _slot('b', 2, 0, _m)];
      expect(
          _at(wpStartReflow(
              wide, const WpStartMove(ValueKey('a'), row: 2, column: 0))),
          {'a': (2, 0, _w), 'b': (0, 0, _m)});
      // Row 3 straddles b's lower half: the drop lands below b, onto empty
      // cells, and the rows a left go (provisional).
      expect(
          _at(wpStartReflow(
              wide, const WpStartMove(ValueKey('a'), row: 3, column: 0))),
          {'a': (2, 0, _w), 'b': (0, 0, _m)});
      final taller = [...wide, _slot('c', 2, 2, _m), _slot('d', 4, 0, _m)];
      expect(
          _at(wpStartReflow(
              taller, const WpStartMove(ValueKey('a'), row: 2, column: 0))),
          {'a': (2, 0, _w), 'b': (0, 0, _m), 'c': (0, 2, _m), 'd': (4, 0, _m)});
    });

    // b is alone in rows 2-3: the push moves c down, removing the rows b
    // left would undo the move, and no trial shows either: the 2.5.0 rule.
    test(
        'move: when removing the emptied rows would undo the move, the 2.5.0 rule applies',
        () {
      final start = [
        _slot('a', 0, 0, _w),
        _slot('b', 2, 0, _m),
        _slot('c', 4, 0, _w)
      ];
      expect(
          _at(wpStartReflow(
              start, const WpStartMove(ValueKey('b'), row: 4, column: 0))),
          {'a': (0, 0, _w), 'b': (4, 0, _m), 'c': (6, 0, _w)});
    });

    test('move: a row below the others is pulled up to their bottom', () {
      final after = _at(wpStartReflow(
          _start, const WpStartMove(ValueKey('a'), row: 40, column: 2)));
      // Pulled up to row 8, then rows close up after release: it rises
      // while it fits a row higher, to beside d.
      expect(after['a'], (6, 2, _m));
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
