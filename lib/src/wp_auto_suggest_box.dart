import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'wp_phone_theme.dart';
import 'wp_text_box.dart';

// Sources, in the order they decide a value:
// - TK: Windows Phone Toolkit `AutoCompleteBox` (AutoCompleteBox.cs,
//   PopupHelper.cs, SelectorSelectionAdapter.cs, Themes/Generic.xaml; WP8
//   build 4.2013.8.16), Copyright (c) Microsoft Corporation, distributed
//   under the Microsoft Public License (MS-PL). See licenses/MS-PL.txt in the
//   package source distribution. Values are 480-wide pixels, "from the
//   Toolkit" until a capture confirms them.
// - SDK: the WP8.1 Silverlight `TextBox`, `ListBox`, `ScrollViewer` and
//   `ListBoxItem` templates and `ThemeResources.xaml` (via WpTextBox), and
//   the shape of the WP8.1 Windows Runtime `AutoSuggestBox` API: the app
//   supplies the suggestions as the text changes, and is told which one was
//   chosen. Its template (view pixels) is not used for geometry. Like the
//   Toolkit's, it draws a white pop-up with an accent border on the dark
//   theme; its 2.5 border and 6.5 item inset would be the Toolkit's 3 and
//   about 8 at a 1.2 scale (unverified), but its items have a 9.5 margin on
//   top only, against the Toolkit's 7 above and below.

/// Geometry of [WpAutoSuggestBox]'s suggestions pop-up, in 480-unit pixels.
@visibleForTesting
abstract final class WpAutoSuggestBoxGeometry {
  /// TK `AutoCompleteBox.Padding` 6,0,6,4 plus the SDK `TextBox`'s inner
  /// margin 1,2: the text inset inside the border.
  static const textInset = EdgeInsets.fromLTRB(7, 2, 7, 6);

  /// TK `PopupHelper.PopupOffset`.
  static const popupOffset = 2.0;

  /// TK (WP8): the pop-up moves twice the box's border thickness towards
  /// the box, so the two borders overlap.
  static const borderOverlap = 2 * WpTextBoxGeometry.border;

  /// TK `Selector`: `BorderThickness` (the box's, 3) in
  /// `PhoneTextBoxEditBorderBrush` (the accent colour).
  static const border = WpTextBoxGeometry.border;

  /// TK `Selector` `Padding` 0,8. The SDK `ListBox` hands it to its
  /// `ScrollViewer`, which puts it around the scrolling content, so it does
  /// not scroll.
  static const listPadding = 8.0;

  /// TK `ItemTemplate`: `ContentControl` margin 8,7 around a 25.333-pixel
  /// line (34 after layout rounding): items 48 pixels apart.
  static const itemPadding = EdgeInsets.symmetric(horizontal: 8, vertical: 7);
  static const itemHeight = 7 + WpTextBoxGeometry.lineHeight + 7;
}

/// A Windows Phone text box that offers suggestions as you type.
///
/// The API follows the WP8.1 SDK `AutoSuggestBox`: the app listens to
/// [onTextChanged] (user input only), supplies matching [suggestions], and
/// hears about the one picked through [onSuggestionChosen]. The drawing and
/// behaviour follow the Toolkit's `AutoCompleteBox`:
/// - the box is a [WpTextBox] with the Toolkit's padding (text 7 pixels in);
/// - once the text has [minimumPrefixLength] characters and there are
///   suggestions, a pop-up opens below the box (above it when there is more
///   room above), as wide as the box's border, on a white background with
///   a 3-pixel accent border overlapping the box's; items are 48 pixels
///   apart, 8 pixels in, 25.333-pixel text;
/// - tapping a suggestion puts its text in the box, closes the pop-up and
///   keeps the focus. Losing focus closes it;
/// - keyboard: Down and Up move through the suggestions (the box previews
///   each; past either end returns to the typed text), Enter takes the
///   highlighted one (or just closes), Escape returns to the typed text,
///   F4 opens or closes, Down opens.
///
/// The pop-up opens and closes at once, as in the Toolkit (no storyboard).
///
/// Provisional: everything from the Toolkit (no capture yet); the room
/// below excludes the on-screen keyboard (the Toolkit measures the whole
/// frame).
class WpAutoSuggestBox<T extends Object> extends StatefulWidget {
  const WpAutoSuggestBox({
    super.key,
    required this.suggestions,
    this.displayStringForSuggestion = _defaultDisplay,
    this.onTextChanged,
    this.onSuggestionChosen,
    this.controller,
    this.focusNode,
    this.header,
    this.hint,
    this.enabled = true,
    this.autofocus = false,
    this.minimumPrefixLength = 1,
    this.maxDropDownHeight = double.infinity,
    this.textInputAction,
    this.onSubmitted,
    this.accentColor,
  }) : assert(maxDropDownHeight >= 0);

  static String _defaultDisplay(Object item) => item.toString();

  /// The suggestions for the current text, in order.
  final List<T> suggestions;
  final String Function(T suggestion) displayStringForSuggestion;

  /// The text, after each change the user makes (SDK `TextChanged` with
  /// reason `UserInput`).
  final ValueChanged<String>? onTextChanged;

  /// SDK `SuggestionChosen`.
  final ValueChanged<T>? onSuggestionChosen;

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? header;
  final String? hint;
  final bool enabled;
  final bool autofocus;

  /// TK `MinimumPrefixLength` (default 1): the pop-up opens once the text
  /// has this many characters. Negative: never.
  final int minimumPrefixLength;

  /// TK `MaxDropDownHeight`.
  final double maxDropDownHeight;

  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Color? accentColor;

  @visibleForTesting
  static const popupKey = ValueKey<String>('wp-auto-suggest-popup');

  /// Key of the transparent layer behind the pop-up that closes it.
  @visibleForTesting
  static const barrierKey = ValueKey<String>('wp-auto-suggest-barrier');

  /// Key of the suggestion at [index] in the pop-up.
  @visibleForTesting
  static ValueKey<String> itemKey(int index) =>
      ValueKey<String>('wp-auto-suggest-item-$index');

  @override
  State<WpAutoSuggestBox<T>> createState() => _WpAutoSuggestBoxState<T>();
}

class _WpAutoSuggestBoxState<T extends Object>
    extends State<WpAutoSuggestBox<T>> {
  final _region = GlobalKey();
  final _portal = OverlayPortalController();
  TextEditingController? _ownController;
  FocusNode? _ownFocusNode;

  bool _open = false;
  int _highlight = -1;

  /// TK `SearchText`: what the user typed, restored by Escape.
  String _typed = '';

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());
  FocusNode get _focusNode =>
      widget.focusNode ??
      (_ownFocusNode ??= FocusNode(debugLabel: 'WpAutoSuggestBox'));

  bool get _visible =>
      _open &&
      widget.enabled &&
      _focusNode.hasFocus &&
      widget.suggestions.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _typed = _controller.text;
    _focusNode.addListener(_focusChanged);
  }

  @override
  void didUpdateWidget(covariant WpAutoSuggestBox<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocusNode)?.removeListener(_focusChanged);
      if (widget.focusNode != null) {
        _ownFocusNode?.dispose();
        _ownFocusNode = null;
      }
      _focusNode.addListener(_focusChanged);
    }
    if (oldWidget.controller != widget.controller &&
        widget.controller != null) {
      _ownController?.dispose();
      _ownController = null;
    }
    if (!widget.enabled) _open = false;
    if (_highlight >= widget.suggestions.length) _highlight = -1;
    _syncPortal();
  }

  @override
  void dispose() {
    _focusNode.removeListener(_focusChanged);
    _ownController?.dispose();
    _ownFocusNode?.dispose();
    super.dispose();
  }

  void _syncPortal() {
    final show = _visible;
    if (show == _portal.isShowing) return;
    // Showing or hiding during build is not allowed; defer to after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_visible) {
        _portal.show();
      } else {
        _portal.hide();
      }
    });
  }

  void _focusChanged() {
    // TK FocusChanged: losing focus closes the drop-down.
    if (!_focusNode.hasFocus) {
      _open = false;
      _highlight = -1;
    }
    setState(_syncPortal);
  }

  void _setText(String text) {
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  // TK TextUpdated: user input opens the drop-down at the prefix length and
  // closes it below.
  void _userTyped(String text) {
    _typed = text;
    _highlight = -1;
    _open = widget.minimumPrefixLength >= 0 &&
        text.length >= widget.minimumPrefixLength;
    widget.onTextChanged?.call(text);
    setState(_syncPortal);
  }

  void _choose(int index) {
    final item = widget.suggestions[index];
    _setText(widget.displayStringForSuggestion(item));
    _typed = _controller.text;
    _open = false;
    _highlight = -1;
    // TK OnAdapterSelectionComplete keeps the focus in the text box.
    _focusNode.requestFocus();
    widget.onSuggestionChosen?.call(item);
    setState(_syncPortal);
  }

  // TK SelectorSelectionAdapter: moving the selection previews its text;
  // -1 is the typed text.
  void _moveHighlight(int index) {
    _highlight = index;
    _setText(index < 0
        ? _typed
        : widget.displayStringForSuggestion(widget.suggestions[index]));
    setState(() {});
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (!widget.enabled) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final count = widget.suggestions.length;
    if (_visible) {
      if (key == LogicalKeyboardKey.arrowDown) {
        _moveHighlight(_highlight + 1 >= count ? -1 : _highlight + 1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        _moveHighlight(_highlight >= 0 ? _highlight - 1 : count - 1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape) {
        _moveHighlight(-1);
        return KeyEventResult.handled;
      }
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _typed = _controller.text;
      _highlight = -1;
      setState(() => _open = true);
      _syncPortal();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f4) {
      if (!_visible) {
        _typed = _controller.text;
        _highlight = -1;
      }
      setState(() => _open = !_visible);
      _syncPortal();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_visible && _highlight >= 0) {
        _choose(_highlight);
      } else if (_open) {
        setState(() => _open = false);
        _syncPortal();
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _buildPopup(BuildContext context) {
    final region = _region.currentContext?.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (region == null || overlay == null || !region.hasSize) {
      return const SizedBox.shrink();
    }
    final theme = WpPhoneTheme.of(context);
    final colors = WpTextBoxColors.of(theme);
    final accent = widget.accentColor ?? theme.accentColor;
    final topLeft = region.localToGlobal(Offset.zero, ancestor: overlay);

    // TK PopupHelper.Arrange: the control is the box inside its 12-pixel
    // overhang; the pop-up goes on the side with more room and is capped
    // by that room (less the 2-pixel offset) and MaxDropDownHeight.
    const overhang = WpTextBoxGeometry.overhang;
    final controlY = topLeft.dy + overhang;
    final controlWidth = region.size.width - 2 * overhang;
    final controlHeight = region.size.height - 2 * overhang;
    // The keyboard's inset as the overlay sees it (a Scaffold removes it
    // from its body's MediaQuery).
    final overlayContext = Overlay.of(context).context;
    final display = overlay.size.height -
        (MediaQuery.maybeViewInsetsOf(overlayContext)?.bottom ?? 0);
    final below = display - controlHeight - controlY;
    final above = controlY > below;
    final room = above
        ? controlY - WpAutoSuggestBoxGeometry.popupOffset
        : display -
            controlHeight -
            controlY -
            WpAutoSuggestBoxGeometry.popupOffset;
    final maxHeight = math.max(0.0, math.min(room, widget.maxDropDownHeight));

    final item = TextStyle(
      fontFamily: theme.fontFamily,
      fontSize: WpTextBoxGeometry.fontSize,
      fontWeight: FontWeight.w400,
      height: 1.33,
      leadingDistribution: TextLeadingDistribution.even,
      letterSpacing: 0,
      wordSpacing: 0,
    );

    final list = Container(
      key: WpAutoSuggestBox.popupKey,
      width: controlWidth,
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        // TK: `Background="White"` in both themes.
        color: const Color(0xffffffff),
        border: Border.all(
          color: accent,
          width: WpAutoSuggestBoxGeometry.border,
        ),
      ),
      padding: const EdgeInsets.symmetric(
        vertical: WpAutoSuggestBoxGeometry.listPadding,
      ),
      child: ListView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: widget.suggestions.length,
        itemBuilder: (context, index) {
          final text =
              widget.displayStringForSuggestion(widget.suggestions[index]);
          return Semantics(
            button: true,
            selected: index == _highlight,
            child: GestureDetector(
              key: WpAutoSuggestBox.itemKey(index),
              behavior: HitTestBehavior.opaque,
              onTap: () => _choose(index),
              child: Padding(
                padding: WpAutoSuggestBoxGeometry.itemPadding,
                child: SizedBox(
                  height: WpTextBoxGeometry.lineHeight,
                  child: Text(
                    text,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    // SDK ListBoxItem: the Selected state is the accent.
                    style: item.copyWith(
                      color: index == _highlight ? accent : colors.foreground,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    final left = topLeft.dx + overhang;
    final Widget placed;
    if (above) {
      final bottom = controlY -
          WpAutoSuggestBoxGeometry.popupOffset +
          WpAutoSuggestBoxGeometry.borderOverlap;
      placed = Positioned(
        left: left,
        bottom: overlay.size.height - bottom,
        child: list,
      );
    } else {
      placed = Positioned(
        left: left,
        top: controlY +
            controlHeight +
            WpAutoSuggestBoxGeometry.popupOffset -
            WpAutoSuggestBoxGeometry.borderOverlap,
        child: list,
      );
    }
    // TK PopupHelper: a transparent canvas over the whole frame, behind the
    // list, closes the pop-up on any press outside it and takes that press
    // (the box keeps its focus). Inside the text field's tap region, so the
    // field does not see it as a tap outside.
    return TextFieldTapRegion(
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: Listener(
              key: WpAutoSuggestBox.barrierKey,
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => _close(),
            ),
          ),
          placed,
        ],
      ),
    );
  }

  void _close() {
    if (!_open) return;
    _highlight = -1;
    setState(() => _open = false);
    _syncPortal();
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildPopup,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: WpTextFieldCore(
          controller: _controller,
          focusNode: _focusNode,
          header: widget.header,
          hint: widget.hint,
          enabled: widget.enabled,
          readOnly: false,
          autofocus: widget.autofocus,
          onChanged: _userTyped,
          onSubmitted: widget.onSubmitted,
          keyboardType: TextInputType.text,
          textInputAction: widget.textInputAction,
          maxLength: null,
          accentColor: widget.accentColor,
          textInset: WpAutoSuggestBoxGeometry.textInset,
          regionKey: _region,
        ),
      ),
    );
  }
}
