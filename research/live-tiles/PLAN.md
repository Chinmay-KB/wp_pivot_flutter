# Live tiles: motion, interaction and states (plan v2)

Owner: Chinmay. Reviewed by Fable (25 findings, all adopted).
Tracking issue: #134.

## Goal

Make `wp_pivot_flutter` able to build a Windows Phone 8.1 Start screen whose
tiles **move** like the phone's, then power an Android launcher with it.

"Pixel perfect" means: within the wpfidelity tolerances against a captured
native reference, as reported by `wpfidelity check`. Two exceptions are
stated up front:
- Selawik stands in for Segoe WP;
- artwork is supplied by the caller.

## What is true today

- **Package:**
  - `WpTile` (wraps `WpTiltEffect`, hold via `onLongPress`);
  - `WpTileGrid` (explicit placement with spans);
  - `WpStaggeredSceneTransition` (caller-timed).
  - Static Start geometry is exact (0 px). **No live tile motion exists.**
- **The Start screen is the OS shell.** The in-app FidelityProbe cannot run in
  it, so shell motion can only be measured from pixels.
- **Capture paths:**

  | Source | Rate | Format | Input |
  |---|---|---|---|
  | Emulator, Glance | about 20 fps (18–26) | 480×800 | tap and swipe only; no hold-then-drag |
  | Lumia 1020, USB raw | about 47 fps | 480×800 RGB565, downscaled from the panel | **none**: mirror only, physical consent tap per session |

  The Lumia recorder currently encodes only about 17 fps.
- **Existing evidence is mostly not timing-qualified:**
  - `live_tile_passive_flip`: not eligible;
  - `tile_tap_launch`: not eligible, the clip ends at a location prompt;
  - `tile_hold_edit` and `app_to_start_home`: eligible for behaviour only.
- **Microsoft-account services are dead.** The Me tile and social People
  content may never populate.
- `research/start-screen/COMPONENT-CONTRACT.md` currently excludes
  scheduling, packing and drag reordering from the package. This plan
  changes that, so W0 amends it.

## Evidence rules (apply to every behaviour)

- **Repeats:** at least 3, with r03 held out. Fit on r01 and r02, confirm on
  r03.
- **Gap rejection:** a trial with a host capture gap over 1.5× the median
  interval inside the motion window is rejected (the 141 ms precedent).
- **What a capture can qualify:**
  - about 20 fps (emulator): behaviour, ordering and rest geometry only;
  - 40 fps or better, with its interval distribution reported: timing.
- **Authorities, fixed before fitting:**
  - **timing:** the Lumia, because emulator rendering is not device timing;
  - **geometry and colour:** the emulator, because Lumia frames are
    downscaled RGB565.
- **t0:**
  - input-driven scenarios (emulator): t0 is the host injection time;
  - passive or manual (shell-scheduled, Lumia): t0 is the pixel onset, and
    only durations and curve shape are claimed, never latency.
- **Uncertainty:** a tracked reference row carries its capture interval as
  *reference uncertainty*. Tolerances themselves are never widened
  (`tolerance_weakened` stays an error).

## Behaviour catalogue

Mechanism descriptions are **hypotheses to classify from capture**, not facts.

| ID | Behaviour | Sizes | Evidence (device, input) | Risk |
|---|---|---|---|---|
| LT-FLIP | Flip template, front and back faces | M, W | fixture tiles; emulator geometry, Lumia timing | low |
| LT-CYCLE | Cycle template; classify slide and/or slow pan | M, W | fixture tiles | low |
| LT-ICON | Iconic template: count change; wide message lines | S, M, W | fixture tiles | low |
| LT-QUEUE | Notification queue: up to 5 notifications rotating, plus badge counts | M, W | fixture (`EnableNotificationQueue`) | medium (spike S4) |
| LT-PEEK | Peek templates (WinRT `TileUpdateManager`); classify as slide or flip. If flip, it merges into LT-FLIP | M, W | fixture, after spike S3 | medium |
| LT-PEOPLE | People content-plane change; classify the cell mechanism before tracking it | M, W | marker contacts (spike S1), emulator and Lumia | medium |
| LT-ME | Me tile | M, W | spike S2 only; ships as a recipe over flip/cycle | high |
| LT-PHOTOS | Photos tile; classify pan or crossfade | M, W | Lumia camera roll, emulator sample photos | medium |
| LT-SMALL | Small-tile rule per template: flip front only; cycle one still image; iconic icon + count; People/Me unverified | S | fixture | low |
| LT-PRESS | Press feedback on a Start tile | S, M, W | fixture tiles, emulator taps | low |
| LT-LAUNCH | Tap to launch: turnstile exit with the tapped tile last, then return entry | all | **recapture** with a fixture tile launching a blank app | medium |
| LT-EDIT | Hold: the tile lifts, others recede (do receded tiles drift?); exit-edit triggers | all | emulator hold; Lumia manual | low |
| LT-RESIZE | Resize cycle order and glyph direction; content re-layout | S, M, W | fixture tiles via injected taps on the resize glyph | medium |
| LT-REFLOW | Start compaction and reflow rule after resize, unpin or move | all | emulator geometry | medium |
| LT-REORDER | Drag in edit mode; auto-scroll at edges | all | **Lumia manual**: behaviour and geometry only, unless the `capture` pane adds hold-move-release | high |
| LT-UNPIN | Unpin; the hole closes (uses LT-REFLOW) | all | emulator | low |
| LT-PIN | Pin arrival: `ShellTile.Create` exits to Start and the new tile appears | M | fixture, which gets this for free | low |
| LT-SCHED | Cadence statistics: intervals, concurrency, pause rules | n/a | long passive capture at 5–10 fps or change-triggered | medium |
| LT-BG | 8.1 transparent tiles: the background shows through tiles only, gutters keep the theme colour, and the image moves at its own rate | all | emulator Settings | low |

**Decided in spike S5** (include or exclude, and the emulator version):
- show more tiles (three medium columns);
- folders (Update 1).

## Spikes (Wave 0.5): one lease holder, before any fan-out

Run by the `capture` pane holding the device lease, using the existing
`fidelity.py leases` / `run --resource emulator` mechanism. Each spike answers
one question in a comment on its issue.

| Spike | Question | Changes |
|---|---|---|
| S0 | What does `ShellTile.Create` and `Update` visibly do? Does an `Update` trigger a flip or cycle, or only change the next scheduled one? | E2 design, capture budget |
| S1 | Do `ContactStore` custom-store contacts with photos reach the People tile, on the emulator and on the Lumia? | LT-PEOPLE evidence |
| S2 | Does the Me tile populate on the Lumia without a Microsoft account? | LT-ME (recipe-only if not) |
| S3 | Do Silverlight 8.1 apps get peek templates (WNS manifest switch), and does the phone render them as a slide or a flip? | LT-PEEK kept or merged |
| S4 | Notification queue and badge behaviour from an app | LT-QUEUE |
| S5 | Emulator OS version (folders? show more tiles?); XDE hold-then-drag feasibility | scope, LT-REORDER |

## Evidence plan

- **E1. Capture (`wp-mirror`):**
  - Lumia raw frames, about 47 fps, lossless, one host timestamp per frame,
    in one long-lived capture process for a batched manual session.
  - Emulator: compare XDE desktop capture (`ddagrab`, 60 fps) with Glance,
    and choose by the interval distribution.
  - Optional: a hold-move-release gesture primitive.
- **E2. Fixture, `tools/wpfidelity/fixtures/native_live_tiles`:**
  - Pins every template in a relaunch-per-tile loop (each `Create` exits to
    Start and pins at medium). Sizes are set with injected hold and resize
    taps, which also yields LT-RESIZE and LT-PIN.
  - Marker art: corner fiducials and a numbered grid, with colours separable
    in RGB565 and features that survive the Lumia downscale. Generated, never
    Microsoft art.
  - Includes a **calibration page**: an in-app `PlaneProjection` flip and a
    slide of the same marker art, with FidelityProbe ground truth.
- **E3. People and Photos:** marker contacts (if S1 passes) and camera-roll
  marker photos.
- **E4. LT-SCHED:** 30–60 minutes of passive Start, change-triggered or at
  5–10 fps. At 47 fps lossless the storage would be about 130 GB an hour.
- **E5. Manual Lumia session:** one batched human-operated session covering
  press, launch, edit, resize and reorder, with onset taken from pixels.

## Measurement tooling: shell packs in wpfidelity

- **`wpfidelity track`:** fits a **parametric model directly to tracked edge
  positions** (duration, easing, perspective depth, axis), with acceptance as
  a px residual.
  - Projected height goes as cos θ, so per-frame angle readings are useless
    near 0° and 90°. A fixed angle criterion such as "within 1°" is therefore
    not used.
  - One shared curve is fitted across repeats, with a per-repeat phase
    offset. Random phase gives sub-interval sampling, which is how 20–47 fps
    can resolve a flip of a few hundred ms.
- **Validation gates, in order:**
  1. Flutter renders of the marker art, where ground truth is exact.
  2. **The native calibration page** (E2): tracker output against
     FidelityProbe ground truth, through the real capture path. This
     measures tracker error under capture artefacts and the
     host-to-guest clock offset and jitter. **No shell number is accepted
     before this gate passes.**
- **Schema (W0c):**
  - motion row `source: tracked`, with `uncertainty_ms` and `uncertainty` (in the row's own unit), merged in #137;
  - per-scenario `t0` kind (`injection` or `pixel_onset`);
  - a `shell` component kind whose rest geometry also comes from frames;
  - a schema-version bump.
- **`check` and convert core changes** have one owner: the `bench` pane.

## Package design (contract first, frozen in two stages)

- **Freeze A (W0b, before Wave 1):**
  - `WpTileSize`;
  - `WpLiveTile`, built from faces per size;
  - `WpFlipTileContent`, `WpCycleTileContent`, `WpIconicTileContent`,
    `WpNotificationQueueContent`;
  - `WpLiveTileController` (`advance()`, `jumpTo()`; one tile per
    controller): deterministic;
  - `WpLiveTileScheduler`: pure policy, injected clock, seedable random,
    maximum concurrency, pause rules (scrolling, off-screen, inactive),
    and reduced motion (crossfade). Freeze B reshaped it (below);
  - `WpTilePlacement.key`, added so placement changes can animate.
- **Freeze B (#142, after the spikes, #126):**
  - `WpPeopleTileContent`: per-cell turns over a mosaic of 1×1 and 2×2
    cells (S1); face *i* is a pure function of the content and *i*;
  - no peek class for now: S3 saw peek turn like a flip (medium only), so
    it is `WpFlipTileContent` with an image face and a text face until a
    tracked fit says otherwise. Photos and Me stay recipes;
  - `WpCycleTileContent.frameAspectRatio`, so frames can pan (S0);
  - the scheduler: each tile runs on its own start-to-start interval by
    template and size (`wpLiveTileInterval`, S0, S3, S4); jitter and the
    concurrency cap are opt-in; an opt-in idle stop in the core
    (`noteInput`; emulator only so far); pause reasons `scrolling`,
    `idle`, `offStart`, `inactive` and `caller`, where ending `offStart`
    or `inactive` resets tiles to face 0 (S0, flip tiles). Editing is not
    a pause reason: receded cycle and People tiles kept animating (S5);
  - `WpStartBackground` and `WpTile.showsStartBackground` for LT-BG (a
    hypothesis until captured);
  - the edit scope: `WpStartEditController` (lift, drag) and
    `WpStartEditScope` (drop callback);
  - `wpStartReflow` over `WpStartSlot` and `WpStartChange` (pin, unpin,
    resize, move, set columns); `wpStartNextSize`: medium, small, wide
    (S5).
- **Package, not launcher:**
  - `wpStartReflow(placements, change)`, a pure tested function matching the
    native compaction rule (LT-REFLOW);
  - the scheduler.
- **Launcher, not package:** persistence, app discovery, live data, and
  account and contacts access.
- **Me and Photos** ship as documented recipes over flip and cycle, not as
  their own classes, unless the spikes show distinct motion.
- **Provenance:** one constants table, `WpLiveTileMotion` in
  `lib/src/live_tile/motion_constants.dart` (`provisional` or `measured`,
  with the pack path), and one test that `measured` implies the pack
  exists. Each workstream adds entries only in its own section.
- **Where things live:** the content data classes stay in `content.dart`
  (sealed, orchestrator-owned). "One file per template" means the render
  widgets.
- **Merged contract:** `lib/src/live_tile/` (#123), revised after the Fable
  review.
- **Rest goldens only** in Wave 1. Motion goldens come in Wave 3.

## Android launcher (separate repo, `wp-launcher`)

- Home role, `PackageManager` discovery, pinned layout store using
  `wpStartReflow`, and the app list and alphabet grid.
- Adapters:
  - notification counts and queue (`NotificationListenerService`) → iconic
    and queue tiles;
  - `ContactsContract` photos → People tile;
  - owner profile → Me tile recipe;
  - `MediaStore` → Photos recipe.
  - The calendar adapter is deferred.
- The scheduler pauses when the launcher isn't visible; frame cost is
  profiled on a mid-range device.
- **Off the critical path.** It starts now on the static primitives.

## Workstreams for herdr

**Claude models only.** Every pane runs Claude Code (`--kind claude`) with
a model chosen by lane:

| Lane | Model | Used for |
|---|---|---|
| Hard | `claude-opus-5-5` | tracker maths, package templates, edit and reflow |
| Standard | `claude-sonnet-5-5` | capture, fixture, bench, scheduler, launcher |
| Light | `claude-haiku-5-5` | status checks, PR housekeeping |
| Advisor | `claude-fable-5-2` | plan and contract review, stuck panes |

**Escalation:** Haiku → Sonnet → Opus, after two unusable attempts. Fable
reviews and does not write the code.

One issue, one branch, one worktree and one agent per row.

### Wave 0: orchestrator, sequential
- **W0a:** the M8 tracking issue and child issues; amend
  `COMPONENT-CONTRACT.md`; publish this plan in the repo.
- **W0b:** Freeze A as a Dart skeleton (doc comments, no implementation),
  merged first.
- **W0c:** schema for `tracked`, uncertainty, t0 kind and the `shell` kind,
  with validator tests.

### Wave 0.5: spikes (`capture` pane holds the lease)
- Spikes S0–S5. The `fixture` pane builds the minimum app S0, S1, S3 and S4
  need, then hands it to `capture`.
- In parallel, with no device: `tracker` (synthetic gate) and `launcher`.

### Wave 1: after the spikes report; Freeze B merged by the orchestrator

| Pane | Issue | Owned paths | Lane (kind) |
|---|---|---|---|
| `capture` | E1, then device runs C1–C4 on request | `wp-mirror` | Sonnet |
| `fixture` | E2 full fixture + calibration page | `tools/wpfidelity/fixtures/native_live_tiles/`, its scenarios | Sonnet |
| `tracker` | `wpfidelity track` + both validation gates | `tools/wpfidelity/wpfidelity/track*.py`, tests | Opus |
| `bench` | Schema implementation, `shell` kind in check/convert, marker-art scenes | `tools/wpfidelity/wpfidelity/{diff,native,pack,schema}*`, `components/live-tile-*` | Sonnet |
| `tiles` | Templates + controller; **one file per template** | `lib/src/live_tile/*.dart`, `lib/src/wp_tile.dart` (press and transparent mode) | Opus |
| `sched` | Scheduler | `lib/src/live_tile/scheduler.dart` | Sonnet |
| `edit` | Edit scope, animated grid, `wpStartReflow`, resize, unpin, pin arrival, launch-order helper | `lib/src/wp_tile_grid.dart`, `lib/src/start_edit/*.dart` | Opus |
| `launcher` | Scaffold, then adapters | `wp-launcher` | Sonnet |

Hold-to-edit has to replace `InkWell.onLongPress` in `wp_tile.dart`, and
`tiles` owns that file. So `edit` lands its hold API through `tiles` in one
PR, sequenced after `tiles`' first merge.

**Device runs:**
- **C1:** fixture templates × sizes on the emulator.
- **C2:** People.
- **C3:** scheduler (passive).
- **C4:** the manual Lumia session (E5), with you operating the phone.

### Wave 3: fit and close, one pane per area
- Areas, each with its owned files:
  - flip and peek;
  - cycle;
  - iconic and queue;
  - People;
  - small and resize;
  - edit, reflow and unpin;
  - launch and press;
  - scheduler;
  - background (LT-BG).
- Each pane:
  1. fits its parameters on r01 and r02;
  2. confirms on r03;
  3. marks the constants `measured`;
  4. runs `wpfidelity check live-tile-<x>` until it exits 0;
  5. adds motion goldens.
- The orchestrator merges the shared files and updates the gallery and the
  site demo.

## Parallel-safety rules

- **Ownership:** a pane edits only its own paths.
- **Shared files are orchestrator-only:** `lib/wp_components.dart`,
  `CHANGELOG.md`, `example/lib/components.dart`, `research/fidelity/*`,
  `research/packs/*`. Panes list what they need in their PR.
- **Contract changes** are an orchestrator PR, merged first, and every pane
  then rebases.
- **Merging:** one issue per branch. Self-merge only after `flutter analyze`,
  `flutter test` and the Python suite pass (#68).
- **Devices:** only `capture` touches the emulator or the Lumia. Requests go
  in as issue comments.
- **No Microsoft artwork or fonts** in git. Native frames go in release
  bundles (#73).

## herdr launch (run from a pane inside herdr)

```bash
# per workstream
herdr worktree create --branch lt/tracker --base origin/master --label tracker --no-focus
herdr agent start tracker --kind claude --pane <root-pane> -- --model claude-opus-5-5
herdr agent start sched   --kind claude --pane <root-pane> -- --model claude-sonnet-5-5
herdr agent prompt tracker "$(cat prompts/tracker.md)"   # no --wait: fan out, then poll
herdr agent list   # / herdr agent wait <name>
```

Each `prompts/<pane>.md` holds:
- the issue number and acceptance criteria;
- the owned paths;
- the shared-file rule and the device rule;
- pointers to `AGENTS.md`, this plan and the contract;
- the lane's escalation rule: after two unusable attempts, move up a lane,
  and ask the Fable advisor when stuck.

## Risks

| Risk | Mitigation |
|---|---|
| Capture rate can't resolve a single flip | Parametric multi-repeat fit with random phase; calibration page gate; Lumia as the timing authority |
| Shell-scheduled motion is slow to sample | S0 first; budget capture time; passive runs at low fps |
| Manual Lumia input has no timestamps | Pixel-onset t0; durations and shape only |
| Me tile can't populate | Recipe over flip/cycle, documented as unqualified |
| Reorder input is impossible on the emulator | Lumia manual session; behaviour and geometry only unless E1 adds a gesture |
| Merge conflicts | Ownership map, two-stage freeze, one file per template, orchestrator owns shared files |
| Battery or frame cost on Android | Scheduler pauses; profile in the launcher |

## First moves

1. **W0a–W0c** (orchestrator), about one session.
2. **Wave 0.5:**
   - `fixture` builds the spike app; `capture` runs S0–S5;
   - in parallel, `tracker` runs its synthetic gate and `launcher` starts the
     scaffold.
3. **Freeze B**, then the Wave 1 fan-out.
