import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';

// Sources, in the order they decide a value:
// - SDK: the WP8.1 Silverlight `TextBox` and `PasswordBox` templates
//   (Microsoft SDKs/Windows Phone/v8.1/Design/System.Windows.xaml, identical
//   to v8.0 for both) and `ThemeResources.xaml` (dark, and Light/ for the
//   light theme). Values are 480-wide pixels, as for WpSlider and
//   WpProgressBar. The Windows Runtime (8.1 XAML) templates are in view
//   pixels and are drawn differently; they are not used.
// - TK: Windows Phone Toolkit `PhoneTextBox` (PhoneTextBox.cs,
//   Themes/Generic.xaml; WP8 build 4.2013.8.16), Copyright (c) Microsoft
//   Corporation, distributed under the Microsoft Public License (MS-PL). See
//   licenses/MS-PL.txt in the package source distribution. Hint, length
//   indicator and action icon; values marked "from the Toolkit" until a
//   capture confirms them.
// - Provisional: not in either source.

/// Geometry of [WpTextBox] and [WpPasswordBox], in 480-unit pixels.
abstract final class WpTextBoxGeometry {
  /// SDK `PhoneTouchTargetOverhang`: the border sits 12 pixels inside the
  /// control on every side.
  static const overhang = 12.0;

  /// SDK `PhoneBorderThickness`.
  static const border = 3.0;

  /// SDK `Padding` (2) plus `PhoneTextBoxInnerMargin` (1,2): text inset
  /// inside the border of a [WpTextBox].
  static const textInset = EdgeInsets.fromLTRB(3, 4, 3, 4);

  /// SDK `Padding` (2) plus `PhonePasswordBoxInnerMargin` (3,2).
  static const passwordInset = EdgeInsets.fromLTRB(5, 4, 5, 4);

  /// SDK `PhoneFontSizeMediumLarge`, `PhoneFontFamilyNormal`.
  static const fontSize = 25.333;

  /// A Segoe WP line is 1.33 x the font size (33.69), which Silverlight's
  /// layout rounding makes 34: 12 + 3 + 4 + 34 + 4 + 3 + 12 = 72, the
  /// height of a WP8 text box.
  static const lineHeight = 34.0;

  /// Height of a single-line box.
  static const height = 72.0;

  /// TK `HintContent` margin 3,0,3,0 inside the border, centred vertically.
  static const hintInset = 3.0;

  /// Header: the Toolkit sample's `TextBlock` above a `PhoneTextBox`
  /// (`PhoneFontSizeNormal`, `PhoneSubtleBrush`, margin 12,0,0,0), one
  /// 26.6-pixel line rounded to 27. Provisional: the Silverlight `TextBox`
  /// has no header of its own.
  static const headerFontSize = 20.0;
  static const headerStart = 12.0;

  /// A 20-pixel Segoe WP line (26.6) after layout rounding: the header's
  /// and the length indicator's height.
  static const smallLineHeight = 27.0;

  /// TK `ActionIconBorder`: 84 x 72 at the control's bottom end, with a
  /// 26 x 26 image centred in it.
  static const actionIconWidth = 84.0;
  static const actionIconHeight = 72.0;
  static const actionIconSize = 26.0;

  /// TK: with an action icon, `HintBorder.Padding` gains 48 at the end.
  static const actionIconTextPadding = 48.0;

  /// TK `LengthIndicator`: `PhoneFontSizeNormal`, `PhoneMargin` (12) from
  /// the root grid's end and bottom edges.
  static const lengthIndicatorFontSize = 20.0;
  static const lengthIndicatorMargin = 12.0;

  /// TK `LengthIndicatorVisible`: the root grid gains a 27-pixel bottom
  /// margin, and the indicator slides 32 pixels down out of the box.
  static const lengthIndicatorReserve = 27.0;
  static const lengthIndicatorTravel = 32.0;

  /// TK `LengthIndicatorVisible`: `Opacity` 0.6.
  static const lengthIndicatorOpacity = 0.6;

  /// Provisional: Silverlight's caret width.
  static const caretWidth = 2.0;
}

/// Motion of [WpTextBox].
abstract final class WpTextBoxMotion {
  /// TK `LengthIndicatorStates`: the indicator's `TranslateTransform.Y`
  /// moves to 32 (shown) or 0 (hidden) over 0.35 s. On hiding it stays at
  /// 0.6 opacity until the end, then collapses; the 27-pixel reserve goes
  /// at once.
  static const lengthIndicator = Duration(milliseconds: 350);

  /// TK: `ExponentialEase Exponent="6"` (Silverlight's default `EaseOut`).
  static const Curve lengthIndicatorCurve = SilverlightEasing.exponential(
    exponent: 6,
  );
}

/// Theme colours of the SDK text box, from `ThemeResources.xaml`.
@immutable
class WpTextBoxColors {
  const WpTextBoxColors._({
    required this.background,
    required this.focusedBackground,
    required this.foreground,
    required this.readOnlyForeground,
    required this.disabled,
    required this.subtle,
    required this.contrast,
  });

  /// Dark theme (`v8.1/Design/ThemeResources.xaml`).
  static const dark = WpTextBoxColors._(
    background: Color(0xbfffffff), // PhoneTextBoxColor
    focusedBackground: Color(0xffffffff), // PhoneTextBoxEditBackgroundColor
    foreground: Color(0xff000000), // PhoneTextBoxForegroundColor
    readOnlyForeground: Color(0x77000000), // PhoneTextBoxReadOnlyColor
    disabled: Color(0x66ffffff), // PhoneDisabledColor
    subtle: Color(0x99ffffff), // PhoneSubtleColor
    contrast: Color(0xffffffff), // PhoneContrastBackgroundColor
  );

  /// Light theme (`v8.1/Design/Light/ThemeResources.xaml`).
  static const light = WpTextBoxColors._(
    background: Color(0x26000000),
    focusedBackground: Color(0x00000000),
    foreground: Color(0xde000000),
    readOnlyForeground: Color(0x2e000000),
    disabled: Color(0x4d000000),
    subtle: Color(0x66000000),
    contrast: Color(0xde000000),
  );

  /// `PhoneTextBoxBrush`: the box's fill and border at rest.
  final Color background;

  /// `PhoneTextBoxEditBackgroundBrush`: the fill while focused (the border
  /// is the accent colour, `PhoneTextBoxEditBorderBrush`).
  final Color focusedBackground;

  /// `PhoneTextBoxForegroundBrush`: the text.
  final Color foreground;

  /// `PhoneTextBoxReadOnlyBrush`: read-only text, and the Toolkit's hint.
  final Color readOnlyForeground;

  /// `PhoneDisabledBrush`: border and text when disabled.
  final Color disabled;

  /// `PhoneSubtleBrush`: the header.
  final Color subtle;

  /// `PhoneContrastBackgroundBrush`: the length indicator.
  final Color contrast;

  /// The palette for [theme]: light when its background is light.
  static WpTextBoxColors of(WpPhoneThemeData theme) =>
      theme.backgroundColor.computeLuminance() > 0.5 ? light : dark;
}

/// A Windows Phone single-line text box.
///
/// Draws the WP8.1 SDK `TextBox`: a 72-pixel control whose 3-pixel border
/// sits 12 pixels inside it, filled in `PhoneTextBoxBrush` (75% white in the
/// dark theme) with black 25.333-pixel text. While focused the fill turns
/// solid and the border takes the accent colour; disabled, the fill goes
/// and border and text are `PhoneDisabledBrush`; read only, the text is
/// dimmed. State changes are immediate, as in the template.
///
/// From the Toolkit's `PhoneTextBox`:
/// - [hint]: shown while the text is empty, hidden when the box gains focus
///   and shown again if the text is cleared;
/// - a length indicator ([lengthIndicatorVisible]): "count/max" that slides
///   out below the box once the text reaches [lengthIndicatorThreshold];
/// - an [actionIcon] in an 84 x 72 target at the end of the box. Tapping it
///   calls [onActionIconTap] without focusing the box.
///
/// [header] is drawn as the Toolkit sample does it: a subtle 20-pixel line
/// 12 pixels in, above the control.
///
/// Not implemented: multi-line text and the Toolkit's growth around a
/// wrapped action icon, the selected text's foreground (the selection is
/// the accent colour), and selection handles.
class WpTextBox extends StatefulWidget {
  const WpTextBox({
    super.key,
    this.controller,
    this.focusNode,
    this.header,
    this.hint,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.maxLength,
    this.lengthIndicatorVisible = false,
    this.lengthIndicatorThreshold = 0,
    this.displayedMaxLength,
    this.actionIcon,
    this.onActionIconTap,
    this.actionIconSemanticLabel,
    this.hidesActionIconWhenEmpty = false,
    this.accentColor,
  })  : assert(lengthIndicatorThreshold >= 0),
        assert(maxLength == null || maxLength > 0),
        assert(
          displayedMaxLength == null ||
              maxLength == null ||
              displayedMaxLength <= maxLength,
          'TK: the displayed maximum length cannot be greater than maxLength',
        );

  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// A subtle line above the box.
  final String? header;

  /// TK `Hint`: shown in the empty box until it is focused.
  final String? hint;

  final bool enabled;
  final bool readOnly;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;

  /// The most characters the box accepts (`TextBox.MaxLength`); null for no
  /// limit.
  final int? maxLength;

  /// TK `LengthIndicatorVisible`.
  final bool lengthIndicatorVisible;

  /// TK `LengthIndicatorThreshold`: the indicator shows once the text has at
  /// least this many characters.
  final int lengthIndicatorThreshold;

  /// TK `DisplayedMaxLength`: the maximum the indicator shows, if different
  /// from [maxLength] (it does not limit the text).
  final int? displayedMaxLength;

  /// TK `ActionIcon`, drawn in a 26 x 26 box.
  final Widget? actionIcon;
  final VoidCallback? onActionIconTap;
  final String? actionIconSemanticLabel;

  /// TK `HidesActionItemWhenEmpty`.
  final bool hidesActionIconWhenEmpty;

  /// The focused border and the selection. Defaults to the theme's accent.
  final Color? accentColor;

  @visibleForTesting
  static const boxKey = ValueKey<String>('wp-text-box-box');
  @visibleForTesting
  static const headerKey = ValueKey<String>('wp-text-box-header');
  @visibleForTesting
  static const hintKey = ValueKey<String>('wp-text-box-hint');
  @visibleForTesting
  static const lengthIndicatorKey = ValueKey<String>(
    'wp-text-box-length-indicator',
  );
  @visibleForTesting
  static const actionIconKey = ValueKey<String>('wp-text-box-action-icon');

  @override
  State<WpTextBox> createState() => _WpTextBoxState();
}

/// A Windows Phone password box.
///
/// Draws the WP8.1 SDK `PasswordBox`: the [WpTextBox] chrome and states,
/// with the text 2 pixels further in (`PhonePasswordBoxInnerMargin` 3,2)
/// and each character shown as [obscuringCharacter] (`PasswordChar`, a
/// black circle). [hint] is drawn as [WpTextBox] draws it (the Silverlight
/// `PasswordBox` has no hint of its own).
///
/// Not implemented: the Windows Runtime template's "show password" check
/// box.
class WpPasswordBox extends StatefulWidget {
  const WpPasswordBox({
    super.key,
    this.controller,
    this.focusNode,
    this.header,
    this.hint,
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.maxLength,
    this.obscuringCharacter = '●',
    this.accentColor,
  }) : assert(maxLength == null || maxLength > 0);

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? header;
  final String? hint;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final int? maxLength;

  /// SDK `PasswordChar`: U+25CF.
  final String obscuringCharacter;
  final Color? accentColor;

  @override
  State<WpPasswordBox> createState() => _WpPasswordBoxState();
}

class _WpPasswordBoxState extends State<WpPasswordBox> {
  @override
  Widget build(BuildContext context) => WpTextFieldCore(
        controller: widget.controller,
        focusNode: widget.focusNode,
        header: widget.header,
        hint: widget.hint,
        enabled: widget.enabled,
        readOnly: false,
        autofocus: widget.autofocus,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        keyboardType: TextInputType.visiblePassword,
        textInputAction: widget.textInputAction,
        maxLength: widget.maxLength,
        obscuringCharacter: widget.obscuringCharacter,
        accentColor: widget.accentColor,
      );
}

class _WpTextBoxState extends State<WpTextBox> {
  @override
  Widget build(BuildContext context) => WpTextFieldCore(
        controller: widget.controller,
        focusNode: widget.focusNode,
        header: widget.header,
        hint: widget.hint,
        enabled: widget.enabled,
        readOnly: widget.readOnly,
        autofocus: widget.autofocus,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        maxLength: widget.maxLength,
        lengthIndicatorVisible: widget.lengthIndicatorVisible,
        lengthIndicatorThreshold: widget.lengthIndicatorThreshold,
        displayedMaxLength: widget.displayedMaxLength,
        actionIcon: widget.actionIcon,
        onActionIconTap: widget.onActionIconTap,
        actionIconSemanticLabel: widget.actionIconSemanticLabel,
        hidesActionIconWhenEmpty: widget.hidesActionIconWhenEmpty,
        accentColor: widget.accentColor,
      );
}

/// The text field behind [WpTextBox], [WpPasswordBox] and
/// `WpAutoSuggestBox`. Not exported.
class WpTextFieldCore extends StatefulWidget {
  const WpTextFieldCore({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.header,
    required this.hint,
    required this.enabled,
    required this.readOnly,
    required this.autofocus,
    required this.onChanged,
    required this.onSubmitted,
    required this.keyboardType,
    required this.textInputAction,
    required this.maxLength,
    required this.accentColor,
    this.lengthIndicatorVisible = false,
    this.lengthIndicatorThreshold = 0,
    this.displayedMaxLength,
    this.actionIcon,
    this.onActionIconTap,
    this.actionIconSemanticLabel,
    this.hidesActionIconWhenEmpty = false,
    this.obscuringCharacter,
    this.textInset,
    this.regionKey,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? header;
  final String? hint;
  final bool enabled;
  final bool readOnly;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final int? maxLength;
  final Color? accentColor;
  final bool lengthIndicatorVisible;
  final int lengthIndicatorThreshold;
  final int? displayedMaxLength;
  final Widget? actionIcon;
  final VoidCallback? onActionIconTap;
  final String? actionIconSemanticLabel;
  final bool hidesActionIconWhenEmpty;

  /// Non-null for a password box.
  final String? obscuringCharacter;

  /// Replaces the template's padding plus inner margin inside the border.
  final EdgeInsets? textInset;

  /// Put on the control below the header (the 72-pixel box with its
  /// overhang), for widgets that place things against it.
  final Key? regionKey;

  @override
  State<WpTextFieldCore> createState() => WpTextFieldCoreState();
}

class WpTextFieldCoreState extends State<WpTextFieldCore>
    with SingleTickerProviderStateMixin
    implements TextSelectionGestureDetectorBuilderDelegate {
  TextEditingController? _ownController;
  FocusNode? _ownFocusNode;
  late final TextSelectionGestureDetectorBuilder _gestures =
      TextSelectionGestureDetectorBuilder(delegate: this);
  late final AnimationController _indicator = AnimationController(
    vsync: this,
    duration: WpTextBoxMotion.lengthIndicator,
  );

  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => widget.obscuringCharacter == null;

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());
  FocusNode get _focusNode =>
      widget.focusNode ??
      (_ownFocusNode ??= FocusNode(debugLabel: 'WpTextBox'));

  // TK `UpdateHintVisibility` / `OnGotFocus`: the hint hides when the box
  // gains focus, and follows the text (empty: shown) on every text change
  // and when focus is lost, so clearing a focused box shows it again.
  late bool _hintShown;
  String _lastText = '';

  // The length indicator's translation runs from [_indicatorFrom] to
  // [_indicatorTo]; [_indicatorShown] is the state last entered.
  bool _indicatorShown = false;
  double _indicatorFrom = 0;
  double _indicatorTo = 0;

  double get _indicatorY =>
      _indicatorFrom +
      (_indicatorTo - _indicatorFrom) *
          WpTextBoxMotion.lengthIndicatorCurve.transform(_indicator.value);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_textChanged);
    _focusNode.addListener(_focusChanged);
    _lastText = _controller.text;
    _hintShown = _controller.text.isEmpty;
    _indicatorShown = _indicatorWanted;
    _indicatorFrom = _indicatorTo =
        _indicatorShown ? WpTextBoxGeometry.lengthIndicatorTravel : 0;
    _indicator.value = 1;
  }

  @override
  void didUpdateWidget(covariant WpTextFieldCore oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _ownController)?.removeListener(_textChanged);
      if (widget.controller != null) {
        _ownController?.dispose();
        _ownController = null;
      }
      _controller.addListener(_textChanged);
      _textChanged();
    }
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocusNode)?.removeListener(_focusChanged);
      if (widget.focusNode != null) {
        _ownFocusNode?.dispose();
        _ownFocusNode = null;
      }
      _focusNode.addListener(_focusChanged);
    }
    if (!widget.enabled && _focusNode.hasFocus) _focusNode.unfocus();
    _updateIndicator();
  }

  @override
  void dispose() {
    _controller.removeListener(_textChanged);
    _focusNode.removeListener(_focusChanged);
    _ownController?.dispose();
    _ownFocusNode?.dispose();
    _indicator.dispose();
    super.dispose();
  }

  bool get _indicatorWanted =>
      widget.obscuringCharacter == null &&
      widget.lengthIndicatorVisible &&
      _controller.text.length >= widget.lengthIndicatorThreshold;

  void _textChanged() {
    final text = _controller.text;
    if (text == _lastText) return; // a selection change
    _lastText = text;
    setState(() => _hintShown = text.isEmpty);
    _updateIndicator();
  }

  void _focusChanged() {
    setState(() {
      _hintShown = !_focusNode.hasFocus && _controller.text.isEmpty;
    });
  }

  void _updateIndicator() {
    final wanted = _indicatorWanted;
    if (wanted == _indicatorShown) return;
    _indicatorShown = wanted;
    // Silverlight animates `To` from wherever the transform is now, over
    // the animation's full duration.
    _indicatorFrom = _indicatorY;
    _indicatorTo = wanted ? WpTextBoxGeometry.lengthIndicatorTravel : 0;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _indicator.value = 1;
    } else {
      _indicator.forward(from: 0);
    }
    if (mounted) setState(() {});
  }

  bool get _actionIconShown =>
      widget.obscuringCharacter == null &&
      widget.actionIcon != null &&
      !(widget.hidesActionIconWhenEmpty && _controller.text.isEmpty);

  String get _indicatorText {
    // TK: DisplayedMaxLength when above 0, else MaxLength (0: no limit).
    final displayed = widget.displayedMaxLength ?? 0;
    final max = displayed > 0 ? displayed : widget.maxLength ?? 0;
    return '${_controller.text.length}/$max';
  }

  TextStyle _style(WpPhoneThemeData theme, double size, Color color) =>
      TextStyle(
        fontFamily: theme.fontFamily,
        fontSize: size,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.33,
        leadingDistribution: TextLeadingDistribution.even,
        letterSpacing: 0,
        wordSpacing: 0,
      );

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final colors = WpTextBoxColors.of(theme);
    final accent = widget.accentColor ?? theme.accentColor;
    final focused = _focusNode.hasFocus && widget.enabled;
    final password = widget.obscuringCharacter != null;

    // SDK states: Disabled (fill transparent, border and text disabled),
    // ReadOnly (fill and border PhoneTextBoxBrush, text dimmed; its own
    // border, so focus shows nothing), Focused (edit fill, accent border).
    final Color fill;
    final Color stroke;
    final Color textColor;
    if (!widget.enabled) {
      fill = const Color(0x00000000);
      stroke = colors.disabled;
      textColor = colors.disabled;
    } else if (widget.readOnly) {
      fill = colors.background;
      stroke = colors.background;
      textColor = colors.readOnlyForeground;
    } else if (focused) {
      fill = colors.focusedBackground;
      stroke = accent;
      textColor = colors.foreground;
    } else {
      fill = colors.background;
      stroke = colors.background;
      textColor = colors.foreground;
    }

    final inset = widget.textInset ??
        (password
            ? WpTextBoxGeometry.passwordInset
            : WpTextBoxGeometry.textInset);
    final endPad =
        _actionIconShown ? WpTextBoxGeometry.actionIconTextPadding : 0.0;
    final textStyle = _style(theme, WpTextBoxGeometry.fontSize, textColor);

    Widget editable = EditableText(
      key: editableTextKey,
      controller: _controller,
      focusNode: _focusNode,
      readOnly: widget.readOnly || !widget.enabled,
      autofocus: widget.autofocus,
      obscureText: password,
      obscuringCharacter: widget.obscuringCharacter ?? '•',
      autocorrect: !password,
      enableSuggestions: !password,
      style: textStyle,
      strutStyle: StrutStyle.fromTextStyle(textStyle, forceStrutHeight: true),
      cursorColor: textColor,
      backgroundCursorColor: colors.disabled,
      cursorWidth: WpTextBoxGeometry.caretWidth,
      selectionColor: accent,
      keyboardType: widget.keyboardType ?? TextInputType.text,
      textInputAction: widget.textInputAction,
      inputFormatters: <TextInputFormatter>[
        if (widget.maxLength != null)
          LengthLimitingTextInputFormatter(widget.maxLength),
      ],
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      rendererIgnoresPointer: true,
      enableInteractiveSelection: selectionEnabled,
      maxLines: 1,
    );
    editable = _gestures.buildGestureDetector(
      behavior: HitTestBehavior.translucent,
      child: editable,
    );

    final hintVisible = _hintShown &&
        widget.enabled &&
        widget.hint != null &&
        widget.hint!.isNotEmpty;

    // The bordered box (SDK `MainBorder`/`EnabledBorder`, TK `HintBorder`).
    final box = Padding(
      padding: const EdgeInsets.all(WpTextBoxGeometry.overhang),
      child: DecoratedBox(
        key: WpTextBox.boxKey,
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(color: stroke, width: WpTextBoxGeometry.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(WpTextBoxGeometry.border),
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: endPad),
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: <Widget>[
                if (hintVisible)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: WpTextBoxGeometry.hintInset,
                      end: WpTextBoxGeometry.hintInset,
                    ),
                    child: ExcludeSemantics(
                      child: SizedBox(
                        height: WpTextBoxGeometry.lineHeight,
                        child: Text(
                          widget.hint!,
                          key: WpTextBox.hintKey,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          // TK: the hint inherits the box's Foreground, which
                          // PhoneTextBox sets to PhoneTextBoxReadOnlyBrush
                          // while the text is empty.
                          style: _style(
                            theme,
                            WpTextBoxGeometry.fontSize,
                            colors.readOnlyForeground,
                          ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: inset,
                  child: SizedBox(
                    height: WpTextBoxGeometry.lineHeight,
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: editable,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Widget control = AnimatedBuilder(
      animation: _indicator,
      builder: (context, child) {
        final running = _indicator.isAnimating;
        // TK LengthIndicatorHidden keeps the 0.6 opacity until 0.35 s, then
        // collapses the indicator.
        final indicatorPainted = _indicatorShown || running;
        return Padding(
          padding: EdgeInsets.only(
            bottom:
                _indicatorShown ? WpTextBoxGeometry.lengthIndicatorReserve : 0,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              if (indicatorPainted)
                PositionedDirectional(
                  end: WpTextBoxGeometry.lengthIndicatorMargin,
                  bottom: WpTextBoxGeometry.lengthIndicatorMargin,
                  child: Transform.translate(
                    offset: Offset(0, _indicatorY),
                    child: Opacity(
                      opacity: WpTextBoxGeometry.lengthIndicatorOpacity,
                      child: SizedBox(
                        height: WpTextBoxGeometry.smallLineHeight,
                        child: Text(
                          _indicatorText,
                          key: WpTextBox.lengthIndicatorKey,
                          textAlign: TextAlign.end,
                          style: _style(
                            theme,
                            WpTextBoxGeometry.lengthIndicatorFontSize,
                            colors.contrast,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              child!,
              if (_actionIconShown)
                PositionedDirectional(
                  end: 0,
                  bottom: 0,
                  width: WpTextBoxGeometry.actionIconWidth,
                  height: WpTextBoxGeometry.actionIconHeight,
                  child: Semantics(
                    button: true,
                    enabled: widget.onActionIconTap != null,
                    label: widget.actionIconSemanticLabel,
                    onTap: widget.onActionIconTap,
                    child: GestureDetector(
                      key: WpTextBox.actionIconKey,
                      behavior: HitTestBehavior.opaque,
                      // TK: the icon raises ActionIconTapped and keeps the
                      // box from taking focus.
                      onTap: widget.onActionIconTap,
                      child: Center(
                        child: SizedBox.square(
                          dimension: WpTextBoxGeometry.actionIconSize,
                          child: widget.actionIcon,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
      // The text field's node carries the header and hint.
      child: MergeSemantics(
        child: Semantics(label: widget.header, hint: widget.hint, child: box),
      ),
    );

    control = KeyedSubtree(key: widget.regionKey, child: control);

    // SDK: the template's root Grid has a transparent background, so a tap
    // anywhere on the control (overhang included) focuses it. The text's own
    // gestures and the action icon win inside their areas.
    // Inside the text field's tap region, so a press on the overhang is not
    // a tap outside the field (which unfocuses it on desktop and web).
    control = TextFieldTapRegion(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled
            ? () {
                _focusNode.requestFocus();
                editableTextKey.currentState?.requestKeyboard();
              }
            : null,
        child: control,
      ),
    );

    // Disabled: no input and no focus.
    control = ExcludeFocus(
      excluding: !widget.enabled,
      child: IgnorePointer(ignoring: !widget.enabled, child: control),
    );

    final header = widget.header;
    if (header == null) return control;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: WpTextBoxGeometry.headerStart,
          ),
          child: ExcludeSemantics(
            child: SizedBox(
              height: WpTextBoxGeometry.smallLineHeight,
              child: Text(
                header,
                key: WpTextBox.headerKey,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _style(
                  theme,
                  WpTextBoxGeometry.headerFontSize,
                  widget.enabled ? colors.subtle : colors.disabled,
                ),
              ),
            ),
          ),
        ),
        control,
      ],
    );
  }
}
