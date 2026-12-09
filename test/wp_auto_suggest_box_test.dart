// WpAutoSuggestBox: the Toolkit AutoCompleteBox pop-up's placement and
// layout, and its tap and keyboard behaviour.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/wp_auto_suggest_box.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';
import 'package:wp_pivot_flutter/src/wp_text_box.dart';

const _accent = Color(0xff1ba1e2);
const _cities = ['Seattle', 'Seoul', 'Sevilla', 'Sydney'];

class _Harness extends StatefulWidget {
  const _Harness({
    this.top = 100,
    this.maxDropDownHeight = double.infinity,
    this.minimumPrefixLength = 1,
    this.focusNode,
    this.chosen,
    this.typed,
    this.header,
    this.enabled = true,
    this.light = false,
  });

  final String? header;
  final bool enabled;
  final bool light;

  final double top;
  final double maxDropDownHeight;
  final int minimumPrefixLength;
  final FocusNode? focusNode;
  final List<String>? chosen;
  final List<String>? typed;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  List<String> _suggestions = const [];

  @override
  Widget build(BuildContext context) => MaterialApp(
        home: WpPhoneTheme(
          data: (widget.light
                  ? const WpPhoneThemeData(
                      backgroundColor: Color(0xffffffff),
                      foregroundColor: Color(0xff000000),
                    )
                  : const WpPhoneThemeData.dark())
              .copyWith(accentColor: _accent),
          child: Scaffold(
            body: Stack(children: [
              Positioned(
                left: 0,
                width: 480,
                top: widget.top,
                child: WpAutoSuggestBox<String>(
                  key: const Key('box'),
                  header: widget.header,
                  enabled: widget.enabled,
                  focusNode: widget.focusNode,
                  suggestions: _suggestions,
                  maxDropDownHeight: widget.maxDropDownHeight,
                  minimumPrefixLength: widget.minimumPrefixLength,
                  onTextChanged: (text) {
                    widget.typed?.add(text);
                    setState(() {
                      _suggestions = text.isEmpty
                          ? const []
                          : _cities
                              .where((c) => c
                                  .toLowerCase()
                                  .startsWith(text.toLowerCase()))
                              .toList();
                    });
                  },
                  onSuggestionChosen: (c) => widget.chosen?.add(c),
                ),
              ),
            ]),
          ),
        ),
      );
}

void _surface(WidgetTester tester) {
  tester.view.physicalSize = const Size(480, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder get _popup => find.byKey(WpAutoSuggestBox.popupKey);

String _text(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).controller.text;

Future<void> _type(WidgetTester tester, String text) async {
  await tester.showKeyboard(find.byType(EditableText));
  await tester.enterText(find.byType(EditableText), text);
  await tester.pump();
  await tester.pump();
}

Color _itemColor(WidgetTester tester, int i) => tester
    .widget<Text>(find.descendant(
        of: find.byKey(WpAutoSuggestBox.itemKey(i)),
        matching: find.byType(Text)))
    .style!
    .color!;

void main() {
  testWidgets('the text sits 7 px in: TK padding 6,0,6,4', (tester) async {
    _surface(tester);
    await tester.pumpWidget(const _Harness(top: 0));
    expect(tester.getTopLeft(find.byType(EditableText)), const Offset(22, 17));
    expect(tester.getSize(find.byKey(const Key('box'))).height, 72);
  });

  testWidgets('pop-up below: 12 in, overlapping the border, 48 px items',
      (tester) async {
    _surface(tester);
    await tester.pumpWidget(const _Harness(top: 100));
    expect(_popup, findsNothing);
    await _type(tester, 'se');
    expect(_popup, findsOneWidget);
    final r = tester.getRect(_popup);
    // TK: x = overhang; y = overhang + 48 + PopupOffset 2 - 2 x border 3.
    expect(r.left, 12);
    expect(r.top, 100 + 12 + 48 + 2 - 6);
    expect(r.width, 480 - 24);
    // Border 3 + padding 8 top and bottom, three 48 px items.
    expect(r.height, 3 + 8 + 3 * 48 + 8 + 3);
    final deco = tester.widget<Container>(_popup).decoration! as BoxDecoration;
    expect(deco.color, const Color(0xffffffff));
    expect((deco.border! as Border).top,
        const BorderSide(color: _accent, width: 3));
    final item0 = tester.getRect(find.byKey(WpAutoSuggestBox.itemKey(0)));
    expect(item0.top, r.top + 3 + 8);
    expect(item0.height, 48);
    final text0 = tester.getTopLeft(find.descendant(
        of: find.byKey(WpAutoSuggestBox.itemKey(0)),
        matching: find.byType(Text)));
    expect(text0, Offset(12 + 3 + 8, item0.top + 7));
    expect(_itemColor(tester, 0), const Color(0xff000000));
    final style = tester
        .widget<Text>(find.descendant(
            of: find.byKey(WpAutoSuggestBox.itemKey(0)),
            matching: find.byType(Text)))
        .style!;
    expect(style.fontSize, WpTextBoxGeometry.fontSize);
  });

  testWidgets('pop-up above when there is more room above', (tester) async {
    _surface(tester);
    await tester.pumpWidget(const _Harness(top: 600));
    await _type(tester, 'se');
    final r = tester.getRect(_popup);
    // TK: bottom at overhang - PopupOffset + 2 x border.
    expect(r.bottom, 600 + 12 - 2 + 6);
    expect(r.left, 12);
  });

  testWidgets('capped by MaxDropDownHeight and by the room', (tester) async {
    _surface(tester);
    await tester.pumpWidget(const _Harness(top: 100, maxDropDownHeight: 100));
    await _type(tester, 's');
    expect(tester.getSize(_popup).height, 100);

    // A 400-high surface, box at 160: the control is at 172, with 172
    // above against 400 - 48 - 172 = 180 below, so the pop-up goes below
    // and the room, 180 - 2, binds (the four items need 214).
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = const Size(480, 400);
    await tester.pumpWidget(const _Harness(top: 160));
    await _type(tester, 's');
    expect(tester.getRect(_popup).top, 160 + 12 + 48 + 2 - 6);
    expect(tester.getSize(_popup).height, 178);
  });

  testWidgets('the keyboard takes room: the pop-up stays above it',
      (tester) async {
    _surface(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    // Default Scaffold, which removes the inset from its body.
    await tester.pumpWidget(const _Harness(top: 200));
    await _type(tester, 's');
    // Display 800 - 336 = 464: 212 above against 464 - 48 - 212 = 204
    // below, so above, room 210.
    final r = tester.getRect(_popup);
    expect(r.bottom, 200 + 12 - 2 + 6);
    expect(r.height, 210);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const _Harness(top: 100));
    await _type(tester, 's');
    // 112 above against 464 - 48 - 112 = 304 below: below, room 302.
    expect(tester.getRect(_popup).top, 100 + 12 + 48 + 2 - 6);
    expect(tester.getSize(_popup).height, 3 + 8 + 4 * 48 + 8 + 3);
    expect(tester.getRect(_popup).bottom, lessThanOrEqualTo(464));
  });

  testWidgets('the list padding does not scroll', (tester) async {
    _surface(tester);
    await tester.pumpWidget(const _Harness(top: 100, maxDropDownHeight: 120));
    await _type(tester, 's');
    final popup = tester.getRect(_popup);
    final list = tester.getRect(
        find.descendant(of: _popup, matching: find.byType(Scrollable)));
    expect(list.top, popup.top + 3 + 8);
    expect(list.bottom, popup.bottom - 3 - 8);
  });

  testWidgets('placed against the box under a header', (tester) async {
    _surface(tester);
    await tester.pumpWidget(const _Harness(top: 100, header: 'City'));
    await _type(tester, 'se');
    expect(tester.getRect(_popup).top, 100 + 27 + 12 + 48 + 2 - 6);
  });

  testWidgets('a press outside closes it and goes no further; focus stays',
      (tester) async {
    _surface(tester);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_Harness(focusNode: focus));
    await _type(tester, 'se');
    expect(_popup, findsOneWidget);
    await tester.tapAt(const Offset(240, 700));
    await tester.pump();
    await tester.pump();
    expect(_popup, findsNothing);
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('light theme items', (tester) async {
    _surface(tester);
    await tester.pumpWidget(const _Harness(light: true));
    await _type(tester, 'se');
    expect(_itemColor(tester, 0), const Color(0xde000000));
    final deco = tester.widget<Container>(_popup).decoration! as BoxDecoration;
    expect(deco.color, const Color(0xffffffff));
  });

  testWidgets('MinimumPrefixLength', (tester) async {
    _surface(tester);
    await tester.pumpWidget(const _Harness(minimumPrefixLength: 2));
    await _type(tester, 's');
    expect(_popup, findsNothing);
    await _type(tester, 'se');
    expect(_popup, findsOneWidget);
    await _type(tester, 's');
    expect(_popup, findsNothing);
  });

  testWidgets('a tap takes the suggestion, closes and keeps focus',
      (tester) async {
    _surface(tester);
    final chosen = <String>[];
    final typed = <String>[];
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester
        .pumpWidget(_Harness(focusNode: focus, chosen: chosen, typed: typed));
    await _type(tester, 'se');
    await tester.tap(find.byKey(WpAutoSuggestBox.itemKey(1)));
    await tester.pump();
    await tester.pump();
    expect(chosen, ['Seoul']);
    expect(_text(tester), 'Seoul');
    expect(typed, ['se'], reason: 'choosing is not user input');
    expect(_popup, findsNothing);
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('losing focus closes the pop-up', (tester) async {
    _surface(tester);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_Harness(focusNode: focus));
    await _type(tester, 'se');
    expect(_popup, findsOneWidget);
    focus.unfocus();
    await tester.pump();
    await tester.pump();
    expect(_popup, findsNothing);
  });

  testWidgets(
      'keyboard: Down/Up preview, wrap to the typed text, Escape, '
      'Enter', (tester) async {
    _surface(tester);
    final chosen = <String>[];
    await tester.pumpWidget(_Harness(chosen: chosen));
    await _type(tester, 'se');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_text(tester), 'Seattle');
    expect(_itemColor(tester, 0), _accent);
    expect(_itemColor(tester, 1), const Color(0xff000000));
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    }
    await tester.pump();
    expect(_text(tester), 'se', reason: 'past the last item: SearchText');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_text(tester), 'Sevilla');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(_text(tester), 'se');
    expect(_popup, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(chosen, ['Seoul']);
    expect(_text(tester), 'Seoul');
    expect(_popup, findsNothing);
  });

  testWidgets('disabling closes it', (tester) async {
    _surface(tester);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_Harness(focusNode: focus));
    await _type(tester, 'se');
    expect(_popup, findsOneWidget);
    await tester.pumpWidget(_Harness(focusNode: focus, enabled: false));
    await tester.pump();
    expect(_popup, findsNothing);
  });

  testWidgets(
      'keyboard: Down and F4 open it, Enter with none highlighted '
      'closes it', (tester) async {
    _surface(tester);
    final chosen = <String>[];
    await tester.pumpWidget(_Harness(chosen: chosen));
    await _type(tester, 'se');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(_popup, findsNothing);
    expect(chosen, isEmpty);
    expect(_text(tester), 'se');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump();
    expect(_popup, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.f4);
    await tester.pump();
    await tester.pump();
    expect(_popup, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.f4);
    await tester.pump();
    await tester.pump();
    expect(_popup, findsOneWidget);
  });
}
