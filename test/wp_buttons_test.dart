// containsSemantics is deprecated on current Flutter, but its replacement
// does not exist on 3.22, the package minimum.
// ignore_for_file: deprecated_member_use

import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/wp_buttons.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';
import 'package:wp_pivot_flutter/src/wp_view_pixels.dart';

const accent = Color(0xff3e65ff);

Widget host(
  Widget child, {
  bool reducedMotion = false,
  TextDirection direction = TextDirection.ltr,
  WpPhoneThemeData theme = const WpPhoneThemeData.dark(),
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: Directionality(
        textDirection: direction,
        child: WpPhoneTheme(
          data: theme,
          child: Align(alignment: Alignment.topLeft, child: child),
        ),
      ),
    ),
  );
}

Matrix4 tiltOf(WidgetTester tester, Finder within) {
  return tester
      .widget<Transform>(
        find.descendant(
          of: within,
          matching: find.byKey(const ValueKey('wp-tilt-transform')),
        ),
      )
      .transform;
}

BoxDecoration decorationOf(WidgetTester tester, Key key) =>
    tester.widget<DecoratedBox>(find.byKey(key)).decoration as BoxDecoration;

RichText richOf(WidgetTester tester, String text) => tester.widget<RichText>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    );

Color textColor(WidgetTester tester, String text) =>
    richOf(tester, text).text.style!.color!;

void main() {
  group('SDK geometry', () {
    test('constants are the SDK view pixels x 1.2, layout-rounded', () {
      expect(wpViewPixelScale, 1.2);
      expect(WpButtonGeometry.borderThickness, wpViewPx(2.5));
      expect(WpButtonGeometry.touchOverhang, wpViewPx(9.5));
      expect(
        WpButtonGeometry.contentPadding,
        EdgeInsets.fromLTRB(
          wpViewPx(9.5),
          0,
          wpViewPx(9.5),
          wpViewPx(3.5),
        ),
      );
      expect(WpButtonGeometry.minWidth, wpViewPx(109));
      expect(WpButtonGeometry.minHeight, wpViewPx(57.5));
      expect(WpButtonGeometry.fontSize, wpViewPxExact(18.14));
      expect(
        WpButtonGeometry.hyperlinkPadding,
        EdgeInsets.fromLTRB(0, wpViewPx(3), 0, wpViewPx(4)),
      );
      expect(WpButtonGeometry.hyperlinkFontSize, wpViewPxExact(29.86));
      expect(WpButtonGeometry.checkedDisabledOpacity, .4);
    });

    test('CheckBox and RadioButton: the Silverlight template, unscaled', () {
      expect(
        WpButtonGeometry.largeOverhang,
        const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      );
      expect(WpButtonGeometry.boxSize, 32);
      expect(WpButtonGeometry.glyphSize, const Size(23, 21));
      expect(WpButtonGeometry.indeterminateSize, 16);
      expect(WpButtonGeometry.radioMarkSize, 16);
      expect(WpButtonGeometry.labelGap, 12);
      expect(WpButtonGeometry.checkLabelTop, 1);
      expect(WpButtonGeometry.checkFontSize, 22.667);
    });
  });

  group('WpButton', () {
    testWidgets('a short label takes the SDK minimum size', (tester) async {
      await tester.pumpWidget(
        host(WpButton(onPressed: () {}, child: const Text('ok'))),
      );
      expect(tester.getSize(find.byType(WpButton)), const Size(131, 69));
      final border = tester.getRect(find.byKey(WpButton.borderKey));
      expect(border.top, 11);
      expect(border.height, 69 - 22);
      final deco = decorationOf(tester, WpButton.borderKey);
      expect((deco.border! as Border).top.width, 3);
      expect((deco.border! as Border).top.color, const Color(0xffffffff));
      expect(deco.color, const Color(0x00000000));
    });

    testWidgets('long content grows by the content padding', (tester) async {
      await tester.pumpWidget(
        host(
          WpButton(
            onPressed: () {},
            child: const SizedBox(width: 200, height: 50),
          ),
        ),
      );
      // 200 + 2 x (3 border + 11 padding); 50 + 4 bottom + 6 border + 22.
      expect(tester.getSize(find.byType(WpButton)), const Size(228, 82));
      expect(
        tester.getTopLeft(find.byType(SizedBox).last) -
            tester.getTopLeft(find.byType(WpButton)),
        const Offset(14, 14),
      );
    });

    testWidgets('text is 21.77 px semibold in the foreground', (tester) async {
      await tester.pumpWidget(
        host(WpButton(onPressed: () {}, child: const Text('send'))),
      );
      final style = richOf(tester, 'send').text.style!;
      expect(style.fontSize, closeTo(21.768, 1e-9));
      expect(style.fontWeight, FontWeight.w600);
      expect(style.color, const Color(0xffffffff));
    });

    testWidgets('pressed fills the border with the accent and tilts',
        (tester) async {
      await tester.pumpWidget(
        host(WpButton(onPressed: () {}, child: const Text('send'))),
      );
      final gesture = await tester.startGesture(
        tester.getTopLeft(find.byType(WpButton)) + const Offset(20, 20),
      );
      await tester.pump();
      expect(decorationOf(tester, WpButton.borderKey).color, accent);
      expect(textColor(tester, 'send'), const Color(0xffffffff));
      expect(tiltOf(tester, find.byType(WpButton)), isNot(Matrix4.identity()));

      // Leaving the button ends the pressed state; coming back restores it.
      await gesture.moveTo(const Offset(700, 500));
      await tester.pump();
      expect(
        decorationOf(tester, WpButton.borderKey).color,
        const Color(0x00000000),
      );
      await gesture.moveTo(
        tester.getCenter(find.byType(WpButton)),
      );
      await tester.pump();
      expect(decorationOf(tester, WpButton.borderKey).color, accent);
      await gesture.up();
      await tester.pump();
      expect(
        decorationOf(tester, WpButton.borderKey).color,
        const Color(0x00000000),
      );
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('pressed in the light theme keeps white text over accent',
        (tester) async {
      await tester.pumpWidget(
        host(
          WpButton(onPressed: () {}, child: const Text('send')),
          theme: const WpPhoneThemeData(
            backgroundColor: Color(0xffffffff),
            foregroundColor: Color(0xff000000),
          ),
        ),
      );
      expect(textColor(tester, 'send'), const Color(0xff000000));
      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(WpButton)));
      await tester.pump();
      expect(textColor(tester, 'send'), const Color(0xffffffff));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('tilt can be turned off and is off with reduced motion',
        (tester) async {
      for (final (tilt, reduced) in [(false, false), (true, true)]) {
        await tester.pumpWidget(
          host(
            WpButton(
              onPressed: () {},
              tiltEnabled: tilt,
              child: const Text('x'),
            ),
            reducedMotion: reduced,
          ),
        );
        final gesture = await tester.startGesture(
          tester.getTopLeft(find.byType(WpButton)) + const Offset(10, 20),
        );
        await tester.pump();
        expect(tiltOf(tester, find.byType(WpButton)), Matrix4.identity());
        expect(decorationOf(tester, WpButton.borderKey).color, accent);
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 400));
      }
    });

    testWidgets('tap, Enter and Space activate', (tester) async {
      var count = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        host(
          WpButton(
            onPressed: () => count++,
            focusNode: focus,
            child: const Text('go'),
          ),
        ),
      );
      // A tap in the transparent overhang counts: the Grid is hit-testable.
      await tester.tapAt(
        tester.getTopLeft(find.byType(WpButton)) + const Offset(60, 4),
      );
      expect(count, 1);
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(count, 3);
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('disabled uses PhoneBaseLow and ignores input', (tester) async {
      await tester.pumpWidget(
        host(const WpButton(onPressed: null, child: Text('no'))),
      );
      final deco = decorationOf(tester, WpButton.borderKey);
      expect((deco.border! as Border).top.color, const Color(0x73ffffff));
      expect(textColor(tester, 'no'), const Color(0x73ffffff));
      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(WpButton)));
      await tester.pump();
      expect(
        decorationOf(tester, WpButton.borderKey).color,
        const Color(0x00000000),
      );
      expect(tiltOf(tester, find.byType(WpButton)), Matrix4.identity());
      await gesture.up();
      final semantics = tester.getSemantics(find.byType(WpButton));
      expect(semantics, containsSemantics(isButton: true));
      expect(semantics, containsSemantics(isEnabled: false));
    });

    testWidgets('light disabled uses #40000000', (tester) async {
      await tester.pumpWidget(
        host(
          const WpButton(onPressed: null, child: Text('no')),
          theme: const WpPhoneThemeData(
            backgroundColor: Color(0xffffffff),
            foregroundColor: Color(0xff000000),
          ),
        ),
      );
      expect(textColor(tester, 'no'), const Color(0x40000000));
    });
  });

  group('WpToggleButton', () {
    testWidgets('checked fills with the accent; press changes nothing',
        (tester) async {
      bool? requested;
      await tester.pumpWidget(
        host(
          WpToggleButton(
            value: true,
            onChanged: (v) => requested = v,
            child: const Text('bold'),
          ),
        ),
      );
      expect(tester.getSize(find.byType(WpToggleButton)), const Size(131, 69));
      expect(decorationOf(tester, WpToggleButton.borderKey).color, accent);
      expect(textColor(tester, 'bold'), const Color(0xffffffff));
      final gesture = await tester.startGesture(
          tester.getTopLeft(find.byType(WpToggleButton)) +
              const Offset(10, 20));
      await tester.pump();
      // The SDK template's Pressed and CheckedPressed states are empty.
      expect(decorationOf(tester, WpToggleButton.borderKey).color, accent);
      expect(
        tiltOf(tester, find.byType(WpToggleButton)),
        Matrix4.identity(),
      );
      await gesture.up();
      await tester.pump();
      expect(requested, isFalse);
      final semantics = tester.getSemantics(find.byType(WpToggleButton));
      expect(semantics, containsSemantics(isToggled: true));
    });

    testWidgets('unchecked is a plain button', (tester) async {
      await tester.pumpWidget(
        host(
          WpToggleButton(
            value: false,
            onChanged: (_) {},
            child: const Text('bold'),
          ),
        ),
      );
      expect(
        decorationOf(tester, WpToggleButton.borderKey).color,
        const Color(0x00000000),
      );
      expect(textColor(tester, 'bold'), const Color(0xffffffff));
    });

    testWidgets('checked disabled is the accent box at 0.4 opacity',
        (tester) async {
      await tester.pumpWidget(
        host(
          const WpToggleButton(
            value: true,
            onChanged: null,
            child: Text('bold'),
          ),
        ),
      );
      expect(decorationOf(tester, WpToggleButton.borderKey).color, accent);
      final opacity = tester.widget<Opacity>(
        find.ancestor(
          of: find.byKey(WpToggleButton.borderKey),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, .4);
    });

    testWidgets('unchecked disabled uses PhoneBaseLow', (tester) async {
      await tester.pumpWidget(
        host(
          const WpToggleButton(
            value: false,
            onChanged: null,
            child: Text('bold'),
          ),
        ),
      );
      final deco = decorationOf(tester, WpToggleButton.borderKey);
      expect((deco.border! as Border).top.color, const Color(0x73ffffff));
      expect(textColor(tester, 'bold'), const Color(0x73ffffff));
      expect(find.byType(Opacity), findsNothing);
    });
  });

  group('WpCheckBox', () {
    WpCheckBoxPainter painterOf(WidgetTester tester) =>
        tester.widget<CustomPaint>(find.byKey(WpCheckBox.boxKey)).painter!
            as WpCheckBoxPainter;

    testWidgets('layout: 12,20 overhang, 32 px box, label at 12,1',
        (tester) async {
      await tester.pumpWidget(
        host(
          WpCheckBox(
            value: true,
            onChanged: (_) {},
            label: const Text('Wi-Fi'),
          ),
        ),
      );
      final control = tester.getRect(find.byType(WpCheckBox));
      final box = tester.getRect(find.byKey(WpCheckBox.boxKey));
      final label = tester.getRect(find.text('Wi-Fi'));
      // 20 + max(32 box, 1 + 30.15 text line) + 20.
      expect(control.height, 72);
      expect(box.topLeft - control.topLeft, const Offset(12, 20));
      expect(box.size, const Size.square(32));
      expect(label.left - box.right, 12);
      expect(label.top - box.top, 1);
      // No minimum width: the root Grid is left-aligned, 12 px past the label.
      expect(control.right - label.right, 12);
      final painter = painterOf(tester);
      expect(painter.glyphRect!.size, const Size(23, 21));
      expect(
          painter.borderStrokeRect, const Rect.fromLTRB(1.5, 1.5, 30.5, 30.5));
      expect(painter.glyphRect!.center, painter.boxRect.center);
      expect(painter.borderColor, const Color(0xffffffff));
      expect(painter.fillColor, const Color(0x00000000));
      expect(painter.glyphColor, const Color(0xffffffff));
      final style = richOf(tester, 'Wi-Fi').text.style!;
      expect(style.fontSize, 22.667);
      expect(style.fontWeight, FontWeight.w400);
    });

    testWidgets('no label: the 12 px content margin stays', (tester) async {
      await tester.pumpWidget(host(WpCheckBox(value: true, onChanged: (_) {})));
      // 12 + 32 + 12 (empty ContentContainer margin) + 12, 20 + 32 + 20.
      expect(tester.getSize(find.byType(WpCheckBox)), const Size(68, 72));
      expect(find.byType(WpCheckBoxSquare), findsOneWidget);
    });

    testWidgets('a taller label leaves the box at the top', (tester) async {
      await tester.pumpWidget(
        host(
          WpCheckBox(
            value: true,
            onChanged: (_) {},
            label: const Text('one\ntwo'),
          ),
        ),
      );
      final control = tester.getRect(find.byType(WpCheckBox));
      final box = tester.getRect(find.byKey(WpCheckBox.boxKey));
      final label = tester.getRect(find.text('one\ntwo'));
      expect(box.top - control.top, 20);
      expect(label.top - box.top, 1);
      expect(control.bottom - label.bottom, 20);
    });

    testWidgets('right-to-left puts the box on the right', (tester) async {
      await tester.pumpWidget(
        host(
          WpCheckBox(
            value: false,
            onChanged: (_) {},
            label: const Text('Wi-Fi'),
          ),
          direction: TextDirection.rtl,
        ),
      );
      expect(
        tester.getRect(find.byKey(WpCheckBox.boxKey)).left,
        greaterThan(tester.getRect(find.text('Wi-Fi')).right),
      );
    });

    test('glyph path is the SDK path stretched to its box', () {
      final path =
          WpCheckBoxPainter.glyphPath(const Rect.fromLTWH(0, 0, 23, 21));
      expect(path.getBounds(), const Rect.fromLTWH(0, 0, 23, 21));
      // L124,240 is the bottom of the check: x 124/295 of the width.
      expect(path.contains(const Offset(124 / 295 * 23, 20.5)), isTrue);
      expect(path.contains(const Offset(1, 1)), isFalse);
    });

    testWidgets('pressed fills the box with the accent and tilts',
        (tester) async {
      await tester.pumpWidget(
        host(WpCheckBox(value: true, onChanged: (_) {})),
      );
      final gesture = await tester.startGesture(
        tester.getTopLeft(find.byKey(WpCheckBox.boxKey)) + const Offset(4, 4),
      );
      await tester.pump();
      final painter = painterOf(tester);
      expect(painter.fillColor, accent);
      expect(painter.glyphColor, const Color(0xffffffff));
      expect(painter.borderColor, const Color(0xffffffff));
      expect(
        tiltOf(tester, find.byType(WpCheckBox)),
        isNot(Matrix4.identity()),
      );
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('tristate cycles false, true, null', (tester) async {
      bool? value = false;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => host(
            WpCheckBox(
              value: value,
              tristate: true,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      );
      final seen = <bool?>[];
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byType(WpCheckBox));
        await tester.pump(const Duration(milliseconds: 400));
        seen.add(value);
      }
      expect(seen, <bool?>[true, null, false]);
    });

    testWidgets('two-state toggles and reports semantics', (tester) async {
      bool? requested;
      await tester.pumpWidget(
        host(WpCheckBox(value: true, onChanged: (v) => requested = v)),
      );
      await tester.tap(find.byType(WpCheckBox));
      await tester.pump(const Duration(milliseconds: 400));
      expect(requested, isFalse);
      final semantics = tester.getSemantics(find.byType(WpCheckBox));
      expect(semantics, containsSemantics(isChecked: true));
    });

    testWidgets('indeterminate: a 16 px foreground square, white pressed',
        (tester) async {
      await tester.pumpWidget(
        host(WpCheckBox(value: null, tristate: true, onChanged: (_) {})),
      );
      var painter = painterOf(tester);
      expect(painter.indeterminateRect!.size, const Size.square(16));
      expect(painter.indeterminateRect!.center, painter.boxRect.center);
      expect(painter.indeterminateColor, const Color(0xffffffff));
      expect(painter.glyphRect, isNull);
      final gesture = await tester
          .startGesture(tester.getCenter(find.byKey(WpCheckBox.boxKey)));
      await tester.pump();
      painter = painterOf(tester);
      expect(painter.fillColor, accent);
      expect(painter.indeterminateColor, const Color(0xffffffff));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpWidget(
        host(const WpCheckBox(value: null, tristate: true, onChanged: null)),
      );
      expect(painterOf(tester).indeterminateColor, const Color(0x66ffffff));
    });

    testWidgets('disabled uses the Silverlight PhoneDisabledBrush',
        (tester) async {
      await tester.pumpWidget(
        host(
          const WpCheckBox(value: true, onChanged: null, label: Text('a')),
        ),
      );
      var painter = painterOf(tester);
      expect(painter.borderColor, const Color(0x66ffffff));
      expect(painter.glyphColor, const Color(0x66ffffff));
      expect(textColor(tester, 'a'), const Color(0x66ffffff));
      // Light: #4D000000.
      await tester.pumpWidget(
        host(
          const WpCheckBox(value: true, onChanged: null, label: Text('a')),
          theme: const WpPhoneThemeData(
            backgroundColor: Color(0xffffffff),
            foregroundColor: Color(0xff000000),
          ),
        ),
      );
      painter = painterOf(tester);
      expect(painter.borderColor, const Color(0x4d000000));
      expect(textColor(tester, 'a'), const Color(0x4d000000));
    });
  });

  group('WpRadioButton', () {
    WpRadioButtonPainter painterOf(WidgetTester tester) =>
        tester.widget<CustomPaint>(find.byKey(WpRadioButton.boxKey)).painter!
            as WpRadioButtonPainter;

    testWidgets('layout and selected dot', (tester) async {
      await tester.pumpWidget(
        host(
          WpRadioButton<int>(
            value: 1,
            groupValue: 1,
            onChanged: (_) {},
            label: const Text('one'),
          ),
        ),
      );
      final control = tester.getRect(find.byType(WpRadioButton<int>));
      final ring = tester.getRect(find.byKey(WpRadioButton.boxKey));
      final label = tester.getRect(find.text('one'));
      expect(control.height, 72);
      expect(ring.topLeft - control.topLeft, const Offset(12, 20));
      expect(ring.size, const Size.square(32));
      expect(label.left - ring.right, 12);
      // Ring and label are centred on the row.
      expect(label.center.dy, ring.center.dy);
      expect(control.right - label.right, 12);
      expect(richOf(tester, 'one').text.style!.fontSize, 22.667);
      final painter = painterOf(tester);
      expect(painter.markRect!.size, const Size.square(16));
      expect(painter.markRect!.center, painter.ringRect.center);
      expect(painter.ringColor, const Color(0xffffffff));
      expect(painter.fillColor, const Color(0x00000000));
    });

    testWidgets('tap selects; the selected one does not clear', (tester) async {
      final calls = <int>[];
      await tester.pumpWidget(
        host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              WpRadioButton<int>(
                value: 1,
                groupValue: 1,
                onChanged: calls.add,
                label: const Text('one'),
              ),
              WpRadioButton<int>(
                value: 2,
                groupValue: 1,
                onChanged: calls.add,
                label: const Text('two'),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('one'));
      await tester.tap(find.text('two'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, [2]);
      final semantics =
          tester.getSemantics(find.byType(WpRadioButton<int>).first);
      expect(semantics, containsSemantics(isChecked: true));
      expect(semantics, containsSemantics(isInMutuallyExclusiveGroup: true));
    });

    testWidgets('pressed fills the ring with the accent', (tester) async {
      await tester.pumpWidget(
        host(
          WpRadioButton<int>(value: 1, groupValue: 1, onChanged: (_) {}),
        ),
      );
      final gesture = await tester
          .startGesture(tester.getCenter(find.byKey(WpRadioButton.boxKey)));
      await tester.pump();
      expect(painterOf(tester).fillColor, accent);
      expect(painterOf(tester).markColor, const Color(0xffffffff));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('disabled uses the Silverlight PhoneDisabledBrush',
        (tester) async {
      await tester.pumpWidget(
        host(
          const WpRadioButton<int>(value: 1, groupValue: 1, onChanged: null),
        ),
      );
      expect(painterOf(tester).ringColor, const Color(0x66ffffff));
      expect(painterOf(tester).markColor, const Color(0x66ffffff));
    });
  });

  group('WpHyperlinkButton', () {
    testWidgets('35.83 px SemiLight, no underline, padded 4/5', (tester) async {
      await tester.pumpWidget(
        host(WpHyperlinkButton(onPressed: () {}, child: const Text('more'))),
      );
      final style = richOf(tester, 'more').text.style!;
      expect(style.fontSize, closeTo(35.832, 1e-9));
      expect(style.fontWeight, FontWeight.w300);
      expect(style.decoration, TextDecoration.none);
      expect(style.color, const Color(0xffffffff));
      final control = tester.getRect(find.byType(WpHyperlinkButton));
      final content = tester.getRect(find.byKey(WpHyperlinkButton.contentKey));
      expect(content.top - control.top, 4);
      expect(control.bottom - content.bottom, 5);
      expect(content.left, control.left);
    });

    testWidgets('pressed tilts the text and keeps its colour', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          WpHyperlinkButton(
            onPressed: () => taps++,
            child: const Text('more'),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getTopLeft(find.text('more')) + const Offset(3, 3),
      );
      await tester.pump();
      expect(textColor(tester, 'more'), const Color(0xffffffff));
      expect(
        tiltOf(tester, find.byType(WpHyperlinkButton)),
        isNot(Matrix4.identity()),
      );
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
      expect(taps, 1);
      final semantics = tester.getSemantics(find.byType(WpHyperlinkButton));
      expect(semantics, containsSemantics(isLink: true));
    });

    testWidgets('disabled is PhoneDisabledColor (#66)', (tester) async {
      await tester.pumpWidget(
        host(const WpHyperlinkButton(onPressed: null, child: Text('more'))),
      );
      expect(textColor(tester, 'more'), const Color(0x66ffffff));
    });
  });

  group('screen reader tap', () {
    // A screen reader activates a control through the semantics tap action
    // of the control's own node, not through the gesture.
    Future<void> semanticTap(WidgetTester tester, Finder finder) async {
      final node = tester.getSemantics(finder);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await tester.pump();
    }

    void expectNoTap(WidgetTester tester, Finder finder) {
      final data = tester.getSemantics(finder).getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isFalse);
    }

    testWidgets('WpButton', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        host(WpButton(onPressed: () => taps++, child: const Text('ok'))),
      );
      await semanticTap(tester, find.byType(WpButton));
      expect(taps, 1);
      await tester.pumpWidget(
        host(const WpButton(onPressed: null, child: Text('ok'))),
      );
      expectNoTap(tester, find.byType(WpButton));
      handle.dispose();
    });

    testWidgets('WpToggleButton', (tester) async {
      final handle = tester.ensureSemantics();
      bool? requested;
      await tester.pumpWidget(
        host(
          WpToggleButton(
            value: false,
            onChanged: (v) => requested = v,
            child: const Text('mute'),
          ),
        ),
      );
      await semanticTap(tester, find.byType(WpToggleButton));
      expect(requested, isTrue);
      await tester.pumpWidget(
        host(
          const WpToggleButton(
            value: false,
            onChanged: null,
            child: Text('mute'),
          ),
        ),
      );
      expectNoTap(tester, find.byType(WpToggleButton));
      handle.dispose();
    });

    testWidgets('WpCheckBox', (tester) async {
      final handle = tester.ensureSemantics();
      bool? requested = true;
      await tester.pumpWidget(
        host(WpCheckBox(value: false, onChanged: (v) => requested = v)),
      );
      await semanticTap(tester, find.byType(WpCheckBox));
      expect(requested, isTrue);
      await tester.pumpWidget(
        host(const WpCheckBox(value: false, onChanged: null)),
      );
      expectNoTap(tester, find.byType(WpCheckBox));
      handle.dispose();
    });

    testWidgets('WpRadioButton', (tester) async {
      final handle = tester.ensureSemantics();
      int? requested;
      await tester.pumpWidget(
        host(
          WpRadioButton<int>(
            value: 2,
            groupValue: 1,
            onChanged: (v) => requested = v,
            label: const Text('two'),
          ),
        ),
      );
      await semanticTap(tester, find.byType(WpRadioButton<int>));
      expect(requested, 2);
      await tester.pumpWidget(
        host(
          const WpRadioButton<int>(
            value: 2,
            groupValue: 1,
            onChanged: null,
            label: Text('two'),
          ),
        ),
      );
      expectNoTap(tester, find.byType(WpRadioButton<int>));
      handle.dispose();
    });

    testWidgets('WpHyperlinkButton', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        host(
          WpHyperlinkButton(onPressed: () => taps++, child: const Text('more')),
        ),
      );
      await semanticTap(tester, find.byType(WpHyperlinkButton));
      expect(taps, 1);
      await tester.pumpWidget(
        host(const WpHyperlinkButton(onPressed: null, child: Text('more'))),
      );
      expectNoTap(tester, find.byType(WpHyperlinkButton));
      handle.dispose();
    });
  });
}
