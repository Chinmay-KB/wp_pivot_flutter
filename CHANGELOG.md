## Unreleased

* `WpStartTurnstileController` can be driven from outside: `prepareExit` and
  `prepareEnter` lay out a run and return its length without starting a
  ticker, `seek` shows it at a given time (forwards or backwards, clamped),
  and `reset` ends it. A negative time is a run that has not begun (an entry
  shows nothing, an exit is the page at rest), and `length` gives the current
  length of the run, which items built late can lengthen. `exit()` and `enter()` are built on the same parts and
  play as before.
* `WpStartTurnstileController.turnBack()` turns the run that plays round, from
  where it stands, with no jump; also from the end of a finished exit.
* An item built after an entry started (a lazy list) now gets a start time
  from its place by the same rule, instead of standing at rest among turning
  ones.
* `WpStartTurnstile(blocksInput: false)` leaves touches to the app. The page
  also now ignores touches from the first frame of a run, not only after the
  app rebuilt it.
* A tick no longer paints again: while a run is in hand each item is a repaint
  boundary with a transform layer of its own, the item's content is painted
  once at the start and once at the end, and an item's place on the page is
  worked out once per run. At rest nothing changes: no extra layer. Poses and
  fitted values are unchanged.

## 2.10.0

* `WpCheckBox` and `WpRadioButton` now follow the WP8.1 Silverlight
  templates, the same check box `WpMultiselectList` lays out against, so the
  two share one size: a 32 px box or ring (was 31), a 23 × 21 check mark,
  16 px indeterminate square and radio dot, a 12,20 overhang, the label 12 px
  from the box at 22.667 px, no minimum width, and the Silverlight
  `PhoneDisabledBrush` (#66FFFFFF dark, #4D000000 light) when disabled. The
  indeterminate square now shows in the foreground colour. The radio ring
  and its label are centred on the row; the check box stays at the top.
  `WpMultiselectList` paints its check boxes with `WpCheckBox`'s painter,
  so their colours follow the theme's foreground.
* `WpButton`, `WpToggleButton`, `WpCheckBox`, `WpRadioButton` and
  `WpHyperlinkButton` now expose a semantics tap action while enabled, so a
  screen reader can press them, not only focus them. `WpMessageBox` no
  longer adds its own tap action around its buttons.

* Added the theme layer (#43): `WpPhoneThemeData` is now a Material
  `ThemeExtension`, so `ThemeData(extensions: [...])` themes every control
  that reads `WpPhoneTheme` and animates with the app theme (a `WpPhoneTheme`
  widget still wins). New `WpPhoneThemeData.light()` (SDK 8.1 light theme), a
  `brightness` getter, the SDK theme brushes as getters (`textHighColor`,
  `textMidColor`, `textLowColor`, `chromeColor`, `controlDisabledColor`, ...)
  and `WpAccentColor`, the twenty WP8 accents, with `withAccent`. The date,
  time and list pickers now read light or dark from `brightness`. Defaults are
  unchanged.

* Added page transitions (#42): `WpPageRoute` with a per-page
  `WpPageTransition` (`turnstile`, the default; `turnstileFeather`;
  `swivel`; `slide`; `rotate`; `roll`; `continuum`). As in the Windows Phone
  Toolkit's `TransitionFrame`, on a push the page below plays its forward
  "out" and then the new page plays its forward "in"; a pop plays the
  backward pair. The motion values come from the Toolkit's (Ms-PL)
  transition storyboards, for example turnstile in from -80 degrees about
  the left edge over 350 ms and out to 50 degrees over 250 ms. They are also
  public as `WpToolkitStoryboards`, with `WpStoryboardTransition` to play
  one on any widget. Only `WpPageRoute`s animate each other, so a dialog
  leaves the page below still. With reduced motion pages switch at once.
  Continuum (`WpContinuumElement`) follows the WP8.1 SDK's
  `ContinuumNavigationTransitionInfo` roles, but its motion is provisional,
  since neither the SDK nor the Toolkit gives timings.
  `WpTurnstileFeatherElement` staggers items with
  `WpStaggeredSceneTransition`. `WpSwivelTransition` now runs on the same
  storyboards. Translations and perspective scale with the screen width.

* Added `WpPivotView.isLocked`, the Windows Phone Toolkit `LockablePivot`.
  While locked the selection holds: swipes, header taps and arrow keys do
  nothing, a `PivotController` change is reverted, and the Pivot's
  horizontal drag stays out of the gesture arena, so a slider or
  horizontal list in the page gets the whole drag. On locking, the other
  headers fade out and move 20 px right over 200 ms, linearly, and they
  come back the same way on unlocking, from wherever an interrupted fade
  left them (`PivotMotion.lockDuration` and `lockHeaderOffset`, from the
  Toolkit). Locking mid-drag cancels the drag; a running transition
  finishes. Unlocked, nothing changes. Whether the fade shows natively is
  unconfirmed: the Toolkit removes the other items as the fade starts.
* Added `WpGestureThresholds`, gesture constants for new controls: the
  Toolkit's double tap (500 ms, 3 px), drag sensitivity (12 px) and flick
  physics (4000 px/s cap, 80 px/s stop, friction 0.2 per second, with
  `flickStopTime` and `flickDistance`). The Toolkit's `GestureListener` has
  no hold or flick thresholds of its own (it forwards the XNA touch panel's
  undocumented gestures), so `holdDuration` (Flutter's 500 ms long press)
  and `flickVelocity` (500 px/s, the Pivot's) are provisional. Existing
  controls keep their own values.

* Added `WpListPicker` (also `WpComboBox`) (`wp_components.dart`), the WP8.1
  SDK `ComboBox` and the Toolkit's `ListPicker`, single selection. With up to
  five items it expands in place: the box turns white with an accent border
  and grows over 250 ms (closing over 200 ms) with the SDK's `ExponentialEase`
  (EaseInOut, exponent 6). Tapping an item picks it; tapping elsewhere or
  Back collapses it. With more items it opens a full-screen list (SDK
  `ListPickerFlyoutPresenter`): an upper-case title and 30.6 px SemiLight
  items, the selected one in the accent colour. The title and items turn in
  one after another as the Toolkit's `ListPickerPage` does. Header,
  placeholder, pressed and disabled states, light theme, accent colour,
  keyboard, semantics and reduced motion are supported. The closed height,
  the closed offset of the items and the full-screen motion are provisional.

* Added `WpProgressRing` (`wp_components.dart`), the WP8.1 SDK
  `ProgressRing`: accent dots on a 69 px ring, each starting 167 ms after
  the last, turning through the template's `SplineDoubleKeyFrame` angles
  (for example -110 to 585 degrees for the first dot) and hiding after
  3.22 s, in a loop that repeats every 4.305 s. Five dots under 72 px wide,
  six from 72 px (the `Small` and `Large` states; the threshold is set in
  code, not XAML, and is provisional). Like the template, it stretches to
  its slot and, while active, covers it with the background colour at 0.8
  opacity; pass a transparent `backgroundColor` to keep what is behind
  visible. `isActive`, theme accent, semantics; with reduced motion the
  dots hold still.

* Added `WpButton`, `WpToggleButton`, `WpCheckBox`, `WpRadioButton` and
  `WpHyperlinkButton` (`wp_components.dart`), from the WP8.1 SDK default
  styles (`generic.xaml`, `themeresources.xaml`): geometry, theme brushes
  and visual states. Pressed, Button, CheckBox and RadioButton fill with the
  accent colour, and Button, CheckBox, RadioButton and HyperlinkButton tilt
  with `WpTiltEffect` (the template's `PointerDownThemeAnimation`; the tilt's
  values are the Toolkit's). As in the template, ToggleButton has no pressed
  state, and HyperlinkButton has no underline or pressed colour. A disabled
  Button or ToggleButton uses `PhoneBaseLowColor`; a checked, disabled
  ToggleButton is drawn at 0.4 opacity. SDK view pixels are multiplied by
  1.2, the WVGA scale, and rounded as XAML layout rounding does: a Button is
  at least 131 x 69 px. Provisional until a capture of a WinRT control
  confirms the scale. CheckBox and RadioButton follow the Silverlight
  templates instead (see the entry above). Dark
  and light themes, keyboard (Enter, Space), semantics and reduced motion.

* New: `showWpMessageBox` and `WpMessageBox`, the Windows Phone 8.1
  message box (`ContentDialog`). A full-width panel at the top of the
  screen, in the chrome colour (#1F1F1F dark, #DDDDDD light), holds a
  semibold title, the content, and up to two buttons sharing the width,
  primary on the left; the buttons are `WpButton`s. Its geometry is the SDK
  template's, scaled from 8.1 view pixels to 480 (×1.2) and rounded to whole
  pixels as the button family is. The page behind is covered at once by its own
  background colour at 60%. The panel swivels in as the Toolkit's
  `CustomMessageBox` does: hidden for 200 ms, then it turns flat over
  150 ms. A button, back or Escape closes it with a 250 ms swivel out and
  returns a `WpMessageBoxResult`. A tap on the dimmed page does nothing,
  as on the phone. The motion is the Toolkit's; no WP8.1 dialog has been
  captured yet. See `research/components/message-box/`.
* New: `WpSwivelTransition` plays the Toolkit's six swivel storyboards
  (`WpSwivelMode`: forward, backward and full-screen, in and out) on any
  widget.
* Added `WpLoopingSelector`, the wheel of Windows Phone's date and time
  pickers, with `WpLoopingSelectorDataSource`, `WpLoopingSelectorListSource`
  and the SDK's default `WpLoopingSelectorItem`. Each value is a 136-pixel
  square in a 148-pixel slot; collapsed, the wheel shows the selected value
  in the accent colour; tapped or dragged, its neighbours fade in (330 ms)
  as bordered, dimmed squares. It moves with the Windows Phone Toolkit's
  physics: a 12-pixel drag threshold, the wheel trailing the finger by a
  100 ms ease, flicks that lose four fifths of their speed every second
  (capped at 4000 pixels a second) and end on an item, and a 500 ms snap.
  Geometry and colours are the WP8.1 SDK's (view pixels times 1.2); the
  physics are the Toolkit's (WP8) and stay provisional for WP8.1, whose
  native wheel is not published.
* Added `WpDatePicker` and `WpTimePicker` (and `showWpDatePicker`,
  `showWpTimePicker`): the SDK's bordered field under a header, opening a
  full-screen flyout with a wheel per column (month, day, year; hour,
  minute, AM/PM), one expanded at a time, and done/cancel commands. Changing
  the month or year clamps the day; years run a hundred either side of
  today unless `firstYear`/`lastYear` say otherwise; `minuteIncrement` steps
  the minutes. The flyout swings in and out as the Toolkit's picker page
  does (200 ms each). Provisional: the flyout title, lower-case month and
  day names, and the swing's perspective.
* Fixed: the Cycle (Photos) slide was about twice as slow as WP8.1's. From
  60 fps captures of 8 slides of the wide tile, the new image is half way up
  after about 65 ms and in place by about 250 ms; ours took 650 ms with a long
  tail. `cycleSlideDuration` is now 320 ms and `cycleSlideCurve` a Silverlight
  CubicEase out (9.9 px rms on a 210 px tile before, 1.5 px now).
* Changed: the People cell turn is refitted to 118 turns at 60 fps. The curve
  is the same exponent-4 ease and `peopleTurnDuration` goes from 800 to
  845 ms: #175's turn already matched the frames (edge-on after about 147 ms,
  open within a pixel about 415 ms later), its tail was a little short, and
  the error on the cell's edges falls from 0.61 to 0.42 px. It is not
  faster. Duration and exponent can't be told apart in the data (exponent 3.5
  with 745 ms fits as well). No overshoot in either motion. Both stay
  provisional: the captures are the emulator's, and the Lumia is the timing
  authority. See `research/live-tiles/people-wide-and-transitions.md`.

* Added `WpTextBox` and `WpPasswordBox` (`wp_components.dart`). They draw
  the WP8.1 Silverlight `TextBox` and `PasswordBox` templates: a 72-pixel
  control whose 3-pixel border sits 12 pixels inside it, 25.333-pixel text,
  and the template's states. Focused, the fill turns solid and the border
  takes the accent colour. Disabled, the fill goes and the border and text
  dim. Read only, the text dims. Both themes come from the SDK's
  `ThemeResources.xaml`. From the Toolkit's `PhoneTextBox`, `WpTextBox` also
  has:
  - a hint, which hides on focus and comes back if the text is cleared;
  - a length indicator ("12/40") that slides 32 pixels out below the box
    over 350 ms (exponential ease, exponent 6) once the text reaches a
    threshold;
  - an action icon in an 84 x 72 target that doesn't take focus.

  Provisional, with no capture yet: the header (the Toolkit sample's subtle
  20-pixel line), the caret width, and every Toolkit value.
* Added `WpAutoSuggestBox`. Its API is the WP8.1 SDK `AutoSuggestBox`'s:
  the app supplies `suggestions` as `onTextChanged` reports what the user
  types, and `onSuggestionChosen` reports the pick. It draws and behaves like
  the Toolkit's `AutoCompleteBox`:
  - The box is a `WpTextBox` with its text 7 pixels in.
  - Once the text reaches `minimumPrefixLength`, a white pop-up with a
    3-pixel accent border opens over the box's bottom border. It opens below
    the box, or above it when there is more room there, and is capped by
    that room and `maxDropDownHeight`.
  - Items are 48 pixels apart; the highlighted one is in the accent colour.
  - Tapping a suggestion takes it and keeps the focus.
  - Down and Up preview suggestions, Enter takes one and Escape goes back to
    the typed text.

  Provisional, with no capture yet: every value.

- Add `WpExpanderView` (Windows Phone Toolkit `ExpanderView`): a header
  that opens onto a list of items, with the 41-pixel gutter and 3-pixel
  subtle line, the 150 ms grow and collapse, and the items' 35 ms staggered
  drop. Values are from the Toolkit.
- Add `WpMultiselectList` and `WpMultiselectController` (Toolkit
  `MultiselectList`/`MultiselectItem`): touching an item's start edge shows
  the accent hint and selects it; in selection mode the WP8.1 Silverlight
  check boxes slide in (content 24 → 86 px, 150 ms exponential ease-in).
  Values are from the Toolkit and the SDK CheckBox template.

  Provisional, with no capture yet: every value of both controls. The hint
  closes after the touch slop rather than on any movement, and a content
  tap in selection mode toggles the item (the Toolkit leaves that to the
  app).

## 2.9.0

* `wpStartReflow`: after a drop, rows close up as on WP8.1. Wherever every
  tile below a row boundary fits a row higher, they all move up together,
  lowest boundary first, until none does. The boundary under the dropped
  tile's rows stays, and so does one whose closing would put the dropped
  tile back where it was. Reproduced on the emulator in 4 of 4 trials
  (a small moved up from a row that stays covered), 3 of 3 with the dropped
  tile itself moving with the block, and after pushes. This explains the
  earlier `restore2_office` and Music-drop trials. During the hold nothing
  changes (`wpStartMovePreview` is unchanged). `WpTileGrid` animates the
  move with the drop: it started at release and took about 400 ms.
* `wpStartReflow`: a medium tile dropped on a medium tile further up its
  own columns now slides that tile aside, as on WP8.1. It goes two columns
  left when both of its rows are free there (3 of 3 emulator trials), and
  otherwise two columns right (one trial, a tile dropped directly above its
  home). The old rule lifted the tile out of the grid or swapped the two.
  The preview during the hold shows the slide too. With no free cells
  beside it, the old swap or lift is unchanged (confirmed again). A small
  on a small in a full row of smalls still goes up a row, as before
  (3 of 3).

## 2.8.3

* Fixed: the Cycle (Photos) slide no longer leaves a gap. The incoming
  image was built on the slide's first frame, so an `Image` in it hadn't
  decoded yet and the tile's background showed where it belongs for the first
  frames (about 50 ms on a phone). The tile now builds its next face hidden
  while it rests, so the image is in the cache when the slide starts. WP8.1
  has no gap there: the new image follows the old one edge to edge (187
  frames over 14 slides of the wide tile, none with a flat band; see
  `research/live-tiles/people-wide-and-transitions.md`). Content whose
  images don't go through Flutter's image cache is not helped. The slide's
  geometry, timing and the face keys are unchanged.

## 2.8.2

* Fixed: `WpContextMenu` next to a `WpAppListRow` now sits where WP8.1 puts
  it: 4 pixels lower when it opens below the row, 5 when it opens above.
  WP8.1's hold target starts 1 pixel above the icon and is 73 pixels tall,
  not the row's 74-pixel slot (#176). The new `WpContextMenuOwner` interface
  lets a menu's child report the rectangle the menu is placed against;
  `WpAppListRow` implements it. Other children are placed against their
  own box, as before.

## 2.8.1

* Fixed: `WpContextMenu` now looks like the WP8.1 app list's hold menu,
  measured on the emulator (nine trials). In the dark theme it is a white,
  full-width panel with black text, not a black one (the 8.1 SDK
  `MenuFlyout` it followed is not what the shell draws). Items are 64
  pixels apart with 26-pixel text from x=25, inside 18 and 26 pixels of
  padding; the SDK sizes, scaled by a provisional 1.2, made it larger. The
  colours follow the theme (Toolkit `ContextMenu`). The line grows across
  in 300 ms, then the panel unfolds in 180 ms (was 380 + 120 ms). The page
  behind scales to 0.95 (was 0.94) and dims to 0.4 (was 0.3) over 460 ms,
  accelerating, and returns over 300 ms.

## 2.8.0

* `WpAlphabetGrid` can animate like WP8.1: with the new `animated: true`,
  rows swivel in top to bottom when it opens and keep turning out when
  `open` becomes false, then `onClosed` fires so the app can remove it.
  Each row turns about its centre line as one plane, 16 ms after the row
  above on open (115 ms per row) and 18 ms on close (105 ms per row), fitted
  to WP8.1 emulator frames (three open, three Back, three select trials);
  the durations and the cubic in-out curve are provisional. The new
  `rowBackdropColor` puts a band behind each row that turns with it; the
  app list uses `WpAlphabetGridGeometry.rowBackdropColor` (black at 0xAA).
  `WpAlphabetGrid` is now a `StatefulWidget`; without `animated` it
  behaves as before.
* Fixed: People tile layout at wide size. The tile's photos filled the first
  cells in reading order, so with fewer photos than cells (nine contacts in
  fifteen cells) the whole bottom row was empty; WP8.1 scatters them among
  the placeholders. Empty cells were also all the flat accent, so a row of
  them read as one solid block; WP8.1 draws them in the accent and two
  lighter tints of it, mixed (25 % and 50 % towards white). Both measured on
  the emulator's wide tile (six by three cells of 72x70 px). Which cell gets
  which photo or tint is still the package's seeded choice. Placeholders on a
  tile that shows the Start background stay clear.
* Changed: the People cell turn and the Cycle (Photos) slide follow the
  WP8.1 curves instead of a symmetric ease. New
  `WpLiveTileMotion.peopleTurnDuration` (800 ms) and `peopleTurnCurve`
  (ExponentialEase out, exponent 4): the cell closes in about 135 ms, then
  opens along a long exponential tail (87 turns of the wide tile, 1.5 px rms
  of a 70 px cell, against 7.6 px before). `cycleSlideDuration` is now 650 ms
  and `cycleSlideCurve` an ExponentialEase out, exponent 6 (14 wide slides,
  1.6 px rms against 6.8 px). Both are provisional: the emulator capture ran
  at about 16 fps, and duration and exponent trade off along a ridge, so the
  pick is not identified from the data (see
  `research/live-tiles/people-wide-and-transitions.md`). No overshoot was
  seen in any turn or slide. Whole-tile flips keep their timing: no evidence
  yet.

## 2.7.2

* `WpTileGrid` edit-mode taps match WP8.1 (new emulator trials, three
  each): a tap on another tile lifts it; a tap on the lifted tile, on empty
  Start space, or outside the grid (the page's margins, below the last
  row), and Back, leave edit mode. Taps outside the grid and Back are new:
  before, a tap in the margins did nothing and Back popped the route.
* `WpTileGrid` leaves edit mode faster and eased out: new
  `WpLiveTileMotion.editExitDuration` (360 ms) instead of
  `editLiftDuration` played backwards (600 ms, starting slowly). A change
  of lifted tile takes the new `editSelectDuration` (190 ms), and the
  newly lifted tile pops to about 1.04 and back in 200 ms
  (`editSelectPop`, provisional).
* `WpTileGrid`'s exit matches WP8.1 part by part (9 new emulator exits:
  tap on empty space, tap on the lifted tile, Back; three each). The
  receded tiles' float stops as the exit starts instead of fading out with
  it; their opacity and the lifted tile's own scale return over the new
  `WpLiveTileMotion.editExitFadeDuration` (220 ms), faster than the plane
  and the receded tiles' scale (360 ms), so the lifted tile dips to about
  0.98 of its size midway, as natively. Fitted to the frames, the 2.7.1
  exit was off by about 0.58 of the motion (rms); this one by 0.047, about
  the frames' timing jitter.
* Fixed: with `scrollable: true`, a tap in the grid's own scroll view
  outside the tiles' plane leaves edit mode too.
* Changed: `wpStartReflow` pushes by row: when a move pushes, every tile
  that starts at or below the moved tile's top row moves down, not only
  the tiles after it in reading order (two drops read at rest, one trial
  each, also during the hold).
* Changed: `wpStartReflow` slides tiles left: a small tile dropped up its
  column onto a small one, with only small tiles between that one and a
  free cell to its left in the row, moves them one cell left into it
  instead of moving the target tile up (one drop, and two emulator
  previews, three trials each). At rest after that drop, natively three
  tiles below also moved up a row; `wpStartReflow` does not reproduce
  that (the condition is unknown). Whether a medium tile slides, and the
  lift of a small onto a small with no free cell, remain unverified.
* Drops read at rest (one trial each) now back the upward lift of several
  tiles, a landing below a straddled tile, and the removal, after release,
  of a row a push empties. An upward straddle is still not dropped.

## 2.7.1

* Fixed: during a resize in `WpTileGrid` the edit buttons of `WpTile` no
  longer flash up to about twice their size. They take their size from the
  grid's scale and sit on the tile's corners as laid out.

## 2.7.0

* Changed: `wpStartReflow` moves tiles up as WP8.1 does (new emulator
  trials, three each, read before release; three single drops read at
  rest). A tile dropped directly above or below its own place, in its
  columns, trades places with the tiles there (a swap for one tile of its
  size). Dropped further up its own columns on tiles that lie within the
  target, those tiles move up by its height, above the grid's top if need
  be, and rows are numbered from 0 again, so every other tile ends lower
  (before: a swap, or a push). A target cell that starts inside a tile
  above it lands just below that tile, then pushes as before. So a
  `WpStartMove` can now land below its `row`.
* Changed (provisional, no trial shows it): when a push empties a row,
  the row is removed, as for a move onto empty cells, instead of falling
  back to the 2.5.0 rule.
* `WpTileGrid`: while a drag makes room, rows the move empties stay until
  release, and a layout where the drop lands lower than the finger's cell
  is drawn shifted up by those rows, so the gap stays under the finger and
  tiles moved out of the way show above the grid's top, as on WP8.1.

## 2.6.0

* `WpStartTurnstile` return to Start is fitted to three emulator returns:
  new `enterRowDelay` and `enterColumnDelay` (0.7 of the exit's stagger) and
  a 300 ms turn instead of 350 ms. The coverage error against the
  recordings drops to a third.
* `WpTileGrid` makes room during a drag, before release, as WP8.1 does
  (new emulator trials): once the dragged tile hovers (the finger within
  10 reference px for 150 ms), the other tiles move over 360 ms to the
  layout the drop would give, and back if the target goes back. Quick
  drops behave as before.
* Changed: `wpStartReflow` moves a tile onto anything but one same-size
  tile by pushing the tiles it overlaps, and every later tile in reading
  order, down until they clear it, leaving holes (as a grow does), instead
  of pushing within the same columns and closing up. Emulator previews
  show this layout, and three drops at rest confirm it. When the push
  would leave a row empty (a wide tile moved onto the tile below it), the
  previous rule still applies.
* Changed: `wpStartReflow` moves a tile onto empty cells without moving
  any other tile, then removes rows the move left empty (instead of
  sliding tiles up into the space it vacated). Moving a tile down its
  columns onto a tile of its size moves the tiles in between up by its
  height (for the tile directly below, still a swap). Both from new
  emulator trials read at rest.
* `WpTileGrid`: in edit mode a touch on the lifted tile drags it at once,
  without a new hold, and the dragged tile is drawn at 0.85 opacity (new
  `WpLiveTileMotion.editDraggedOpacity`), as on WP8.1. Over empty cells
  the drag makes no room; the emptied rows go after release.

## 2.5.0

* `WpTileGrid` edit mode moves as WP8.1 does, from emulator trials: the
  grid plane scales to 0.9 about its centre, the lifted tile pops and
  settles, the other tiles float, and resizes animate over 260 ms. Taps in
  edit mode lift another tile, or leave edit mode on the lifted tile or on
  empty space. Values are provisional where the trials are sparse.
* `wp_components.dart` exports only the live-tile API meant for callers:
  template widgets, the scheduler core, the controller binding and the
  Start background's render internals stay in `src/`.
* `WpContextMenu` and `WpContextMenuArea`: the Windows Phone 8.1 hold menu,
  as in the app list. It opens full-width under or over the held item with
  the 8.1 `MenuFlyout` look and motion, while the page behind recedes to
  0.94 and dims (Windows Phone Toolkit `ContextMenu`). Portrait only.
* `WpStartTurnstile`: a tile cut by the bottom or right screen edge now
  leaves with the lowest whole row instead of ahead of it. The stagger is
  measured from the lowest, rightmost fully visible tile. Against three
  emulator launches, the exit's fall time (first tile gone to last tile
  gone) drops from about 295 ms to 200 ms; native is 160–195 ms.
* `WpCycleTileContent.frameAspectRatio`: a cycle tile whose images are
  wider or taller than the tile pans each image slowly across the tile, as
  the WP8.1 Photos and Music tiles do (#130). Overscan, inset and pan speed
  are fitted from one emulator sample and stay provisional.
* Live tiles are exported from `wp_components.dart`: `WpLiveTile`,
  `WpLiveTileController`, `WpLiveTileScheduler` (one tile animates at a
  time), the flip, cycle, iconic, notification-queue and People templates,
  their content types, and `WpStartBackground`.
* Start edit mode is exported: `WpStartEditScope` and
  `WpStartEditController`, and `wpStartReflow` with `WpStartSlot` and the
  `WpStartChange` family (pin, unpin, resize, move, set columns), plus
  `wpStartNextSize` (medium → small → wide → medium).
* `WpTileGrid` animates keyed placements (470 ms, exponential ease out) and,
  below a `WpStartEditScope`, recedes the other tiles to 0.833 scale and 0.6
  opacity around the lifted tile, with hold-then-drag moves reported through
  `onChange`. A shrink leaves holes within a row and collapses rows it
  empties; a grow pushes later tiles down; a same-size drop swaps. These are
  fitted from WP8.1 emulator edit-mode recordings
  (`start-screen-interactions-02`); other changes follow a provisional rule.
* `WpStartTurnstile`, `WpStartTurnstileItem` and
  `WpStartTurnstileController`: the Start page tile-launch and return
  transition. Every tile turns about one shared hinge left of the page, seen
  with one perspective centred on the page; lower rows and right columns
  leave first and the tapped tile last. Fitted from emulator recordings and
  the Windows Phone Toolkit (`research/start-screen/turnstile-01`). Timing
  values are provisional until a faster capture.
* `WpTile` edit buttons match WP8.1 Start: centred on the settled tile's
  top-right (unpin) and bottom-right (resize) corners, 42 units across; the
  unpin glyph is a slashed pushpin and the resize glyph is a single arrow
  naming the next size (medium ↖, small ↘, wide ←). Measured from emulator
  edit-mode recordings (`start-screen-interactions-02`); the earlier offsets
  were read from a tile still lifted under the finger.
* `WpTileSize` (small, medium, wide) is exported, with its Start grid spans.
* `WpTile.size` places the edit affordances at the tile's corners for small
  and wide tiles. The default, medium, is unchanged.
* `WpTilePlacement.sized` and `WpTilePlacement.key`, so tiles keep their
  state when placements are reordered.

## [2.4.0] 8 December 2026.

* `WpSlider` now matches the native Windows Phone Slider within the
  wpfidelity tolerances (`wpfidelity check slider` exits 0):
  * The thumb jumps to the finger on press instead of on release (or after
    Flutter's 100 ms tap timeout).
  * Drags start once a move reaches 22 px from the press point
    (`WpSliderGeometry.dragThreshold`). The thumb follows from the next move,
    then in steps of at least 2 px (`WpSliderGeometry.dragStep`). Before, it
    used Flutter's 18 px touch slop and moved 1 px at a time.
  * The slider claims the pointer on press, as the native control does, so
    an enclosing scrollable no longer takes a drag that starts on it.
  * New `@visibleForTesting` `WpSlider.trackKey` and painter geometry
    getters for the probe.

* `WpToggleSwitch` now matches the native Windows Phone Toolkit ToggleSwitch
  within the wpfidelity tolerances (`wpfidelity check toggle-switch` exits 0;
  zero differing non-text pixels against emulator stills):
  * Template layout: 12,5,12,42 padding; header and label margins; switch
    bottom-aligned 11 px from the right. The control is now 111 px tall
    instead of 76.
  * Segoe WP text metrics: line height 1.33 with no letter spacing.
  * Header in Segoe WP 20 at 60% white; label in Segoe WP Light 32, white.
  * Disabled state at 0.3 opacity with a white fill.
  * Check transition is linear over 50 ms (it was exponential ease-out,
    which the template never specified).
  * Drags follow the finger 1:1. Any drag off the starting edge toggles, and
    the thumb animates from where it was released (Toolkit
    `ToggleSwitchButton`).
  * New `@visibleForTesting` keys and painter geometry getters for the probe.

* Keep `WpStaggeredSceneTransition` surface-agnostic: callers now own grid or
  list ordering and choose the transform origin explicitly when needed.
* Remove the Start-grid-specific exit and entry order helpers from the shared
  transition API; its neutral transform-origin default is now center.

## [2.3.0] 30 August 2026.

* Add opt-in reusable Start tiles, explicit tile grid, app-list rows and surface,
  alphabet jump grid, two-surface lateral navigation, and staggered 3-D scene
  transition through `wp_components.dart`.
* Keep Android home-role integration, installed-app discovery, intents, ordering,
  persistence, and live-data scheduling outside the package API.
* Add keyboard/semantic behavior, controlled tile edit callbacks, proportional
  WVGA geometry, and reduced-motion handling.
* Add a runnable launcher-component composition example and deterministic native
  emulator comparison tooling. Held-out static geometry has zero measured edge
  error; four held-out lateral commit/cancel directions pass the capture-bounded
  trajectory and exact outcome/separation gates.

## [2.2.0] 29 August 2026.

* Add opt-in experimental Application Bar, Panorama, ToggleSwitch, Slider,
  ProgressBar and TiltEffect components through `wp_components.dart`, with a
  separate interactive example gallery.
* Add source-backed Windows Phone geometry and native WP8.1 emulator fixtures.
  Slider, ProgressBar and TiltEffect include repeated measurement, held-out
  input replay and an independently recaptured post-freeze Tilt confirmation.
* Add keyboard and accessibility behavior, controlled state, and reduced-motion
  fallbacks for the new micro controls.
* Publish the micro-control measurements, media, integrity limits and reusable
  analysis/replay tools on the research site.
* Preserve the existing Pivot entrypoint and APIs.
* Refresh the example Android toolchain to AGP 9.1.0, Gradle 9.3.1, Kotlin 2.4.0
  and Java 17 so the gallery builds on current Flutter stable.

## [2.1.0] 28 August 2026.

* Add `WpPivotView`: complete Pivot layout, cyclic headers, release-time selection,
  separate content exit/entry, gesture cancellation, keyboard navigation and
  reduced-motion support.
* Add configurable `PivotMotion` and bundled OFL-licensed Selawik fonts.
* Support swipes across the title, headers and content, with 51 recorded native
  selection traces covered by regression tests.
* Replace the example's PageView synchronization with the full control.
* Add a native WP reference app, timestamped evidence collection, image tracking,
  Flutter input replay, comparison video generation and recorded-input regressions.
* Add an opt-in release-web runtime probe and timing-alignment validation for
  comparisons. Measurements use the WP8.1 emulator; Lumia hardware validation
  remains pending, and Selawik is not identical to Segoe WP.
* Preserve the existing header-only `WpPivot` and controller API.
* Declare Flutter 3.22 / Dart 3.4 as the minimum supported SDKs for the new APIs.
* Refresh package documentation and exclude repository research, media and capture
  tooling from the package archive while retaining the library, fonts and example.

## [2.0.0] 21 August 2026.

* **BREAKING**: Replaced the GlobalKey-based API with a `PivotController`
* `WpPivot` now accepts an optional `controller`; selection can be driven and observed externally
* Migrated to Dart 3, current Flutter stable APIs and lint set
* Fixed app bar height mismatch that caused a silent RenderFlex overflow

## [1.0.0]

* Null-safe release

## [0.0.2] 22 August 2020.

* Minor tweaks to adhere to dart conventions

## [0.0.1] 22 August 2020.

* A flutter package implementing Windows Phone style pivot tab bar
