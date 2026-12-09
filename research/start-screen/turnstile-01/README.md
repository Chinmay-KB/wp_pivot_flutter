# Start page turnstile: tile launch and return (turnstile-01)

Evidence for `WpStartTurnstile` (`lib/src/wp_start_turnstile.dart`).

## Sources

- **Emulator recordings** (WP8.1 emulator, 480×800, about 15 fps host
  capture), raw frames under the ignored `artifacts/launcher-primitives-01/`:
  - exit: `calendar-confirmation-01/tile_tap_launch_r01..r03` (Calendar tapped,
    bottom left) and `ie-launch-pilot-01/tile_tap_launch_r01` (IE tapped, top
    right);
  - return: `calculator-home-confirmation-01/app_to_start_home_r01..r03`.
- **Windows Phone Toolkit** (Microsoft, Ms-PL; mirror
  `pedrolamas/WPtoolkit`, `Effects/TurnstileFeatherEffect.cs`). It is
  Microsoft's app-side copy of the Start turnstile, not the shell's code:
  - every element turns about `CenterOfRotationX = -0.2` (of its width);
  - each element is moved to the vertical centre of the root frame before
    projection and back after, so all share one perspective centre;
  - forward out: 0 → 50° over 250 ms, `ExponentialEase` EaseIn exponent 6,
    50 ms between elements, opacity to 0 at the end;
  - forward in: −80 → 0° over 350 ms, EaseOut exponent 6, 40 ms between
    elements, opacity to 1 at the start;
  - backward in: 50 → 0°, 350 ms; backward out: 0 → −80°, 250 ms.

## Method

1. Static geometry from the rest frames (inclusive pixel bounds): small 99,
   medium 210, gutter 12, left and right margins 24 (sums to 480; matches a
   720 px Nokia 5.4 at 1.5×: 36 / 315 / 18).
2. `edges.py` segments the four tiles that are not accent blue (Music and
   Xbox green, Office orange, OneNote purple) in every frame and records each
   tile's left and right edge x and edge heights. Rotation about a vertical
   axis keeps those edges vertical. Frames where the greens merge with each
   other or with the photo strip are dropped (`data/*.jsonl` holds all rows).
3. `fit.py` fits one shared hinge x `h`, camera distance `d` and perspective
   centre `cx` over all clean exit observations, with a free angle per tile
   per frame (projection: `X = h + a cos θ`, `Z = a sin θ`, `s = d/(d − Z)`,
   `x' = cx + (X − cx)s`, `y' = cy + (y − cy)s`).
4. Delays: invert the Toolkit ease-in curve (θ → local time) for tiles in the
   same frame, using same-column pairs (equal lever arm) for the row step and
   same-row pairs for the column step.

## Results: exit (tile launch)

| Quantity | Value | Basis |
|---|---|---|
| Hinge | x = −96 px (−0.2 × 480, one value for the whole page) | Fit: rss 154 (≈2 px rms per coordinate) at −96; a hinge at the screen edge gives rss 322, at the content edge 456 |
| Perspective centre | (240, 400), the screen centre | Vertical drift of top and bottom edges gives cy 392–400; cx 240 vs a free 460 changes rss 154 → 121 only |
| Camera distance | ≈ 2,500 px (best of 2,000–3,000) | Fit; a 57° field of view (≈ 740 px) is rejected (rss > 10,000) |
| Largest angle seen | 48° | Consistent with the Toolkit's 50° end |
| Row step | ≈ 36 ms per 111 px row, lower rows first (0.32 ms/px) | r02 f13 Office vs Music, same column |
| Column step | ≈ 15 ms per 111 px column, right first (0.14 ms/px) | r03 f12 Office vs OneNote, same row |
| Cross-checks | Office leads Xbox by 21 ms predicted, 16 measured; bottom-right to top-left spread 217 ms predicted, ≈ 204 measured (IE) | r01 f13; IE onsets (`order.py`) |
| Cut-off tiles | A tile cut by the screen edge (Photos strip) does not lead the lowest whole row; the stagger reference is the lowest, rightmost fully visible tile. With this, coverage-over-time offsets to the three Calendar trials are −10, +35 and −35 ms (input jitter); the fall time is 200 ms vs native 160–195 ms | r02 f12 (Kid's Corner turning, Photos still flat); coverage fit over r01–r03 |
| Tapped tile | Leaves last, flat until then, gone ≈ 45–135 ms after the last other tile (`tappedLag` 80 ms, provisional) | All four trials |
| Duration and easing | Not measurable at 15 fps (an exponent-6 ease-in moves most in the last ≈ 60 ms) | Toolkit values used |

**Correction:** `runtime-01/summary.json` records "lower items lag exit". The
same-column pairs show the opposite: lower rows leave first.

## Results: return to Start

The return is not the exit reversed. Tiles appear small and narrow with the
right edge shorter than the left: the right side starts away from the viewer
(a negative angle, like the Toolkit's forward in). The vertical drift again
puts the perspective centre at y ≈ 399. A pure hinge fit is unstable (≈ 3.8 px
rms, centre off-screen); near the end tiles are uniformly about 5–10 % small
and shifted toward the right, i.e. the page also settles from depth.
`fit_entry2.py` (rotation plus depth) fits better but trades angle against
depth, and the per-tile order flips between trials. So the return uses the
Toolkit's forward-in values and the exit's position order, and the depth
settle is a known unmodelled gap until a faster capture.

### Entry timing fit

Rendering `enter()` over the r02 rest frame every 20 ms and fitting the
lit-area curve to `app_to_start_home_r01..r03` (free onset per trial)
over a grid of stagger scale (0.4–1.0 of the exit's) and turn duration
(250–400 ms): 0.7 × with 300 ms has an error of 0.011, against 0.035 for
the exit's rates with 350 ms. The fit alone trades stagger against
duration (0.85 × with 250 ms scores the same). Frame by frame, native rows
arrive closer together than the exit's stagger, which favours the smaller
scale. The order is the exit's: lower rows first.

## Open

- Fit duration, easing and stagger with a ≥ 40 fps capture (Glance or the
  60 fps plan), and the return's depth settle.
- Whether the tapped tile turns or simply disappears.
