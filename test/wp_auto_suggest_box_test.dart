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
  });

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
          data: const WpPhoneThemeData.dark().copyWith(accentColor: _accent),
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: Stack(children: [
              Positioned(
                left: 0,
                width: 480,
                top: widget.top,
                child: WpAutoSuggestBox<String>(
                  key: const Key('box'),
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

  testWidgets('capped by the room and by MaxDropDownHeight', (tester) async {
    _surface(tester);
    await tester.pumpWidget(const _Harness(top: 100, maxDropDownHeight: 100));
    await _type(tester, 's');
    expect(tester.getSize(_popup).height, 100);

    // Box at 300: control at 312, room below 800 - 48 - 312 - 2 = 438.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const _Harness(top: 300));
    await _type(tester, 's');
    expect(tester.getSize(_popup).height, 3 + 8 + 4 * 48 + 8 + 3);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const _Harness(top: 500));
    await _type(tester, 's');
    // Above: room 512 - 2 = 510 is more than the list needs.
    expect(tester.getSize(_popup).height, 3 + 8 + 4 * 48 + 8 + 3);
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

  testWidgets('disabled: no pop-up, no input', (tester) async {
    _surface(tester);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: WpAutoSuggestBox<String>(
          suggestions: _cities,
          enabled: false,
          onTextChanged: (_) {},
        ),
      ),
    ));
    await tester.tap(find.byType(EditableText), warnIfMissed: false);
    await tester.pump();
    expect(_popup, findsNothing);
  });
}
