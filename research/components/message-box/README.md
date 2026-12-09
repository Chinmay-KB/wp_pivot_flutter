# Message box (`ContentDialog`) and swivel

`WpMessageBox`, `showWpMessageBox` and `WpSwivelTransition`
(`lib/src/wp_message_box.dart`, `lib/src/wp_swivel_transition.dart`).

No WP8.1 capture of a dialog has been made yet. Every value below comes
from the SDK or the Toolkit; the motion is the Toolkit's.

## Sources

- **SDK**: WP8.1 SDK `Include/abi/Xaml/Design/generic.xaml` (the default
  `ContentDialog` and `Button` styles) and `themeresources.xaml`. Values are
  8.1 view pixels. A WVGA phone shows 400 of them across 480 pixels, so the
  package multiplies lengths by 1.2 and rounds them to whole pixels, as XAML
  layout rounding does (`wpViewPx`). Font sizes are not rounded. The
  buttons are `WpButton`, the SDK `Button` template (#187).
- **TK**: Windows Phone Toolkit **4.2013.8.16** (NuGet `WPtoolkit`, SHA-256
  `C54E3547…CEFD1`, the pin in `Restore-Toolkit.ps1`). The six
  `Transitions/Storyboards/Swivel*.xaml` files are copied here from the
  DLL's embedded resources. `CustomMessageBox.cs` and `Transitions.cs` are
  the Ms-PL sources of the same release.

## Values

| Value | Package | Source |
| --- | --- | --- |
| Panel colour | #1F1F1F dark, #DDDDDD light | SDK `ContentDialogBackgroundThemeBrush` = `PhoneChromeColor` |
| Dim layer | page background at 0x99 | SDK `ContentDialogDimmingColor` (#99000000 / #99FFFFFF); TK `PhoneBackgroundColor` at 0x99 |
| Title margin | 23, 40, 23, 0 | SDK `ContentDialogTitleMargin` 19, 33.5, 19, 0 |
| Title row min height | 23 | SDK `ContentDialogTitleMinHeight` 19 |
| Title text | 30.6 semibold | SDK `TextStyleExtraLargeFontSize` 25.5, `SemiBold` |
| Content margin | 23, 20, 23, 0 | SDK `ContentDialogContentMargin` 19, 16.5, 19, 0 |
| Content row min height | 42 | SDK `ContentDialogContentMinHeight` 35 |
| Content text | 21.77 regular | SDK `TextStyleLargeFontSize` 18.14 |
| Buttons row min height | 54 | SDK `ContentDialogButtonsMinHeight` 45 |
| Primary host padding | 23, 29, 11, 11 | SDK `ContentDialogButton1HostPadding` 19, 24, 9.5, 9.5 |
| Secondary host padding | 11, 29, 23, 11 | SDK `ContentDialogButton2HostPadding` 9.5, 24, 19, 9.5 |
| Button min height | 69, border box 47 (`WpButton`) | SDK `PhoneButtonMinHeight` 57.5, `PhoneTouchTargetOverhang` 0, 9.5 |
| Button border | 3 | SDK `PhoneBorderThickness` 2.5 |
| Button padding | 11, 0, 11, 4 | SDK `PhoneButtonContentPadding` 9.5, 0, 9.5, 3.5 |
| Button text | 21.77 semibold | SDK `TextStyleLargeFontSize`, `PhoneButtonFontWeight` |
| Pressed button | accent fill, white text | SDK `ButtonPressedBackgroundThemeBrush`, `PhoneTextOverAccentColor` |
| Disabled button | #73FFFFFF / #40000000 | SDK `PhoneBaseLowColor` |
| Open | Swivel BackwardIn, 350 ms | TK `CustomMessageBox` |
| Close | Swivel BackwardOut, 250 ms | TK `CustomMessageBox.Dismiss` |
| Dim timing | on at open, off when the close swivel ends; no fade | TK: the overlay is in the popup |
| Tap on the dim | nothing | TK: no handler; back and buttons close |
| Rotation centre | the panel's horizontal centre line | TK `Swivel` uses a default `PlaneProjection` |

### Swivel storyboards (RotationX in degrees, opacity)

| Mode | Rotation | Opacity |
| --- | --- | --- |
| ForwardIn | −45 → 0, 350 ms, exponential 6 out | 1 |
| ForwardOut | 0 → 90, 250 ms, exponential 15 in | 1, then 0 at 240–250 ms |
| BackwardIn | −45 → −30 linear to 200 ms, → 0 at 350 ms, exponential 6 out | 0 until 200 ms, 1 by 210 ms |
| BackwardOut | 0 → 60, 250 ms, exponential 6 in | 1, then 0 at 240–250 ms |
| FullScreenIn | −30 → 0, 350 ms, exponential 6 out | 1 |
| FullScreenOut | 0 → 30, 250 ms, exponential 1 in | 1, then 0 at 240–250 ms |

## Provisional

- **The motion is the Toolkit's.** The 8.1 `ContentDialog` plays a platform
  animation that is not in the SDK's XAML.
- **Rotation direction.** RotationX maps to `Matrix4.rotateX` with a −0.001
  perspective entry, as `WpTiltEffect` maps the Toolkit tilt's
  (`TiltEffect.cs`: `RotationX = angle × sign(y − 0.5)`). The tilt study's
  fresh native confirmation matched corner presses' projected edges to
  0 px with this mapping (`research/components/micro-controls/`). With a
  positive angle, the bottom edge is drawn larger. No swivel capture has
  checked it.
- **Perspective depth**: −0.001 at 480 px, `WpTiltEffect`'s value, scaled
  with the width.
- **Full-width buttons.** The buttons fill their columns, and a single
  button keeps its half.
- **The status-bar inset.** The panel is coloured up to the top edge, as
  the Toolkit recolours the system tray, and its content starts below it.
- **Fonts.** The text uses the package's Selawik substitute.
- **The scale and rounding**: shared with the button family (`wpViewPx`),
  provisional until a capture of a WinRT control confirms the 1.2 scale.
- **Button semantics.** `WpButton`'s semantics have no tap action (#187), so
  the dialog merges one into each button's node.

## Third-party assets

The storyboards under `toolkit-storyboards/` are Microsoft-copyrighted and
licensed under the [Microsoft Public License (Ms-PL)](../MS-PL.txt).
