# Page transitions

`WpPageRoute`, `WpPageTransition`, `WpContinuumElement` and
`WpTurnstileFeatherElement` (`lib/src/wp_page_route.dart`), on the storyboard
engine `WpToolkitStoryboard` / `WpStoryboardTransition`
(`lib/src/wp_toolkit_transitions.dart`). Issue #42.

## Sources

| Tag | Source |
| --- | --- |
| TK | Windows Phone Toolkit, WP8 build 4.2013.8.16 (Ms-PL): `Transitions.cs`, `TransitionFrame.cs`, `Transitions/Storyboards/*.xaml`. The storyboards used here are copied in [`toolkit-storyboards/`](toolkit-storyboards/); the swivel ones are in [`../message-box/toolkit-storyboards/`](../message-box/toolkit-storyboards/). |
| SDK | WP8.1 SDK `ContinuumNavigationTransitionInfo` (`ExitElement`, attached `IsEntranceElement`, `IsExitElement`, `ExitElementContainer`) and `CommonNavigationTransitionInfo` (`IsStaggeringEnabled`, attached `IsStaggerElement`). Names only: no timings. |
| PKG | Existing package code: `WpTiltEffect` (the projection sign convention, checked against WP8.1 captures), `WpStaggeredSceneTransition`. |

No emulator capture was made for this group.

## Evidence

Every value below is from the Toolkit unless marked otherwise.

| Value | Flutter | Source |
| --- | --- | --- |
| Order: the old page's out plays first; the new page waits at opacity 0, then plays its in once the old one collapses | `WpPageRoute._ownPhase` / `_coveredPhase` | TK `TransitionFrame.cs` |
| Each page declares its own in/out × forward/backward | `WpPageTransition` | TK `TransitionService.NavigationIn/OutTransition` |
| Turnstile: RotationY about `CenterOfRotationX = 0`; in −80 → 0 (forward) or 50 → 0 (backward), 350 ms, expo 6 out, shown by 10 ms; out 0 → 50 (forward) or −80 (backward), 250 ms, expo 6 in, gone between 240 and 250 ms | `WpToolkitStoryboards.turnstile*` | TK `Turnstile*.xaml`, `Transitions.Turnstile` |
| Swivel: RotationX about the centre; see the message box notes | `WpToolkitStoryboards.swivel*` | TK `Swivel*.xaml` |
| Slide: TranslateY ±200 over 350 ms (in) / 250 ms (out); TranslateX ±200 over 500 / 300 ms; translate and opacity both expo 6 out | `WpToolkitStoryboards.slide*` | TK `Slide*Fade*.xaml` |
| Rotate: RotationZ about the centre, 250 ms; in from ±90 or ±180 (expo 1 out), out to ∓90 or ∓180 (expo 1 in); opacity on a sine ease out | `WpToolkitStoryboards.rotate*` | TK `Rotate*.xaml`, `Transitions.Rotate` |
| Roll: RotationZ 0 → 45 by 300 ms (expo 6 out) → 90 by 600 ms (linear); no opacity track | `WpToolkitStoryboards.roll` | TK `Roll.xaml` |
| A missing storyboard means no motion: the page vanishes or appears at once | `WpPageTransition.roll` (no in) | TK `TransitionFrame.cs` |
| RotationX → `Matrix4.rotateX(θ)`, RotationY → `rotateY(−θ)`, perspective entry (3, 2) = −0.001 | `WpStoryboardPose.matrix` | PKG `WpTiltEffect` (native-checked) |
| RotationZ → `rotateZ(−θ)`: positive is anticlockwise on screen | `WpStoryboardPose.matrix` | TK names: `RotateIn90Clockwise` runs from 90 to 0 |

The numbers are also fixed by `test/goldens/wp_page_transitions.json`
(projected page corners and opacity at eight frames of each family's push).

## Decisions

- **Timing.** One Flutter route animation covers the out and the in. The
  arriving page sets the length: its own forward-out length is the slot for
  the page below, then its forward in. Flutter fixes the length before the
  route learns what lies below it (`didChangePrevious` runs after
  `didPush`), so the slot is there even when the page below is not a
  `WpPageRoute`; the new page then plays its in at once and holds. A page
  below whose out is longer than the slot is cut off when the in starts, as
  the Toolkit collapses the old page then.
- **Neighbours.** Only `WpPageRoute`s play outs and ins for each other
  (`canTransitionTo` / `canTransitionFrom`). A dialog such as
  `showWpMessageBox` leaves the page below still (tested).
  `MaterialApp(home:)` makes a `MaterialPageRoute`, so the first page plays
  no out unless the app gives it a `WpPageRoute` through `onGenerateRoute`.
- **Reduced motion.** Both durations are zero and nothing turns.
- **Rotate and flow direction.** The Toolkit swaps clockwise and
  counterclockwise under right-to-left flow. `WpPageTransition.rotate` does
  not; an app can build the swapped transition from
  `WpToolkitStoryboards.rotate*`.

## Provisional

- **No WP8.1 capture.** Every motion value is from the WP8 Toolkit. WP8.1's
  built-in page transitions (`NavigationThemeTransition`) may differ.
- **Perspective depth** −0.001 at 480 px wide is `WpTiltEffect`'s value,
  scaled with the screen width (as are the slides' 200 px); no transition
  has been measured.
- **Rotation sign.** The mapping is `WpTiltEffect`'s. Reading `TiltEffect.cs`
  physically (the pressed side recedes) suggests the opposite RotationX
  sign. The tilt study's fresh native capture matched corner presses'
  projected edges exactly with the current mapping, and for a wide target
  the two signs move those edges by 2 to 4 px, so the capture favours it.
  A swivel or turnstile capture would settle it.
- **Continuum** (`WpContinuumMotion`) is an assumption throughout. The SDK
  names the parts and the Toolkit has none: the exit element falls 40 px
  right and 140 px down over 250 ms (expo 6 in); the entrance element rises
  from −30, 40 over 350 ms (expo 6 out); the rest of each page vanishes and
  appears like a Toolkit out and in.
- **Turnstile feather** uses `WpStaggeredSceneTransition` and its existing
  stagger, rotation and fade inside the turnstile's 250 / 350 ms slots, not
  the Toolkit's `TurnstileFeatherEffect` timing, which depends on each item's
  position. The plain `turnstile` family follows the Toolkit storyboards
  exactly.
- **CommonNavigationTransitionInfo staggering** (`IsStaggerElement`) has no
  separate API: `WpTurnstileFeatherElement` plays that part.
