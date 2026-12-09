// WpTextBox and WpPasswordBox: layout, states and the length indicator's
// motion, from the WP8.1 Silverlight TextBox/PasswordBox templates and the
// Toolkit's PhoneTextBox.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/silverlight_easing.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';
import 'package:wp_pivot_flutter/src/wp_text_box.dart';

const _accent = Color(0xff1ba1e2);
const _width = 480.0;

Widget _host(Widget child,
    {WpPhoneThemeData theme = const WpPhoneThemeData.dark(),
    bool reduceMotion = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(_width, 800),
        disableAnimations: reduceMotion,
      ),
      child: WpPhoneTheme(
        data: theme.copyWith(accentColor: _accent),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: _width, child: child),
          ),
        ),
      ),
    ),
  );
}

BoxDecoration _box(WidgetTester tester) =>
    tester.widget<DecoratedBox>(find.byKey(WpTextBox.boxKey)).decoration
        as BoxDecoration;

Color _borderColor(WidgetTester tester) =>
    (_box(tester).border! as Border).top.color;

Color _textColor(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).style.color!;

Offset _origin(WidgetTester tester, Finder control) =>
    tester.getTopLeft(control);

void main() {
  group('layout (SDK TextBox template)', () {
    testWidgets('72 tall, border 12 in, text 18 in from the start',
        (tester) async {
      await tester.pumpWidget(_host(const WpTextBox(key: Key('box'))));
      final control = find.byKey(const Key('box'));
      expect(tester.getSize(control), const Size(_width, 72));
      final o = _origin(tester, control);
      final box = tester.getRect(find.byKey(WpTextBox.boxKey));
      expect(box, Rect.fromLTWH(o.dx + 12, o.dy + 12, _width - 24, 48));
      expect((_box(tester).border! as Border).top.width, 3);
      // 12 overhang + 3 border + 2 padding + 1 inner margin.
      final text = tester.getTopLeft(find.byType(EditableText));
      expect(text - o, const Offset(18, 19));
      final style =
          tester.widget<EditableText>(find.byType(EditableText)).style;
      expect(style.fontSize, 25.333);
    });

    testWidgets('a password box sets its text 2 further in', (tester) async {
      await tester.pumpWidget(_host(const WpPasswordBox(key: Key('box'))));
      final o = _origin(tester, find.byKey(const Key('box')));
      final text = tester.getTopLeft(find.byType(EditableText));
      expect(text - o, const Offset(20, 19));
      expect(tester.getSize(find.byKey(const Key('box'))).height, 72);
    });

    testWidgets('header: subtle 20 px line 12 in, then the box',
        (tester) async {
      await tester.pumpWidget(
          _host(const WpTextBox(key: Key('box'), header: 'Subject')));
      final o = _origin(tester, find.byKey(const Key('box')));
      final header = tester.getRect(find.byKey(WpTextBox.headerKey));
      expect(header.topLeft - o, const Offset(12, 0));
      expect(tester.getSize(find.byKey(const Key('box'))).height, 27 + 72);
      expect(tester.getTopLeft(find.byKey(WpTextBox.boxKey)) - o,
          const Offset(12, 27 + 12));
      final text = tester.widget<Text>(find.byKey(WpTextBox.headerKey));
      expect(text.style!.fontSize, 20);
      expect(text.style!.color, const Color(0x99ffffff));
    });
  });

  group('states (SDK ThemeResources)', () {
    testWidgets('dark: rest, focused, disabled, read only', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(_host(WpTextBox(focusNode: focus)));
      expect(_box(tester).color, const Color(0xbfffffff));
      expect(_borderColor(tester), const Color(0xbfffffff));
      expect(_textColor(tester), const Color(0xff000000));

      focus.requestFocus();
      await tester.pump();
      expect(_box(tester).color, const Color(0xffffffff));
      expect(_borderColor(tester), _accent);

      await tester.pumpWidget(
          _host(WpTextBox(focusNode: focus, enabled: false, header: 'h')));
      await tester.pump();
      expect(focus.hasFocus, isFalse);
      expect(tester.widget<Text>(find.byKey(WpTextBox.headerKey)).style!.color,
          const Color(0x66ffffff));
      expect(_box(tester).color, const Color(0x00000000));
      expect(_borderColor(tester), const Color(0x66ffffff));
      expect(_textColor(tester), const Color(0x66ffffff));

      await tester
          .pumpWidget(_host(WpTextBox(focusNode: focus, readOnly: true)));
      focus.requestFocus();
      await tester.pump();
      expect(_box(tester).color, const Color(0xbfffffff));
      expect(_borderColor(tester), const Color(0xbfffffff));
      expect(_textColor(tester), const Color(0x77000000));
    });

    testWidgets('light theme palette', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      const light = WpPhoneThemeData(
        backgroundColor: Color(0xffffffff),
        foregroundColor: Color(0xff000000),
      );
      await tester.pumpWidget(_host(WpTextBox(focusNode: focus), theme: light));
      expect(_box(tester).color, const Color(0x26000000));
      expect(_textColor(tester), const Color(0xde000000));
      focus.requestFocus();
      await tester.pump();
      expect(_box(tester).color, const Color(0x00000000));
      expect(_borderColor(tester), _accent);
    });

    testWidgets('a tap anywhere on the control focuses it', (tester) async {
      for (final password in [false, true]) {
        final focus = FocusNode();
        addTearDown(focus.dispose);
        await tester.pumpWidget(_host(password
            ? WpPasswordBox(key: const Key('box'), focusNode: focus)
            : WpTextBox(key: const Key('box'), focusNode: focus)));
        // The overhang's corner, outside the border.
        await tester.tapAt(tester.getTopLeft(find.byKey(const Key('box'))) +
            const Offset(2, 2));
        await tester.pump();
        expect(focus.hasFocus, isTrue, reason: 'password: $password');
        focus.unfocus();
        await tester.pump();
        await tester.tap(find.byType(EditableText));
        await tester.pump();
        expect(focus.hasFocus, isTrue, reason: 'password: $password');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('light theme: read only, disabled, header', (tester) async {
      const light = WpPhoneThemeData(
        backgroundColor: Color(0xffffffff),
        foregroundColor: Color(0xff000000),
      );
      await tester.pumpWidget(
          _host(const WpTextBox(readOnly: true, header: 'h'), theme: light));
      expect(_textColor(tester), const Color(0x2e000000));
      expect(tester.widget<Text>(find.byKey(WpTextBox.headerKey)).style!.color,
          const Color(0x66000000));
      await tester.pumpWidget(
          _host(const WpTextBox(enabled: false, header: 'h'), theme: light));
      expect(_textColor(tester), const Color(0x4d000000));
      expect(_borderColor(tester), const Color(0x4d000000));
      expect(tester.widget<Text>(find.byKey(WpTextBox.headerKey)).style!.color,
          const Color(0x4d000000));
      await tester.pumpWidget(_host(
          const WpTextBox(lengthIndicatorVisible: true, maxLength: 9),
          theme: light));
      expect(
          tester
              .widget<Text>(find.byKey(WpTextBox.lengthIndicatorKey))
              .style!
              .color,
          const Color(0xde000000));
    });

    testWidgets('a tap focuses; disabled boxes take no input', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester
          .pumpWidget(_host(WpTextBox(focusNode: focus, enabled: false)));
      await tester.tap(find.byKey(WpTextBox.boxKey), warnIfMissed: false);
      await tester.pump();
      expect(focus.hasFocus, isFalse);
      await tester.pumpWidget(_host(WpTextBox(focusNode: focus)));
      await tester.tap(find.byKey(WpTextBox.boxKey));
      await tester.pump();
      expect(focus.hasFocus, isTrue);
    });
  });

  group('hint (TK PhoneTextBox)', () {
    testWidgets('shown while empty and unfocused, in the read-only brush',
        (tester) async {
      final focus = FocusNode();
      final controller = TextEditingController();
      addTearDown(focus.dispose);
      addTearDown(controller.dispose);
      await tester.pumpWidget(_host(WpTextBox(
          key: const Key('box'),
          hint: 'First Name',
          focusNode: focus,
          controller: controller)));
      final hint = find.byKey(WpTextBox.hintKey);
      expect(hint, findsOneWidget);
      final o = _origin(tester, find.byKey(const Key('box')));
      // Border 12 + 3, hint margin 3; centred in the 42 px interior.
      expect(tester.getTopLeft(hint) - o, const Offset(18, 19));
      expect(tester.widget<Text>(hint).style!.color, const Color(0x77000000));

      focus.requestFocus();
      await tester.pump();
      expect(hint, findsNothing, reason: 'TK OnGotFocus collapses the hint');

      controller.text = 'Ann';
      await tester.pump();
      expect(hint, findsNothing);
      controller.text = '';
      await tester.pump();
      expect(hint, findsOneWidget,
          reason: 'TK OnTextChanged shows it again for empty text');

      controller.text = 'Ann';
      focus.unfocus();
      await tester.pump();
      expect(hint, findsNothing);
    });

    testWidgets('not shown when disabled', (tester) async {
      await tester
          .pumpWidget(_host(const WpTextBox(hint: 'First', enabled: false)));
      expect(find.byKey(WpTextBox.hintKey), findsNothing);
    });

    testWidgets('header and hint label the text field', (tester) async {
      final handle = tester.ensureSemantics();
      await tester
          .pumpWidget(_host(const WpTextBox(header: 'Subject', hint: 'Re:')));
      final node = tester.getSemantics(find.byType(EditableText));
      expect(node.label, contains('Subject'));
      expect(node.hint, 'Re:');
      // ignore: deprecated_member_use
      expect(node, containsSemantics(isTextField: true));
      handle.dispose();
    });
  });

  group('length indicator (TK PhoneTextBox)', () {
    Widget indicatorBox(TextEditingController c, {bool reduce = false}) =>
        _host(
          WpTextBox(
            key: const Key('box'),
            controller: c,
            maxLength: 40,
            lengthIndicatorVisible: true,
            lengthIndicatorThreshold: 10,
          ),
          reduceMotion: reduce,
        );

    double y(WidgetTester tester) => tester
        .widget<Transform>(find
            .ancestor(
                of: find.byKey(WpTextBox.lengthIndicatorKey),
                matching: find.byType(Transform))
            .first)
        .transform
        .getTranslation()
        .y;

    testWidgets('slides 32 px out over 350 ms once the threshold is reached',
        (tester) async {
      final c = TextEditingController(text: 'abcdefghi');
      addTearDown(c.dispose);
      await tester.pumpWidget(indicatorBox(c));
      final control = find.byKey(const Key('box'));
      expect(find.byKey(WpTextBox.lengthIndicatorKey), findsNothing);
      expect(tester.getSize(control).height, 72);

      c.text = 'abcdefghij';
      await tester.pump();
      expect(tester.widget<Text>(find.byKey(WpTextBox.lengthIndicatorKey)).data,
          '10/40');
      // The 27 px reserve appears at once.
      expect(tester.getSize(control).height, 72 + 27);
      expect(y(tester), 0);
      final opacity = tester.widget<Opacity>(find
          .ancestor(
              of: find.byKey(WpTextBox.lengthIndicatorKey),
              matching: find.byType(Opacity))
          .first);
      expect(opacity.opacity, 0.6);

      await tester.pump(const Duration(milliseconds: 100));
      const curve = SilverlightEasing.exponential(exponent: 6);
      expect(y(tester), closeTo(32 * curve.transform(100 / 350), 1e-6));
      await tester.pump(const Duration(milliseconds: 250));
      expect(y(tester), 32);
      // Root grid bottom 72, minus PhoneMargin 12, plus 32; 12 from the end.
      final o = _origin(tester, control);
      final r = tester.getRect(find.byKey(WpTextBox.lengthIndicatorKey));
      expect(r.bottom - o.dy, 72 - 12 + 32);
      expect(o.dx + _width - r.right, 12);
      expect(r.height, 27);
      final style =
          tester.widget<Text>(find.byKey(WpTextBox.lengthIndicatorKey)).style!;
      expect(style.fontSize, 20);
      expect(style.color, const Color(0xffffffff));
    });

    testWidgets('hiding: reserve goes at once, text slides back then goes',
        (tester) async {
      final c = TextEditingController(text: 'abcdefghij');
      addTearDown(c.dispose);
      await tester.pumpWidget(indicatorBox(c));
      expect(y(tester), 32);
      c.text = 'abc';
      await tester.pump();
      expect(tester.getSize(find.byKey(const Key('box'))).height, 72);
      await tester.pump(const Duration(milliseconds: 349));
      expect(find.byKey(WpTextBox.lengthIndicatorKey), findsOneWidget);
      expect(y(tester), lessThan(1));
      await tester.pump(const Duration(milliseconds: 2));
      await tester.pump();
      expect(find.byKey(WpTextBox.lengthIndicatorKey), findsNothing);
    });

    testWidgets('reduced motion: no slide', (tester) async {
      final c = TextEditingController(text: 'abc');
      addTearDown(c.dispose);
      await tester.pumpWidget(indicatorBox(c, reduce: true));
      c.text = 'abcdefghijk';
      await tester.pump();
      expect(y(tester), 32);
    });

    testWidgets('DisplayedMaxLength replaces the maximum shown',
        (tester) async {
      await tester.pumpWidget(_host(const WpTextBox(
          lengthIndicatorVisible: true, displayedMaxLength: 500)));
      expect(tester.widget<Text>(find.byKey(WpTextBox.lengthIndicatorKey)).data,
          '0/500');
      await tester.pumpWidget(_host(const WpTextBox(
          lengthIndicatorVisible: true, maxLength: 40, displayedMaxLength: 0)));
      expect(tester.widget<Text>(find.byKey(WpTextBox.lengthIndicatorKey)).data,
          '0/40');
    });

    testWidgets('maxLength limits the text', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(_host(WpTextBox(controller: c, maxLength: 3)));
      await tester.enterText(find.byType(EditableText), 'abcdef');
      expect(c.text, 'abc');
    });
  });

  group('action icon (TK PhoneTextBox)', () {
    testWidgets('84 x 72 target at the bottom end; 48 px text padding',
        (tester) async {
      var taps = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(_host(WpTextBox(
        key: const Key('box'),
        focusNode: focus,
        actionIcon:
            const ColoredBox(key: Key('icon'), color: Color(0xffff0000)),
        onActionIconTap: () => taps++,
      )));
      final o = _origin(tester, find.byKey(const Key('box')));
      final target = tester.getRect(find.byKey(WpTextBox.actionIconKey));
      expect(target, Rect.fromLTWH(o.dx + _width - 84, o.dy, 84, 72));
      final icon = tester.getRect(find.byKey(const Key('icon')));
      expect(icon.size, const Size(26, 26));
      expect(icon.center, target.center);
      // 480 - 2 x 12 - 2 x 3 - 3 - 3 - 48.
      expect(tester.getSize(find.byType(EditableText)).width, 480 - 84);

      await tester.tap(find.byKey(WpTextBox.actionIconKey));
      await tester.pump();
      expect(taps, 1);
      expect(focus.hasFocus, isFalse);
    });

    testWidgets('HidesActionItemWhenEmpty', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(_host(WpTextBox(
        controller: c,
        actionIcon: const SizedBox(),
        hidesActionIconWhenEmpty: true,
      )));
      expect(find.byKey(WpTextBox.actionIconKey), findsNothing);
      expect(tester.getSize(find.byType(EditableText)).width, 480 - 36);
      c.text = 'x';
      await tester.pump();
      expect(find.byKey(WpTextBox.actionIconKey), findsOneWidget);
    });
  });

  testWidgets('password box obscures with U+25CF', (tester) async {
    await tester.pumpWidget(_host(const WpPasswordBox()));
    final e = tester.widget<EditableText>(find.byType(EditableText));
    expect(e.obscureText, isTrue);
    expect(e.obscuringCharacter, '●');
  });
}
