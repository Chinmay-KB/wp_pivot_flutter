# Native WP8.1 live tiles fixture

A Windows Phone **Silverlight 8.1** app for the WP8.1 WVGA 480×800 emulator.
It began as the minimum app the live-tile spikes S0, S1, S3 and S4 needed
(#125, #126) and is now the E2 fixture (#136; plan, *Evidence plan*): every
template pinned and sized on Start (C1), marker art checked for RGB565 and
downscale, and a calibration stage for the tracker's gate 2 (#128).

**Status: built, not run.** Both variants build. Nothing added in #136 has
been run on the emulator yet; the `capture` pane does that (#127). Each claim
below says whether it was checked, and how.

It targets 8.1, not 8.0, so the WinRT tile APIs (`TileUpdateManager`,
`BadgeUpdateManager`) compile in. A Silverlight 8.1 build also needs a
`Package.appxmanifest` next to `WMAppManifest.xml`; without it MSBuild stops
with `APPX1501`.

## What it does

`MainPage` is a fixed grid of buttons (two columns of 240 px; rows 0–7 are
80 px from y = 0, rows 8 and 9 are 56 px at y = 640 and 696), a status line at
y = 752 that shows the last result or exception, and four thumbnails of the
generated art beside it, so a blank tile can be told apart from a broken PNG.
Rows 0–7 are unchanged since #125, so the spike scenarios still apply.
`check_fixture.py` reads the XAML and checks every scenario tap against these
centres. Every action is logged three ways:
- the status line on the page;
- `actions.csv` in isolated storage (`t_ms,utc,name,detail`), appended
  before and after each call, so a call that leaves the app (`ShellTile.Create`)
  is still on record;
- the FidelityProbe (`probe.Mark`), attached to the page with the instance
  `Root`.

| button (tag) | centre (x, y) | call |
|---|---|---|
| pin flip (`pin_flip`) | 120, 41 | `ShellTile.Create(?tile=flip, FlipTileData, supportsWideTile: true)` |
| pin cycle (`pin_cycle`) | 360, 41 | `ShellTile.Create(?tile=cycle, CycleTileData)`, nine images C1..C9 |
| pin iconic (`pin_iconic`) | 120, 121 | `ShellTile.Create(?tile=iconic, IconicTileData)`, count 0, three wide lines |
| unpin all (`unpin_all`) | 360, 121 | `Delete()` on every secondary tile |
| update flip (`update_flip`) | 120, 201 | `Update` with the other art set (F/B ↔ F2/B2) |
| update cycle (`update_cycle`) | 360, 201 | `Update` with the images reversed (9..1 ↔ 1..9) |
| update iconic (`update_iconic`) | 120, 281 | `Update` with count + 1 and a new first wide line |
| primary count (`count_primary`) | 360, 281 | primary tile `Update(new FlipTileData { Count = n })` |
| add contacts (`contacts_add`) | 120, 361 | nine `ContactStore` contacts "Marker P1".."Marker P9" with marker photos and a fictitious 555 mobile number (People hides contacts without a phone number by default) |
| clear contacts (`contacts_clear`) | 360, 361 | deletes the app's contact store |
| queue (winrt) (`queue`) | 120, 441 | `TileUpdater.EnableNotificationQueue(true)` and five text notifications Q1..Q5 |
| badge (winrt) (`badge`) | 360, 441 | `BadgeUpdater.Update(<badge value='7'/>)` |
| peek (winrt) (`peek`) | 120, 521 | `TileSquare150x150PeekImageAndText01` + `TileWide310x150PeekImage01` on the primary tile |
| clear (winrt) (`clear_winrt`) | 360, 521 | `TileUpdater.Clear()`, `BadgeUpdater.Clear()` |
| update+exit (`update_flip_exit`) | 120, 601 | `update_flip`, then `Application.Terminate()`, so Start is on screen right after the `Update` |
| regen art (`regen_art`) | 360, 601 | regenerates every PNG |
| calib flip 300 (`calib_flip_300_lin`) | 120, 668 | calibration stage: flip, 300 ms, linear |
| calib flip 600 (`calib_flip_600_cubic`) | 360, 668 | calibration stage: flip, 600 ms, cubic in-out |
| calib slide 300 (`calib_slide_300_lin`) | 120, 724 | calibration stage: slide, 300 ms, linear |
| calib slide 600 (`calib_slide_600_cubic`) | 360, 724 | calibration stage: slide, 600 ms, cubic in-out |

Launch URI driving: `/MainPage.xaml?action=<tag>` runs that action once
after navigation (for example from a secondary tile URI or a deep link).
**Untested so far**: the spikes drove every action by tapping the buttons.
The secondary tiles open `/MainPage.xaml?tile=<kind>`, which is logged.
As far as we know `ShellTile.Create` must be called from a foreground user
action; that is also untested here, and the pins were always button taps.

## Marker art

Generated at first launch into `isostore:/Shared/ShellContent/` by
`MarkerArt.cs`, a self-contained RGBA PNG writer (Silverlight has only
`SaveJpeg`). `MarkerArt.All()` is the single list of files: the page writes
them and `art_check/` writes the same files on the host. The version marker
is `art-v3`; changing any art means bumping `ArtVersion`, or an installed app
keeps the old PNGs. Cycle, People and icon art uses channel values 0x00, 0x80
or 0xF8 only (white ink is 0xFF).

**Flip faces follow the tracker's input rules** (`track.py`: tile coverage
from R, front or back from B): every opaque pixel has R = 0xF8, and B = 0 on a
front or 0xF8 on a back. All content is in G, at four levels (0x00, 0x52,
0xA4, 0xF8). Per face the background takes one level and the other three are
the ink (also the top left fiducial), the top right and the bottom left
fiducial; there is no bottom right fiducial, so orientation is the three
distinct corners. (art-v2 had `Back` = `#0000F8`, which has R = 0 and so read
as empty background, and white and cyan content that put B on fronts.)

Medium and wide faces have:
- a solid background colour;
- corner fiducials, so orientation and mirroring are readable: cycle and
  People faces have top left white, top right yellow, bottom left cyan, bottom
  right black; flip faces see above;
- white lines dividing a 3×3 grid, with the digits 1..9 in the cells; the
  centre cell shows the face label instead of 5. A digit in a corner cell is
  moved sideways when it would touch the corner fiducial (on square faces it
  did, in art-v1).

**Small faces** (159 px source) and **People photos** (336 px source, drawn in
70 px and 140 px cells, S1) have no grid or digits: at their display
scale their strokes would be about 1 px. They carry fiducials a quarter
of the width, inset from the tile edge, and one large centre label instead.

| file | size | label | colour |
|---|---|---|---|
| `flip_front_s/m/w.png` | 159², 336², 691×336 | F | `#F80000` |
| `flip_back_m/w.png` | 336², 691×336 | B | `#F800F8` |
| `flip_front2_*`, `flip_back2_*` | as above | F2, B2 | `#F8F800`, `#F8F8F8` |
| `cycle_1..9.png` | 691×336 | C1..C9 | nine colours, see `MarkerArt.CycleColours` |
| `cycle_s.png` | 159² | CS | `#800000` |
| `icon_m.png`, `icon_s.png` | 202², 110² | I | white on transparent (iconic icons are masks): hollow-bottom-right corner blocks and a big I |
| `people_1..9.png` | 336² | P1..P9 | contact photos, `MarkerArt.PeopleColours`; small-face layout |

The sizes are the WP8 tile image sizes (small 159, medium 336, wide 691×336;
iconic 110 and 202).

### What `art_check/art_check.py` checks (run, passes)

`python art_check/art_check.py` compiles `art_check/ArtDump.cs` with
`MarkerArt.cs` (the C# compiler from MSBuild 14, or `CSC`), writes all 31
PNGs and checks, with Pillow:
0. **Tracker rule.** Every pixel of a flip face has R = 0xF8 and B = 0 (front)
   or 0xF8 (back), and each flip face has exactly four colours. (Verified to
   fail when a front is given a different colour.)
1. **Palette.** Within each group (flip, cycle, People, icon) the colours
   stay at least 64 apart (8-bit RGB distance) after RGB565, truncated or rounded, at ×1.0 and at ×0.8 (the
   cycle template draws images about 20 % darker). Worst pair: 65 at ×0.8,
   81 at ×1.0 (the flip G levels). The 29 colours overall are not all
   64 apart across groups; a Start frame holds one template per tile.
2. **Required colours.** Every face contains its background, ink and
   the fiducials, each at least 64 from the background. This found a real
   defect: in art-v1 the P7 background was the fiducial yellow, so the yellow
   fiducial was invisible. P7 is now grey `#808080`.
3. **Stroke width.** No ink stroke is thinner than 2 px at the display
   scale (0.625; icons 0.5; People photos 0.2). In art-v1 the digits touched the corner fiducials on square faces
   (strokes of 1 px) and the icons were too thin.
4. **Downscale.** After a box downscale and RGB565, every required colour is
   still present as an exact pixel.

**Cycle on medium shows a window, not the whole image** (S0, `s0_resize`): a
691 px image is drawn at about 0.94 scale (S0), showing a window of about 224×224 source px, the
centre of the image, so the corner fiducials of a cycle image are never
visible on a medium tile; only the centre column and the horizontal grid
lines are. Whether the tracker needs fiducials inside that window is its
decision; this art does not put any there. Wide shows the full image.

The display scale is 0.625 (336 px drawn as 210 px; measured for medium and
wide in S0). People photos use 0.2 (70 px cells, S1). **Assumed, not
measured:** the same 0.625 for the small faces (159 px → 99 px), and 0.5 for
the iconic icons (one frame, `s0_resize`, shows
the 202 px icon about 105 px wide). The checker tests the art as designed;
nothing has yet compared it with a real capture. RGB565 truncation versus
rounding on the Lumia is unknown; the 64 distance margin covers both.

## Build and variants

`build.ps1` (MSBuild 14, Windows Phone 8.1 SDK) produces
`bin/Release/LiveTilesReferenceMpn.xap`. `build.ps1 -Wns` builds the same
source with `NotificationService="WNS"` as a separate app,
`bin/Wns/Release/LiveTilesReferenceWns.xap`, for spike S3. The WNS manifest
is staged as `obj/Wns/manifest/WMAppManifest.xml`, because the XAP must carry
it under that name.

| variant | manifests | ProductID |
|---|---|---|
| MPN (default) | `Properties/WMAppManifest.xml`, `Package.appxmanifest` | `339bb894-089c-46cf-9984-1a2b85c626c3` |
| WNS | `Properties/WMAppManifest.Wns.xml`, `Package.Wns.appxmanifest` | `6765cc08-b89b-4c0f-8263-bc942cf4ca37` |

Project GUID `29d398ed-fc3b-4bd2-ba6e-74a69b2a1bd9`. The variants use
separate `obj/<variant>/` folders. `bin/` and `obj/` are git-ignored. The
icon is the repository's own fixture icon. No platform source, font, binary
or Microsoft artwork is committed.

## Calibration

The tracker's gate 2 (#128, plan, *Validation gates*) needs a native motion
whose true state is known, filmed through the real capture path. The
calibration stage is that: tap one of the four `calib_*` buttons and a black
stage covers the page with one 210 px square (the medium tile size on a 480
wide screen) at (135, 295), drawn from the same marker PNGs as the tiles.
After a 750 ms rest it animates, then rests 750 ms again.

| tag | what moves | duration, easing |
|---|---|---|
| `calib_flip_300_lin` | `PlaneProjection` flip: front `flip_front_m` rotates 0→90° about the X axis through its centre, then back `flip_back_m` −90°→0°; half a turn, back not mirrored | 300 ms, linear |
| `calib_flip_600_cubic` | the same flip | 600 ms, cubic in-out |
| `calib_slide_300_lin` | `flip_front_m` slides out upward 0→−210 px while `flip_back_m` slides in from +210→0 px, clipped to the square (the cycle template's push, S0) | 300 ms, linear |
| `calib_slide_600_cubic` | the same slide | 600 ms, cubic in-out |

The pose is set from the UI thread in `CompositionTarget.Rendering` (no
storyboard), so the commanded value of every tick is known exactly. Three
records of that value (not independent: they share the commanded value, and
differ in how they reach the analysis):
1. `probe_events.csv`: `calib_start` (parameters), one `calib_tick` per tick
   (`i`, `anim_ms`, `phase`, `p`, and for the flip `face`, `theta`,
   `rotation_x` and the raw `PlaneProjection.ProjectionMatrix`
   as `pm`; for the slide `old_y` and `new_y`), then `calib_end`. Times are
   the probe's guest clock.
2. **The code strip**, a row of twelve 16 px squares at x = 28 + 20·bit,
   y = 28: the tick index, Gray-coded, white = 1, black = 0, least significant
   bit on the left. It is set in the same pass as the pose, so each captured
   frame names the tick it shows without any host clock.
3. `probe_values.csv`: the probe tracks `translate_y` of `Root/SlideOld` and
   `Root/SlideNew` itself (both have a `TranslateTransform`). It does not
   track `PlaneProjection`, which is why the flip relies on 1 and 2.

The probe files are written when the stage ends (`probe.Save()`) and on exit,
so the scenarios are flagged `probe_export`. t0 is `injection` (the tap). When
the stage ends it collapses, so later taps reach the buttons again. Scenarios
tap the buttons; the page's `?action=calib_*` launch path is not used,
because without input the probe rebuilds its rest tree on every tick.

### Gate-2 recipe (`track.compare_to_probe`)

- **Flip:** feed the probe series `theta` (0→180, continuous), **not**
  `rotation_x`: `rotation_x` jumps from +90 to −90 when the back face takes
  over. Pass `value_start=0, value_end=180`. `rotation_x` is the applied value;
  `theta` is the one to fit.
- **Slide:** `probe_values.csv` logs only changes, so it has no rest sample
  before the move. Use `old_y` from the `calib_tick` rows (they include the
  rests), or pass `value_start=0, value_end=-210` with the `Root/SlideOld`
  series.
- **Clock:** rebase each repeat's probe times to that repeat's own
  `calib_start` mark (or `input_started`) before comparing, because the guest
  clock restarts with every launch.

**Built, not run.** Unknown until a capture shows it:
- **the order of the two Rendering handlers.** This page subscribes its own
  handler in the constructor, before the probe subscribes (after load), on
  the assumption that handlers run in subscription order. If so, the probe
  reads `translate_y` after this handler set it, in the same tick as the
  `calib_tick` row. If `probe_values.csv` lags `calib_tick` by one tick, the
  assumption is wrong and the slide's probe truth is one tick late;
- whether the pose set in a tick reaches the screen in the same frame as the
  code strip (this is what the calibration measures);
- the PlaneProjection perspective and the `ProjectionMatrix` convention: the
  matrix is logged raw, and the tracker side decides how to apply it. It does
  compile on the 8.1 SDK. It is read right after `RotationX` is set, and for
  the back face on the tick it turns visible, so it may be the previous
  tick's matrix (or identity): `rotation_x` (and `theta`) are the logged
  commands, the matrix is unverified;
- whether `Root/SlideOld` and `Root/SlideNew` are found by the probe: they
  sit in a collapsed subtree, and `Discover()` runs once at load;
- that the UI-thread-driven flip is representative of the shell's
  compositor-driven flip. It is not claimed to be: gate 2 measures the
  tracker and the capture path, not Start's own timing.

## Scenarios and capture helpers

`scenarios.json` (MPN build) holds:
- the spike scenarios `s0_*`, `s1_*`, `s3_*`, `s4_*` and `unpin_all`, as taps
  on the button centres above, unchanged;
- **C1**, `c1_<flip|cycle|iconic>_<m|s|w>`, nine scenarios (templates ×
  sizes);
- **calibration**, `cal_<flip|slide>_<ms>_<lin|cubic>`, four scenarios.

`wns_scenarios.json` (WNS build, product id `6765cc08-…`) holds peek, queue
and badge for the primary tile.

### C1: how a size is reached

Each C1 scenario is a relaunch: launch by product id, `unpin_all`, pin one
template (`ShellTile.Create` exits to Start and shows the new tile at
medium), then size it on Start with injected input. `actions` holds the page
taps and is executable as is. **Only the medium scenarios (`c1_*_m`) can run
today.** The six small and wide scenarios have `runnable: false` and a
`blocked_by` text: nothing reads `start_steps`, `emulator.act` rejects
`exit_edit`, and `hold` needs x and y, so they would record a medium tile under
a small or wide label. What is needed (owner: `capture`, #127): Start
coordinates resolved from a frame, a confirmed way to leave edit mode, and a
driver that runs `start_steps`. `start_steps` holds the Start-side steps with
**symbolic targets** (`pinned_tile.centre`, `pinned_tile.resize_glyph`,
`exit_edit`): the screen coordinates are not in the file because they depend
on the Start layout and were not confirmed. `capture` resolves them from the
first Start frame and logs the resolved coordinates.

| size | start_steps |
|---|---|
| medium | none (the pin lands at medium) |
| small | hold the tile (1.5 s), tap the resize glyph once, exit edit |
| wide | hold the tile, tap the resize glyph twice (re-resolving the glyph after the first tap), exit edit |

The resize order is medium → small → wide → medium (S5). Seen once, on a
medium tile in edit mode (`s0_resize`): the resize glyph is centred on the
tile's bottom right corner and the unpin glyph on its top right corner.
Unconfirmed for small and wide tiles. How to leave edit mode is unconfirmed
(tap an empty area, or the back key).

`observe_seconds` is a proposal (flip and cycle 28 s, small 20 s, iconic
15 s): Start stops all tile motion 34–40 s after the last input (S0), and the
window has to end before that. Cadences seen: medium flip about 7 s, wide
flip about 12 s, cycle 12.5–13 s per image, small flip never. At about 20 fps
these windows give behaviour and ordering, not timing (plan, *Evidence
rules*); at least 3 repeats, r03 held out.

**Not covered by C1:** People (E3, `contacts_add`), Photos (camera roll),
`Update` triggered flips (the `s0_update_*` scenarios), and wide peek, queue
and badge (untested in the spikes). Peek, queue and badge are in
`wns_scenarios.json` and need the primary tile pinned by hand first. Whether
`?action=<tag>` launch driving works is still untested; every scenario taps.

### Consistency checks

- `python check_fixture.py`: reads `MainPage.xaml`, checks that every tap in
  both scenario files lands on a button centre, that the `calib_*` and `c1_*`
  tap tags agree with the scenario id, that scenarios with `start_steps` are
  marked not runnable, that each calibration scenario waits for the whole
  stage and that C1 windows stay under 30 s. Passes.
- `python art_check/art_check.py`: see *Marker art*. Passes.
- Neither is named `test_*.py`, so the unit-test suite does not run them;
  run them by hand after changing art, layout or scenarios.

### Capture helpers

The tiles live on Start, the OS shell, where the probe cannot run, so the
tile scenarios record frames; the calibration stage runs in the app and
needs both frames and the probe export.
- `spike_capture.py`: a `Session` that drives input through Glance and
  records frames on a second XDE bridge thread, with host timestamps for
  every frame and every injection; only changed frames are written. Frames
  go to `D:\wpwork\spikes\<run>` (or `WPFIDELITY_SPIKE_ROOT`), never into
  git: they are Microsoft-rendered pixels.
- `spike_timeline.py`: names the marker face in given tile boxes per frame
  and prints each change with the frame interval that brackets it.

Pins and contacts persist in the emulator image. `unpin all` and
`clear contacts` undo them. Redeploying the XAP reinstalls the app, which
removes its secondary tiles: pin again after every deploy.

## Behaviour seen while building it (S0, S3)

Details and evidence are in the #126 comments.
- `ShellTile.Create` exits to Start, which scrolls to the new tile, at
  medium size.
- The cycle template draws its images about 20 % darker (×0.8). On a
  medium tile a 691×336 image is drawn at about 0.94 scale, so the tile
  shows a window of about 224×224 source px, horizontally centred, that
  pans slowly downward through the image. Cycle at small and wide is
  untested.
- In the WNS build, `ShellTile.Create` still works, but `ShellTile.Update`
  on the primary tile throws `ArgumentException` ("Template type
  mismatch"). In the MPN build the WinRT tile and badge calls return without
  error but change nothing on the primary tile.
