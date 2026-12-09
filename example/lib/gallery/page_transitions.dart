import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

import '../component_gallery_shell.dart';

/// Gallery page for [WpPageRoute] and its [WpPageTransition]s.
///
/// The demo has its own navigator so that both pages are [WpPageRoute]s and
/// the page being left plays its "out" too.
Widget buildPageTransitionsDemo() => const _PageTransitionsDemo();

class _PageTransitionsDemo extends StatelessWidget {
  const _PageTransitionsDemo();

  @override
  Widget build(BuildContext context) {
    return Navigator(
      onGenerateRoute: (settings) => WpPageRoute<void>(
        settings: settings,
        builder: (_) => const _Index(),
      ),
    );
  }
}

final _families = <String, WpPageTransition>{
  'turnstile': WpPageTransition.turnstile,
  'turnstile feather': WpPageTransition.turnstileFeather,
  'swivel': WpPageTransition.swivel,
  'slide up': WpPageTransition.slide(WpSlideDirection.up),
  'slide left': WpPageTransition.slide(WpSlideDirection.left),
  'rotate': WpPageTransition.rotate,
  'roll': WpPageTransition.roll,
  'continuum': WpPageTransition.continuum,
};

TextStyle _rowStyle(WpPhoneThemeData theme) => TextStyle(
      fontFamily: theme.fontFamily,
      fontSize: 32,
      fontWeight: FontWeight.w300,
      color: theme.foregroundColor,
    );

Widget _row(BuildContext context, String label, VoidCallback onTap) {
  return WpTiltEffect(
    child: Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(label, style: _rowStyle(WpPhoneTheme.of(context))),
        ),
      ),
    ),
  );
}

class _Index extends StatelessWidget {
  const _Index();

  @override
  Widget build(BuildContext context) {
    final names = _families.keys.toList();
    return WpPhonePage(
      applicationTitle: 'components',
      pageTitle: 'page transitions',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        children: [
          for (var i = 0; i < names.length; i++)
            WpTurnstileFeatherElement(
              order: i,
              maxOrder: names.length - 1,
              child: names[i] == 'continuum'
                  ? WpContinuumElement(
                      role: WpContinuumRole.exit,
                      child: _row(context, names[i], () => _open(context, i)),
                    )
                  : _row(context, names[i], () => _open(context, i)),
            ),
        ],
      ),
    );
  }

  void _open(BuildContext context, int index) {
    final name = _families.keys.elementAt(index);
    final transition = _families[name]!;
    Navigator.of(context).push(WpPageRoute<void>(
      transition: transition,
      builder: (_) => _Detail(name: name),
    ));
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final noteStyle = TextStyle(
      fontFamily: theme.fontFamily,
      fontSize: 22,
      color: theme.foregroundColor.withAlpha(0x99),
    );
    return WpPhonePage(
      applicationTitle: 'page transitions',
      pageTitle: name,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        children: [
          WpContinuumElement(
            role: WpContinuumRole.entrance,
            child: Text(
              'Arrived with the $name transition. The page below played '
              'its "out" first.',
              style: noteStyle,
            ),
          ),
          const SizedBox(height: 24),
          for (var i = 0; i < 3; i++)
            WpTurnstileFeatherElement(
              order: i,
              maxOrder: 3,
              child: _row(context, 'item ${i + 1}', () {}),
            ),
          WpTurnstileFeatherElement(
            order: 3,
            maxOrder: 3,
            child: _row(context, 'back', () => Navigator.of(context).pop()),
          ),
        ],
      ),
    );
  }
}
