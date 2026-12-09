# People wide layout, People cell turn and Cycle slide (WP8.1 emulator)

Evidence for the People placeholder and photo-placement changes (section 1)
and the People turn and Cycle slide curves (sections 2 and 3 from 16 fps frames; sections 5 and 6 from 60 fps video, which supersede them). Frames are not in git: lossless 480x800 PNGs with a host
timestamp per grab, from the Glance XDE bridge, in
`artifacts/start-screen-interactions-02/runs/capture/` of the working repo:
`live_tiles_people_wide_rest-01`, `live_tiles_people_wide_flips-01`,
`live_tiles_photos_wide-01` (notes: `runs/analysis/live_tiles_wM-01/NOTES.md`).

## Limits

- **Frame rate.** 59-67 ms per frame while moving (about 15-17 fps), and a
  grab shows the screen somewhere in its window, so each time is +-30 ms. The
  plan's evidence rules say this rate qualifies behaviour and geometry, not
  timing. Every constant stays `provisional`.
- **`ddagrab` was not usable** for the first captures (NOTES.md), so sections
  2 and 3 are 16 fps. It was usable later (the screensaver had been blocking
  it, very likely): sections 5 and 6 use 60 fps captures and replace their
  constants.
- **People with only 2-3 contacts was not captured** (the fixture can only
  add all nine or none).

## 1. Wide People layout

- The tile is 432x210 at 480 px width: **six columns by three rows of 72x70
  cells**, as `PeopleMosaic` assumed. Frames show 1x1 photo cells and 2x2
  photo cells together (a 144x140 photo with the fiducial digits grid is in
  `live_tiles_people_wide_flips-01/frames/001098.png`).
- **Placeholders are three tints**, not one: `3e65ff` (the accent), `6e8bff`
  and `9eb2ff`, which are 25 % and 50 % of the way from the accent to white
  (the package blends with truncating integer arithmetic, which gives
  them exactly; `Color.lerp` rounds a level away, and differently between
  Flutter versions). The package drew all of them in the
  flat accent. After the photos leave (about 22 s), the rest state is:

  | row | c0 | c1 | c2 | c3 | c4 | c5 |
  |---|---|---|---|---|---|---|
  | 0 | 6e8bff | 9eb2ff | 6e8bff | 3e65ff | 3e65ff | 3e65ff |
  | 1 | 3e65ff | 3e65ff | 9eb2ff | 6e8bff | 3e65ff | 3e65ff |
  | 2 | 6e8bff | 9eb2ff | 3e65ff | 9eb2ff | 9eb2ff | 6e8bff |

  Over the rest and flip sessions all three tints are common (the pixel
  histogram of the flips session has them at about a third each).
- **Photos are scattered among placeholders.** Rest frames with the nine
  marker photos show, with P a photo and T a placeholder (the "People" label
  is in the bottom-left cell): `TTPTPP / TTPTTP / PTTTPP` (41 frames),
  `TTPTPP / PTPTTP / PTTTPP`, `TTPTPP / TTTTTP / PTTTPP`: the bottom row has
  photos too. The package handed photos out in reading order, so with nine
  photos in fifteen cells the whole bottom row was empty, which is the solid
  block the user reported. Now a seeded permutation of the cells decides
  which cells get photos.
- **Unknown:** how the native tint and photo cells are chosen (the package
  uses the seed); the 2x2 positions; the tints on a dark theme.

## 2. People cell turn (87 single-cell turns, wide tile; 16 fps, superseded by section 5)

Method (`fits/fit_transitions.py ... flip`): for each of the 18 cells, the
number of non-black pixels down the cell's centre column is its visible
height (of 70 px). A turn is a run of frames below 68 px with a minimum under
25 px. Perspective changes the height only at second order (about 0.1 % at
-0.001), so height is `70 |cos(angle)|`. One shared curve is fitted with one
free phase per turn, which is what gives sub-frame resolution at 16 fps.

- Typical sequence (ms from the first frame below full height, heights):
  `0:65, 55:39, 116:0, 175:29, 233:47, 294:58, 346:63, 390:65, 444:68, 503:69, 566:70`.
- **Closing is fast (about 135 ms to edge-on), opening is slow** (about 400
  ms more). The 400 ms symmetric flip assumed before leaves 7.60 px rms.
- **No overshoot seen:** the height rose monotonically after edge-on in all
  87 turns. An overshoot of a few degrees would move the height by under a
  pixel, so it can't be excluded. The "spring" is the long exponential tail.
- **Fit:** one curve turns the cell through 180 degrees, the face changes at
  edge-on. The curve is Silverlight `ExponentialEase`, EaseOut (the repo's
  `SilverlightEasing.exponential`), `(1 - e^(-n x)) / (1 - e^(-n))`:

  | exponent n | best T (ms) | rms, all 87 | rms, fit on 58 | rms, held-out 29 |
  |---|---|---|---|---|
  | 3 | 650 | 1.60 px | 1.59 | 1.61 |
  | **4** | **800** | **1.54 px** | 1.53 | 1.56 |
  | 5 | 950 | 1.50 px | 1.49 | 1.52 |
  | 6 | 1150 | 1.57 px | 1.57 | 1.57 |

  (The held-out set is every third turn; the T grid is 50 ms.) The held-out
  error equals the fitting error, so the fit generalises across turns.
  Duration and exponent trade off along a ridge, because the tail ends below
  the pixel grid: they are not separately identified. n = 4 with 800 ms is a
  pick on the ridge. The visible turn ends about 550 ms in on all of them.
- **No definition found.** Searched: the Windows Phone SDK 8.0 and 8.1
  XAML on this machine (theme resources and control templates only, no tile
  motion) and the Toolkit storyboards kept under `research/` (turnstile page
  transitions, not tiles). The shell's own tile motion is not defined in any
  of them. The ease family is the same one the package already uses for the
  shell's moves; the exponent and duration are fitted.
- **Not covered:** whole-tile flips (`WpFlipTileContent`) keep
  `flipDuration`, `flipOutCurve`, `flipInCurve`; the native flip tile is not
  measured here. 2x2 cell turns were not separated out.

## 3. Cycle slide (14 slides, wide Photos tile; 16 fps, superseded by section 6)

Method (`fits/fit_transitions.py ... cycle`): for each frame near a slide,
the position `s` of the seam (the new image's top edge below the tile top) is
found by matching the frame's rows below `s` to a rest frame 1.3 s later. The
whole stack moves up together, so `s = 210 (1 - f(t))`.

- Typical seam positions at about 65 ms steps: `170, 82, 46, 26, 16, 8, 4, 2`
  px. No overshoot: the seam never moved back.
- **Fit**, Silverlight `ExponentialEase` EaseOut; the current model (300 ms
  ease-out) leaves 6.84 px:

  | exponent n | best T (ms) | rms, all 14 | rms, fit on 9 | rms, held-out 5 |
  |---|---|---|---|---|
  | 5 | 550 | 1.70 px | 1.72 | 1.65 |
  | **6** | **650** | **1.58 px** | 1.64 | 1.47 |
  | 7 | 750 | 1.50 px | 1.57 | 1.38 |
  | 8 | 850 | 1.48 px | 1.54 | 1.36 |

  Same ridge. n = 6 is the pick because the package already uses exponent 6
  for the shell's other exponential moves (`editPlacementCurve`); the data
  can't separate 6 from 8. The seam is within 4 px of its rest 440-480 ms in
  on all of them.
- Other findings from NOTES.md: the wide cycle period is 12.3 s (14 slides,
  5.5 s to 165.4 s), then a pan for about 7 s and a hold of about 4.9 s.
  `WpLiveTileMotion.cycleInterval` (12.75 s, medium) is unchanged. The medium
  slide and the old image's own motion are not separately measured.

## 4. Cycle slide: no gap between the old and the new image

A phone check of 2.8.2 saw the old image leave an accent-coloured gap about a
third of the tile tall for about 50 ms before the new image arrived. Does
WP8.1 do that?

**No.** Native pushes edge to edge: the new image's top edge follows the old
image's bottom edge with nothing between them.

- `live_tiles_photos_wide-01`, frames 62, 63 and 64 (the first slide, 5.54,
  5.61 and 5.68 s): the old image on top, the new one directly under it, with
  no band between them at any of the three.
- `fits/cycle_gap_check.py <capture folder>` looks for a run of flat-coloured
  rows (standard deviation under 3 across the tile) in the 187 saved frames
  within 0.15 s before to 0.9 s after each of the 14 bursts, on the tile's
  rows that are on screen (600-799). **No frame has one**: the longest run is
  0 rows. (Over 600-807 the longest is 8, the black rows below the 800 px
  screen edge.)
- Limit: each frame is 59-67 ms, so one slide catches a 50 ms gap in about
  80 % of its phases. None of the 14 shows one, and that is what rules out a
  gap that is always there, not one that sometimes is. The frames are not
  timing-qualified (see above).
- The S0 spike frames (`s0_pin_cycle`, about 8 fps, medium) were not used:
  their saved frames show the tile-entry animation, not a slide. S1 is the
  People tile. Neither is published.

**Why 2.8.2 had one anyway.** The slide's geometry was already edge to edge
(the two faces move as one plane, with no space between them). But the
incoming face was built on the slide's first frame, so an `Image` in it had
not decoded yet and painted nothing: the tile's background showed where the
new image belongs, for the first frames of the slide, as long as the decode
took. This reproduces without any custom `frameBuilder`
(`test/live_tile/cycle_incoming_test.dart`): at 0 ms of the slide the
incoming `RawImage` has no image, on master, and the geometry is edge to
edge. The old image's travel is what the gap measures (45 % of the tile after
66 ms, 66 % after 116 ms), so the report's "a third" fits when the slide's
start is a frame or two before the first visible movement. That is a
reconstruction: the phone app's frames are not in this repository, so it is
unconfirmed until re-checked.

**Fix.** At rest, a cycle tile builds its next face off-screen and hidden
(`Offstage`, no face key, no pan of its own), so the images load during the
hold. The slide then builds the face for real and finds them in the image
cache. Content that does not go through `ImageCache` (a network image with
its own cache, a `FutureBuilder`) gets no help.

## 5. People cell turn at 60 fps (118 turns, wide tile)

Capture: `live_tiles_people_wide_60fps-01`, `ddagrab` of the XDE display,
lossless, 240x400 (half scale: phone px = 2 x capture px), 17 ms median
between frames (99.9 % of the intervals in the motion under 21 ms); the
capture pane's notes are `runs/analysis/live_tiles_60fps-01/NOTES.md`. The
emulator renders these animations at 60 fps, and every rendered frame is
captured. 129 single-cell turns; 118 remain after dropping turns that overlap
another turn in an adjacent cell (possibly one 2x2 turn) or that contain a
second turn.

Method (`fits/fit_60fps.py people` and `people-height`): per frame, the cell's
upper and lower edge from the row brightness (sub-pixel), and its height.
Fits use `wpfidelity track` (vsync clock: one phase per turn and a tick
assignment per frame; the model is the package's, one curve through 180
degrees, the face changing at edge-on). **A strict 60 Hz tick per frame is not
enough.** The emulator sometimes shows a frame one tick ahead of its
timestamp (for a stretch of frames), which at the cell's closing speed of
about 10 phone px per frame is a 5 px miss: with strict ticks the slides below
fit at 4-5 px, with the tool's tick assignment at about 1 px.

- **Landmarks** (63 clean turns, medians and 10-90 % spread, ms, relative to
  edge-on, from the heights and independent of any curve): 90 % height to
  edge-on 106 (88-111); then open 10 % after 16 (8-19), 50 % after 87
  (78-90), 90 % after 248 (237-265), within 1.4 % after 415 (392-447). Edge-on
  is 124 ms after the first visible change (119 by the opening line, 130 by
  the closing line).
- **Fit on 15 turns, 4 held out** (the tool): ExponentialEase out, exponent
  3.49, 742 ms, 0.54 phone px rms (0.42-0.54 on the held-out turns). Power
  and Back ease fit worse (BackEase chooses amplitude 0: no overshoot;
  0.69 px against 0.54 px).
- **Frozen shapes on 30 other turns** (phone px rms of the cell's edges, one
  phase per turn):

  | shape | rms |
  |---|---|
  | **#175: exponent 4, 800 ms** | **0.61** |
  | exponent 3, 670 ms | 0.46 |
  | exponent 3.5, 745 ms | 0.46 |
  | **exponent 4, 845 ms** | **0.42** |
  | exponent 5, 1030 ms | 0.42 |

- **On the cell's visible height, all 118 turns** (`people-height`, one phase
  per turn and a tick offset of -1, 0 or +1 per frame): #175 1.36 px, exponent
  4 with 845 ms 1.16 px (held-out third 1.30 and 1.05), exponent 3.5 with 745
  ms 1.19, exponent 5 with 1030 ms 1.18, exponent 6 with 1225 ms 1.20.
- **A ridge**, as before: exponent and duration trade off, because the tail
  ends below the pixel grid. The pick is the exponent #175 had with the
  duration that matches the measured landmarks: exponent 4, 845 ms puts
  edge-on at 147 ms, 90 % open 245 ms later and within 1.4 % of open 417 ms
  after edge-on (measured 248 and 415). 745 ms with exponent 3.5 gets 237 and
  391.
- **"Too slow"?** The capture pane's first look (edge-on at about 150 ms,
  still by 450-500 ms) matches #175's curve: the 800 ms was never the visible
  length. The visible turn ends about 540 ms after the first visible change
  whichever pair is picked. The fit changes the nominal duration by 45 ms and
  lowers the error from 0.61 to 0.42 px. It does not make the turn faster.
- **No overshoot**: the opening height never falls back and BackEase fits
  amplitude 0.

## 6. Cycle slide at 60 fps (8 slides, wide Photos tile)

Capture: `live_tiles_photos_wide_60fps-01`, same recorder; 8 slides.

Method (`fits/fit_60fps.py slide`): per frame, how far the old image has moved
up (the seam), found by matching the frame's rows against the last frame
before the slide (the old image is still while it leaves): each row that
matches earns a reward and the rest count as the new image, the seam only
moves up, and the position is refined to a fraction of a row. The old image
matches to 0-2 grey levels at the right shift and to about 9 at a wrong one.
Slides 2 and 6, and 3 and 7, trace almost the same values: slides start on
the same vsync phase, so the time resolution is a tick (17 ms) and the tick
assignment above matters.

- Seam positions of slide 7, phone px, one frame apart: 23, 53, 79, 102, 121,
  138, 152, 164, 175, 184, 192, 199, then 204, 206, 208, 210: about 2 px per
  frame at the end.
- **Fit** (`wpfidelity track`, vsync clock, three different pairs of slides
  held out; slide 1 is rejected by the gap rule, one missed refresh of 33 ms
  inside it). Train rms 0.9-1.1 phone px for every one of these:

  | family | train rms | duration | notes |
  |---|---|---|---|
  | PowerEase out | 0.95-1.04 | 316-349 ms | power 2.99-3.37 |
  | **CubicEase out** | 0.97-1.05 | 317 ms | the integer power |
  | ExponentialEase out | 1.01 | 221 ms | exponent 2.0 |
  | cubic-bezier | 0.93-1.00 | 271-286 ms | unstable parameters |
  | BackEase out | 0.97-1.05 | 317 ms | amplitude 0: no overshoot |

  The landmarks barely move between splits and families: **10 % at 11 ms, 50 %
  at 64-65, 90 % at 168-173, 10-90 % span 157-162 ms**. Held-out rms (phone
  px): 2.2 and 1.2; 1.4 and 2.3; 1.9 and 0.7.
- **Before and after**, all 8 slides, frozen shape, one phase per slide, the
  same machinery: **#175 (exponent 6, 650 ms) 9.89 phone px rms; cubic out,
  320 ms 1.53 px**. The capture pane's quick look (half way at about 100 ms,
  done by about 320 ms) fits: half way at 65 ms from the fit's clock start,
  which sits a frame or two before the first visible movement.
- Not met: the tool's own acceptance (rms 1 and max 2.5 capture px on every
  held-out slide) is missed on some splits (held-out max 2.5-2.7 capture
  px), and one split warns that the tick period implied by the timestamps
  (15.8 ms) disagrees with 16.7 ms. The shape is stable, the error is the
  emulator's tick staleness, and the constants stay provisional.
- **Why #175 was so slow** (a reading, not shown): at 16 fps the first 250
  ms of the slide are three or four frames, and a long-tailed exponential
  fits those with a long duration; at 60 fps the motion is cubic-like and
  done in about 250 ms.
- Overshoot: BackEase chooses amplitude 0, and the seam never moves back.

## What would turn these into `measured`

The 60 fps captures qualify timing by the plan's frame-rate rule, but the plan
names the Lumia as the timing authority (the emulator's rendering is not
device timing), and `measured` needs a tracked reference pack under
`research/packs/` (`wpfidelity capture`), with three repeats, r03 held out and
gate 2 (the native calibration page) passed. None of that exists for live
tiles, so every constant stays `provisional`. The scripts in `fits/` read the
capture folders (give the `runs` path and a scratch directory) and write
nothing into the repository. `fit_60fps.py` needs numpy and ffmpeg.
