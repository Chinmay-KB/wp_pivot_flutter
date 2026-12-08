# Native WP8.1 live tiles spike fixture

A Windows Phone **Silverlight 8.1** app for the WP8.1 WVGA 480×800 emulator.
It is the minimum app the live-tile spikes S0, S1, S3 and S4 need (#125,
#126); it grows into the full E2 fixture later (plan, *Evidence plan*).

It targets 8.1, not 8.0, so the WinRT tile APIs (`TileUpdateManager`,
`BadgeUpdateManager`) compile in. A Silverlight 8.1 build also needs a
`Package.appxmanifest` next to `WMAppManifest.xml`; without it MSBuild stops
with `APPX1501`.

## What it does

`MainPage` is a fixed grid of buttons (two columns of 240 px, rows of 80 px
from y = 0), a preview row of the generated art, and a status line that
shows the last result or exception. Every action is logged three ways:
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

Launch URI driving: `/MainPage.xaml?action=<tag>` runs that action once
after navigation (for example from a secondary tile URI or a deep link).
**Untested so far**: the spikes drove every action by tapping the buttons.
The secondary tiles open `/MainPage.xaml?tile=<kind>`, which is logged.
As far as we know `ShellTile.Create` must be called from a foreground user
action; that is also untested here, and the pins were always button taps.

## Marker art

Generated at first launch into `isostore:/Shared/ShellContent/` by
`MarkerArt.cs`, a self-contained RGBA PNG writer (Silverlight has only
`SaveJpeg`). Every face has:
- a solid background colour, with channel values 0x00, 0x80 or 0xF8 only, so
  the colours stay distinct after RGB565 quantisation;
- four corner fiducials: top left white, top right yellow, bottom left cyan,
  bottom right black, so orientation and mirroring are readable;
- white lines dividing a 3×3 grid, with the digits 1..9 in the cells; the
  centre cell shows the face label instead of 5.

| file | size | label | colour |
|---|---|---|---|
| `flip_front_s/m/w.png` | 159², 336², 691×336 | F | `#F80000` |
| `flip_back_m/w.png` | 336², 691×336 | B | `#0000F8` |
| `flip_front2_*`, `flip_back2_*` | as above | F2, B2 | `#F800F8`, `#008000` |
| `cycle_1..9.png` | 691×336 | C1..C9 | nine colours, see `MarkerArt.CycleColours` |
| `cycle_s.png` | 159² | CS | `#800000` |
| `icon_m.png`, `icon_s.png` | 202², 110² | I | white on transparent (iconic icons are masks) |
| `people_1..9.png` | 336² | P1..P9 | contact photos, `MarkerArt.PeopleColours` |

The sizes are the WP8 tile image sizes (small 159, medium 336, wide 691×336;
iconic 110 and 202). The preview row on the page shows four of the files, so
a blank tile can be told apart from a broken PNG.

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

## Scenarios and capture helpers

`scenarios.json` holds one scenario per spike step (`s0_*`, `s1_*`, `s3_*`,
`s4_*`), as taps on the button centres above. The tiles live on Start, the
OS shell, where the probe cannot run, so the spikes record frames:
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
