# People wide layout, People cell turn and Cycle slide (WP8.1 emulator)

Evidence for the People placeholder and photo-placement changes (section 1)
and the People turn and Cycle slide curves (sections 2 and 3, added with
their own change). Frames are not in git: lossless 480x800 PNGs with a host
timestamp per grab, from the Glance XDE bridge, in
`artifacts/start-screen-interactions-02/runs/capture/` of the working repo:
`live_tiles_people_wide_rest-01`, `live_tiles_people_wide_flips-01`,
`live_tiles_photos_wide-01` (notes: `runs/analysis/live_tiles_wM-01/NOTES.md`).

## Limits

- **Frame rate.** 59-67 ms per frame while moving (about 15-17 fps), and a
  grab shows the screen somewhere in its window, so each time is +-30 ms. The
  plan's evidence rules say this rate qualifies behaviour and geometry, not
  timing. Every constant stays `provisional`.
- **`ddagrab` was not usable** (NOTES.md), so no 60 fps capture exists.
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
