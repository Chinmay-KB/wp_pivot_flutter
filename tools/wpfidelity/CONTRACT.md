# wpfidelity CLI contract

This file is the interface every harness (MCP adapter, `AGENTS.md` loop, CI)
depends on. You can write an adapter from it without reading the code. Output
schema version: **1** (`schema_version` in every object). Any incompatible
change bumps it.

## Invocation

```text
python -m wpfidelity <command> [args]      # after: pip install -e tools/wpfidelity
wpfidelity <command> [args]                # console script from the same install
PYTHONPATH=tools/wpfidelity python -m wpfidelity <command>   # no install
```

Run from anywhere; paths in the configuration are resolved against the
repository root. Python 3.11 or newer. The core is standard library only;
Pillow is required for pixel diff, contact sheets and `explain` crops.

## Output envelope

- **stdout** carries exactly one JSON object, always, including for usage
  errors, `--help` and crashes. Nothing else is ever written to stdout.
- **stderr** carries human-readable logs (`-v` for debug). Never parse it.
- **Images are never inlined.** Every image is an absolute file path.
- No NaN or Infinity values. Times are milliseconds as floats, lengths are
  logical pixels as floats, colours are `#RRGGBB` or `#AARRGGBB` strings.

Every object has these fields:

| field | type | meaning |
|---|---|---|
| `schema_version` | int | `1` |
| `command` | string or null | the command, or null if none was parsed |
| `ok` | bool | true exactly when the exit code is 0 |
| `tool_version` | string | wpfidelity version |
| `notes` | list of `{code, message}` | non-fatal remarks, for example `frames_unavailable`, `font_fallback` |
| `error` | object, only on exit 2 | `{code, message, details?}` |
| `elapsed_ms` | float, `render`/`check`/`capture` only | wall time |

### Exit codes

| code | meaning | `ok` | `error` |
|---|---|---|---|
| 0 | success, or every finding within tolerance (waived findings allowed) | true | absent |
| 1 | fidelity failures: at least one unwaived finding | false | absent |
| 2 | tool or environment error: nothing about fidelity was decided | false | present |

### Error codes (exit 2)

`usage`, `not_implemented`, `config_missing`, `config_invalid`,
`unknown_component`, `unknown_scenario`, `pack_missing`, `pack_invalid`,
`tolerances_invalid`, `tolerance_weakened`, `environment` (missing toolchain,
emulator not ready, bridge already attached), `build_failed`, `render_failed`,
`timeout`, `interrupted`, `internal_error`. `details` is free-form context,
for example `stderr_tail` (list of lines), `path`, `known` (valid values).

## Findings

A finding is one property of one node that is outside tolerance (or was
waived). Findings are ranked and capped (default 10, `--max-findings N`).

```json
{
  "id": "toggle-switch/wifi_tap/wifi.thumb/translate_x",
  "component": "toggle-switch",
  "scenario": "wifi_tap",
  "target": "tester",
  "category": "motion",
  "severity": 2,
  "kind": "value",
  "node": "wifi.thumb",
  "property": "translate_x",
  "expected": 69.0,
  "actual": 67.0,
  "delta": -2.0,
  "unit": "px",
  "t_ms": 33.3,
  "tolerance": 1.0,
  "source": "native:motion.jsonl (measured)",
  "message": "wifi.thumb.translate_x expected 69.0 actual 67.0 at t=33.3ms",
  "hint": "duration looks like 80 ms, spec says 50 ms",
  "waived": false
}
```

| field | meaning |
|---|---|
| `id` | stable, readable: `component/scenario/node/property`, plus `#kind` when `kind` is not `value`. Pass it to `explain`. |
| `category` | `structure`, `geometry`, `motion`, `colour`, `text`, `pixels` |
| `severity` | index of `category` in that list; lower is more severe |
| `kind` | `value` (a measured value differs; for motion: the onset-aligned curve after release), `tracking` (motion while a pointer is down, compared in absolute time), `missing_field` (the reference has a checked fill, background, border or text the candidate does not report), `missing_ink` (text ink natively, none in the candidate), `missing_still` (a reference still with no candidate still), `duration`, `delay` (start latency after release), `content` (text differs), `missing_node`, `missing_series`, `reference_disagrees` (native measurement disagrees with the source spec: fix the reference, not the widget), `region` (pixel diff) |
| `occurrences`, `also` | raw findings collapsed into this one (one root cause): geometry by property and delta across parts, instances and scenarios; colour and text by part, property and values; motion by part, property and kind. `also` lists other `scenario:node` occurrences |
| `unverified` | text findings when the candidate was not rendered with Segoe WP: reported, never failing |
| `expected` / `actual` | reference and candidate values; null when absent |
| `delta` | `actual - expected` for numbers; for colours the largest channel difference; null when not numeric |
| `unit` | `px`, `ms`, `opacity`, `scale`, `deg`, `levels`, `weight`, `pixels` |
| `t_ms` | motion only: time of the worst sample, relative to the guest touch-down |
| `tolerance` | the tolerance applied, in `unit` |
| `source` | where `expected` came from: `native:<file> (measured|seeked|analytic)` or `spec:<file>#<template>/<element>@<attribute>` |
| `hint` | optional: the parameter that best explains a motion error |
| `waived`, `waiver_reason` | a waiver matched; the finding does not affect the exit code |

**Ranking**: unwaived before waived; then category order above; then by how
far past tolerance (relative to the tolerance); then `id`. The order is
deterministic.

## Tolerances

Defaults: `[tolerances]` in `tools/wpfidelity/wpfidelity.toml` (values from
tracking issue #68). Per component:
`tools/wpfidelity/components/<component>/tolerances.toml`.

```toml
schema_version = 1

[tolerances.motion]
px = 0.5                        # tightening needs no reason

[tolerances.text]
baseline_px = 2.0               # loosening is refused unless...

[reasons]
"text.baseline_px" = "Segoe WP hinting differs at 25.33 px; see #123"

[[waivers]]
node = "wifi.header"            # glob
property = "baseline"           # glob
scenario = "*"                  # glob, optional
target = "chrome"               # render target glob, optional (default "*": every target)
max_delta = 1.5                 # optional: waiver lapses if the error grows past this
reason = "Selawik fallback metrics; re-check with Segoe WP"   # required
issue = "#84"                   # optional
```

Keys and units:

| key | unit | default |
|---|---|---|
| `geometry.edge_px` | px, each edge of non-text bounds | 0 |
| `geometry.opacity` | 0..1 | 0 |
| `colour.channel` | 8-bit levels per channel | 0 |
| `text.bounds_px` | px, each edge of text bounds | 1 |
| `text.baseline_px` | px | 1 |
| `text.size_px` | px | 0 |
| `text.weight` | weight | 0 |
| `motion.px` | px, every sampled frame | 1 |
| `motion.opacity` | 0..1, every sampled frame | 1/255 |
| `motion.scale` | factor, every sampled frame | 0.002 |
| `motion.deg` | degrees, every sampled frame | 0.5 |
| `motion.duration_ms` | ms | 16.67 (one frame) |
| `motion.delay_ms` | ms | 16.67 |
| `pixels.non_text_px` | differing pixels outside text masks | 0 |

A check passes when `|delta| <= tolerance + 1e-6`. A component value looser
than the default without a `[reasons]` entry fails with `tolerance_weakened`
(exit 2). Unknown keys fail with `tolerances_invalid`.

## Commands

Common options: `--scenario ID` (repeatable; default all scenarios that have
a pack), `--target tester|chrome|all` (default `tester`), `--max-findings N`.

**Targets.** Both targets use the same probe core and scenes, and produce
the same `tree.json` and `motion.jsonl` for the same widget (byte-identical
for toggle-switch, #87).
- `tester`: headless `flutter test`.
- `chrome`: the real Flutter web engine (CanvasKit), frame-stepped in the
  pinned Chrome for Testing (`wpfidelity.chrome.VERSION`, headless,
  SwiftShader, 480×800, DPR 1) by the stepped binding chosen in #86.
  - **Build:** `tools/wpfidelity/flutter/web_harness` is built once per
    source hash into `.cache/web/` and served locally. Segoe WP is served
    from the machine's font directory, never built in.
  - **Packs:** chrome candidates record `renderer` and `chrome`.
  - **Failures:** a web failure is `render_failed`, with the harness error
    and `stack_tail`, or the browser `console_tail`.
- `all`: runs both. `render` and `diff` then return
  `targets: {tester: {...}, chrome: {...}}`, and `check` returns one
  `components` entry per component and target. Every finding carries its
  `target`.

### `doctor`

```text
wpfidelity doctor [--glance-app PATH]
```

Always exit 0 unless the configuration itself is broken (exit 2).

```json
{"command": "doctor", "ok": true,
 "checks": [{"name": "flutter", "ok": true, "detail": "Flutter 3.47.1", "source": "wpfidelity.toml"}],
 "commands": {"check": {"available": true}, "capture": {"available": false, "reason": "emulator not running"}},
 "packs": [{"component": "toggle-switch", "scenario": "wifi_tap", "status": "present", "frames": "missing"}]}
```

Check names: `python`, `install` (editable install or PYTHONPATH),
`pillow`, `flutter`, `segoe_wp`, `wp_sdk`, `msbuild`, `isetool`, `glance`,
`emulator`, `bridge_free`, `chrome`.

### `list`

```text
wpfidelity list [COMPONENT]
```

```json
{"command": "list", "ok": true,
 "components": [{"component": "toggle-switch", "fixture": "tools/wpfidelity/fixtures/native_toggle_switch",
   "widget": "lib/src/wp_toggle_switch.dart",
   "scenarios": [{"id": "wifi_tap", "pack": "present|stale|missing", "frames": "present|missing|none"}],
   "tolerances": {"source": "...", "overrides": {}, "waivers": 0}}]}
```

`stale` means the fixture source hash recorded in `pack.json` differs from
the current fixture source.

The hash covers every fixture file except `bin/`, `obj/` and `packages/`,
plus the linked probe. It reads text with CRLF line endings, and reads the
project's references to linked files without their directory. A checkout on
another OS and a move of the fixture or the probe do not change it; any
other source change does.

### `validate`

```text
wpfidelity validate PACK_DIR
```

Exit 0 when the pack conforms to the schema in `schema/`, 1 with
`problems: [{file, line?, path, message}]` when it does not.

The pack schema also describes **tracked** references, measured from
captured frames for `kind = "shell"` components (Start tiles), where no
in-app probe can run (`schema/README.md`, *Tracked references and shell
components*):
- `pack.json` `producer.method` is `"tracked"` (absent means `"probe"`), and
  `clock.origin` is `injection` (host input injection time) or `pixel_onset`
  (first captured frame with motion).
- Motion rows have `source: "tracked"` and carry `uncertainty_ms` (the
  capture interval at that sample) and `uncertainty` (in the property's
  unit), both ± bounds on the row's `t_ms` and `value`.
- The uncertainty is reference uncertainty, kept for a later diff. It never
  widens a tolerance, and `tolerance_weakened` still applies. `diff` does not
  read it yet.
- The pack schema version stays 1: these are additive optional fields and
  enum values.

### `spec`

```text
wpfidelity spec COMPONENT [--out PATH] [--sdk-root DIR] [--no-download]
```

Reads the component's styles (`component.toml` `[spec]`) and resolves
`StaticResource` values against the local SDK's `Design/ThemeResources.xaml`.
The styles come from one of two sources:
- `source = "toolkit"`: the pinned Toolkit `Generic.xaml`, from a fixture's
  `packages/` restore, else downloaded once into `.cache/` and hash-checked.
- `source = "sdk"`: the SDK's own controls (Slider, ProgressBar), read from
  the local `Design/System.Windows.xaml`. These need the SDK; without it
  `spec` exits 2 with `environment`.

A state animation that sets a brush through a single `DiscreteObjectKeyFrame`
(for example the Slider's Disabled fill) resolves like a `To` value. Writes `<packs>/<component>/spec.json`
(`schema/spec.schema.json`). Without the SDK, theme values stay in
`unresolved` and a `sdk_unavailable` note is added. Accent-derived colours are
the symbolic value `"accent"`; the diff resolves them with the pack's
`accent`.

```json
{"command": "spec", "ok": true, "component": "toggle-switch", "spec_path": "C:/.../research/packs/toggle-switch/spec.json",
 "spec_sha256": "...", "values": 55, "storyboards": 9, "unresolved": 2,
 "sources": [{"id": "toolkit", "file": "Generic.xaml", "sha256": "...", "package": "WPtoolkit 4.2013.8.16 ...", "license": "MS-PL"}],
 "expectations": [{"what": "check transition 50 ms", "expected": 50.0, "actual": 50.0, "agrees": true, "provenance": {...}}],
 "notes": [{"code": "documented_value_differs", "message": "Documented 'check transition exponential ease-out' but the source gives 'linear (no GeneratedEasingFunction)'."}]}
```

`expectations` checks the `[[spec.expect]]` entries in `component.toml`
(values the research notes documented) against the source. A disagreement is
a note, not a failure: exit code 0.

### `capture` (Windows, WP SDK, Glance and emulator only)

```text
wpfidelity capture COMPONENT [--scenario ID] [--glance-app PATH] [--msbuild EXE] [--out ROOT]
                   [--repeat N] [--replace] [--skip-build] [--keep-runs DIR]
```

Builds the fixture (`<fixture>/build.ps1`), deploys it, and for each scenario
in the fixture's `scenarios.json`:
1. Launches the app and waits for rest (two identical consecutive screenshots, not a fixed sleep).
2. Runs the actions, waits for rest again, then sends Back. Back makes the probe save.
3. Exports isolated storage with ISETool and converts it with `wpfidelity.native`.
4. Adds the before and after stills (`frames/`, git-ignored) and validates.

Existing packs are kept unless `--replace` is given. With `--repeat N` the
first run is kept and the others are compared with it.

```json
{"command": "capture", "ok": true, "component": "toggle-switch",
 "packs": [{"scenario": "wifi_tap", "path": "C:/.../research/packs/toggle-switch/wifi_tap",
            "valid": true, "motion_rows": 132, "frames": 2, "truncated": false,
            "repeat": {"runs": 2, "tree_identical": true, "motion_max_delta_px": 0.0,
                       "onset_delta_ms": 17.5, "input_max_delta_px": 0.0, "motion_within_tolerance": true}}],
 "xap": "C:/.../ToggleSwitchReference.xap", "xap_sha256": "...",
 "notes": [{"code": "frames_local_only", "message": "..."}], "elapsed_ms": 46298.3}
```

Motion comparison (here and in `diff`) aligns the onsets of the two curves,
because native motion starts on the first rendering tick after the input and
so jitters by up to a frame. It reports that onset difference separately
(`onset_delta_ms`). The pointwise error at each sample is its distance outside
the other curve's bracketing samples. `input_max_delta_px` shows how far the
injected input paths differed: drags are paced by host timers, so a drag can
only repeat as well as its input does.

Refuses with `environment` if Glance is missing, the emulator is not ready,
or another bridge process is attached, and with `usage` for a `kind =
"shell"` component, which has no probe to capture.

### `render`

```text
wpfidelity render COMPONENT [--scenario ID] [--target T] [--out DIR]
```

```json
{"command": "render", "ok": true, "component": "toggle-switch", "target": "tester",
 "candidate": "C:/Users/.../Temp/wpfidelity-render-xxxx/toggle-switch", "font": "segoe-wp", "flutter": "3.47.1",
 "scenarios": ["bluetooth_tap", "wifi_slow_drag_cancel", "wifi_slow_drag_commit", "wifi_tap"], "elapsed_ms": 15797.5}
```

`--out` must not exist; render never overwrites. Candidates are written to
`<out>/<component>/<scenario>/` (a candidate pack per reference pack), with
the Flutter probe's raw output under `<out>/.raw/`. A compile or test failure
is exit 2, `render_failed`, with `details.stderr_tail`. With the Selawik
fallback a `font_fallback` note is added. The first run in a fresh checkout
runs `flutter pub get`.

The candidate replays the reference `inputs.jsonl` and is sampled at every
reference `t_ms`, plus a 1 ms grid inside active windows: around reference
motion and inputs, plus or minus two frames. The extra samples let `diff`
align onsets and interpolate the candidate pointwise. Warm timing on the
development machine: about 12.5 s for one scenario and 16 s for all four
toggle-switch scenarios. `flutter test` startup alone is about 12 s.

### `diff`

```text
wpfidelity diff COMPONENT [--scenario ID] [--target T] [--candidate DIR] [--pixels auto|on|off] [--max-findings N]
```

Without `--candidate`, renders first. Exit 0 or 1 (unverified, waived findings do not count).

What is compared, per scenario:
- **geometry**: for parts whose map `checks` include `bounds`, x and y
  relative to the instance root, and width and height. The root itself is compared in page coordinates. Border
  widths are checked too, and resting opacity for parts with no colour.
  Parts with text use `text.bounds_px`.
- **colour**: apparent colour, i.e. colour times effective opacity composited
  over the page background (so a disabled state is one finding). Includes
  text foreground.
- **text**: content, size, weight (face names fold into weight: "Segoe WP
  Light" 400 is Segoe WP 300), and baseline relative to the instance root.
- **motion**: series split at each release, with free segments starting 20 ms
  before the logged release, because native acts on it slightly before
  logging it. A free segment runs from one release to the next press, or to
  the next release when there is no press in between.
  - **While a pointer is down** (`tracking`): compared in absolute time. This
    covers the first press and every later one, such as a second swipe.
  - **Free-running segments**: onset-aligned. Duration, start delay
    (latency after release) and the pointwise curve (`value`) are checked,
    and one finding is reported per transition, preferring duration, then
    delay, then value.
  - **Native timestamp slack**: native samples may match within ±1 ms of
    their timestamp, because clustered rendering ticks carry their frame's
    animation time.
  - **Hints**: `value` findings name the easing the candidate curve fits
    best, beside the spec's.
- **reference_disagrees**: reference sizes, colours and border widths against
  `spec.json`, and reference transitions against the matching
  generated-transition storyboard. An instance whose map entry names a
  `state` (for example `"state": "Disabled"`) is checked against that state
  storyboard's resolved values over the template's base values.

```json
{"command": "diff", "ok": false, "component": "toggle-switch", "target": "tester", "candidate": "...",
 "counts": {"total": 3, "waived": 0, "by_category": {"structure": 0, "geometry": 1, "motion": 1, "colour": 1, "text": 0, "pixels": 0}},
 "checks": {"total": 812, "passed": 809},
 "findings": [ ...finding objects... ], "truncated": false,
 "font": "segoe-wp", "pixels": {"status": "compared|frames_unavailable|off", "contact_sheet": "C:/.../contact.png"}}
```

**Pixel diff** (`--pixels auto`, the default; `on` makes missing frames an
error, `off` skips it):
- **Frames**: reference stills are fetched on demand from the release bundle
  named in `frames.json`, cached in `.cache/frames/`, and verified against
  `pack.json` (a mismatch is exit 2). Each is paired with the candidate still
  at the same time.
- **Compared area**: only the union of the mapped instances' root bounds,
  since page decoration is not under test. Text line bounds (±2 px) are
  masked out.
- **Regions**: every differing pixel counts against `pixels.non_text_px`.
  Differing pixels are grouped into regions (`kind: region`), each with its
  bounding box, pixel count, dominant native and Flutter colours, and the
  nearest mapped part.
- **Text**: compared by ink bounding box (`kind: ink`, `text.bounds_px`,
  unverified without Segoe WP).
- **Contact sheet**: one PNG with native | Flutter | difference per still
  (`pixels.contact_sheet`).
- **Frames unavailable**: if the frames can't be fetched, the output carries a
  `frames_unavailable` note and the structured findings stand on their own.

### `check`

```text
wpfidelity check COMPONENT|--all [--scenario ID] [--target T] [--max-findings N]
                 [--baseline GIT_REF] [--candidate DIR] [--pixels auto|on|off]
```

With `--all`, components without reference packs are skipped with an
`uncaptured` note. `--candidate` reuses a `render` output instead of
rendering.

Render, diff and (when frames exist) pixel diff. Exit 0 or 1.

```json
{"command": "check", "ok": true,
 "components": [{"component": "toggle-switch", "target": "tester", "ok": true,
                 "counts": {...}, "score": 100.0, "candidate": "..."}],
 "findings": [ ...top findings across components... ], "truncated": false,
 "elapsed_ms": 11234.0}
```

With `--baseline REF`, `check` also renders the widget code at `REF` in a
temporary git worktree. Only `lib/` and `pubspec` come from `REF`; the current
`tools/wpfidelity/flutter` and `components` are overlaid so both sides are
measured the same way. Both renders are diffed against the same reference
packs.

Each component entry adds:
- `baseline: {ref, commit, counts}`
- `changed: {added, removed, changed: [{before, after}]}`
- `changed_counts`

`ok` is true when nothing changed. Findings are matched by `id` and `target`;
a finding counts as changed when its `actual`, `delta` or `waived` differs.
The baseline must contain the probe hooks the current scene uses (for the
toggle, the painter getters from #79), or the baseline render fails with
`render_failed`.

### `explain`

```text
wpfidelity explain FINDING_ID [--target T] [--candidate DIR]
```

```json
{"command": "explain", "ok": true, "finding": {...},
 "images": {"native": "C:/.../native-crop.png", "flutter": "C:/.../flutter-crop.png", "difference": "C:/.../diff-crop.png"},
 "spec": {"value": 69.0, "provenance": {"file": "Generic.xaml", "template": "ToggleSwitchButton", "element": "SwitchThumb", "attribute": "TranslateTransform.X"}},
 "dart": {"key": "WpToggleSwitch.thumbKey", "file": "lib/src/wp_toggle_switch.dart", "line": 123},
 "native": {"element": "SwitchThumb", "instance": "Wifi"}}
```

Re-runs the diff for the finding's scenario and returns:
- `finding`: the raw (uncollapsed) finding.
- `images`: 4× crops of the nearest still around the node, as native,
  Flutter and difference.
- `spec`: the matching `spec.json` values or storyboard, with provenance.
- `dart`: for `key:` parts, the key's definition, where it is used (with
  context) and the `style:` definition it uses. For `adapter:` parts, the
  adapter, with a reminder to fix the widget, not the adapter.
- `native`: the element, plus both node records.

Images are null with a `frames_unavailable` note when frames are absent.

### `golden`

```text
wpfidelity golden check  COMPONENT|--all [--scenario ID] [--target tester|chrome|all] [--max-findings N]
wpfidelity golden update COMPONENT|--all [--scenario ID] [--target ...] --reason TEXT
```

Regression goldens are Flutter's own last approved output per target, stored
under `tools/wpfidelity/goldens/<component>/<target>/<scenario>/`:
- `tree.json` and `motion.jsonl`: compared exactly. These are the primary
  check.
- `strip.png`: one tile per strip time (rest before input, every native
  sample while anything moves, rest after), cropped to the mapped instances.
- `strip.json`: times, crop, per-frame SHA-256, and the version keys
  (`flutter`, `chrome`, `renderer`, `font`).

Goldens always render with the package's Selawik, so they can be committed
and match on any machine. They are not the native reference: never use them
to judge fidelity.

**`check`** exits 0 or 1. Findings have `kind: golden`:
- motion and geometry: the changed series or node, the worst time, the
  golden value and the new value;
- pixels: the frame time, the differing region and the nearest node. Frames
  are compared exactly; #86 showed byte-stable output.

With `--target all` it also compares tester against chrome. Numeric data must
be identical. Pixels must agree outside text and a 1 px band around every
node edge; the edges are taken from the tree, at the node's position at that
frame's time. One exception is explained by a `fallback_baselines` note
instead of a finding: Selawik's `hhea` and Windows vertical metrics differ, so
desktop Skia and CanvasKit place text baselines up to about 0.8 px apart.
Segoe WP's tables agree.

**Errors (exit 2):**
- `golden_missing`: no goldens for a scenario yet.
- `golden_stale`: the Flutter, Chrome, renderer, font or host `platform` key
  differs from the current one. The goldens are stale, not failing: review and
  update. Text metrics depend on the host OS, so goldens are valid only on the
  OS that recorded them.

**`update`** needs `--reason`. It refuses (exit 2, `usage`) when tracked files
outside the golden directory have uncommitted changes, so goldens always
match a commit. It appends the reason, the commit and the versions to
`goldens/GOLDEN_LOG.md`.

The tester goldens' numeric data is also checked by
`flutter test --tags golden` (`test/fidelity_golden_test.dart`). That test is
skipped as stale under a different Flutter version.

### `score`

```text
wpfidelity score COMPONENT|--all [--target T] [--baseline GIT_REF] [--write-scoreboard] [--append-history] [--pixels ...]
```

The definition is version 1, in `tools/wpfidelity/scoring.toml`, and any
change bumps `score_version`.
- **Checks:** every structured, pixel and motion check scores 1 within
  tolerance, falling linearly to 0 at tolerance plus a span for its unit.
  The spans are px 8, ms 100, levels 32, `pixel_fraction` 0.05,
  opacity 0.25, scale 0.1, deg 10, weight 300; equality checks score 1 or 0.
  A missing node or series scores 0.
- **Categories and weights:** motion 30, geometry 25 (including structure),
  colour 15, typography 15 (`text`), pixels 15. A category is the mean of its
  checks; a component is the weighted mean × 100.
- **The 100 cap:** a component is 100 only if every check is within
  tolerance, otherwise at most 99.9. Waived findings still cost points.
- **Typography** counts only with Segoe WP; otherwise it is reported as
  `unverified` and excluded, with a `typography_unverified` note.
- **Not scored:** `reference_disagrees` checks, because they measure the
  reference, not the widget.
- **Package score:** the mean over every control the package ships
  (`[package] components` in `scoring.toml`). A control with no reference
  packs, or not yet set up under `components/`, counts 0 and is listed in
  `missing`. With several targets, a component counts its lowest target
  score.
- **Missing node:** scores 0 for every check it would have had, so losing a
  node never scores better than measuring it wrong.

```json
{"command": "score", "ok": true, "score_version": 1, "weights": {...}, "spans": {...}, "package": 97.68, "missing": [],
 "components": [{"component": "toggle-switch", "target": "tester", "score": 97.73, "raw": 97.7281,
                 "categories": {"motion": {"score": 0.924269, "checks": 32, "failing": 4, "weight": 30}, ...},
                 "all_within_tolerance": false, "verified_typography": true, "worst": {...finding...},
                 "baseline": {"ref": "748a647^", "commit": "...", "score": 60.72, "delta": {"score": 37.01, "categories": {...}}}}],
 "lowest": [...]}
```

**Behaviour:**
- **Exit code:** 0 unless a tool error occurs. The score informs; tolerances
  decide pass or fail.
- **Reproducibility:** the same inputs give the same output, bit for bit,
  apart from `elapsed_ms`.
- **`--write-scoreboard`** regenerates `research/fidelity/SCOREBOARD.md` and
  `scoreboard.json`.
- **`--append-history`** adds the run to `history.jsonl`. Run it on each merge
  to `master`. With `--baseline`, the baseline run is recorded first, at its
  own commit.
- **`check`** includes `score` and `score_version` per component; `diff`
  includes a full `score` block.

### `study`

```text
wpfidelity study list
wpfidelity study [--python EXE] run STUDY SCRIPT [-- ARGS...]
wpfidelity study [--python EXE] test STUDY
```

Reaches the evidence-study tools in `tools/wpfidelity/studies`. `list`
returns every study's scripts (with their docstring summaries), Dart entry
points and tests, and the fixtures.

`run` and `test` run with the repository root as the working directory,
under `--python` (default: the current interpreter). They return `argv`,
`exit_code` and the last 40 lines of `stdout_tail` and `stderr_tail`. A
non-zero exit is exit 2, `study_failed`, with the same fields in
`error.details`. A study's own output formats are unchanged; this command
only wraps them in the envelope.

### `track` (#128)

```text
wpfidelity track fit FRAMES_DIR [--spec SPEC] [--family NAME ...]
wpfidelity track synth --out DIR [--kind flip|slide|all] [--profile P] [--seed N] [--repeats N]
wpfidelity track gate1 [--seeds 1-10] [--kind ...] [--profile emulator,lumia] [--jobs N]
```

Measures shell motion (live tile flips and cycles) from screen captures by
fitting **one parametric curve** to tracked **edge positions** across repeats.
It never estimates a per-frame angle. Needs Pillow. The model, the projection
conventions and their assumptions are in the `wpfidelity/track.py` docstring.

**`fit`** reads `FRAMES_DIR/frames.json` (`{"frames": [{"file", "t_ms", "repeat"}]}`,
with host timestamps) and a spec (default `FRAMES_DIR/spec.json`):
- `kind`: `flip` or `slide`.
- `region`: `[x, y, w, h]` in capture px. It must hold only the tile, on the
  dark-theme background.
- `start_deg`, `end_deg`: flip angles (default 0 and 180).
- `families`: candidate easings (`linear`, `cubic-bezier`, `<Kind>/<Mode>`).
- `clock`: `vsync` (default) or `continuous`.
- `t0_kind`: `injection` or `pixel_onset`.
- `acceptance`: `{rms_px, max_px, max_flagged_frames}`.
- `holdout`: default `["r03"]`.
- `px_per_logical`, `levels`.

Exit 0 when the best family passes acceptance, else 1 (exit 2 for usage,
`config_invalid`, `environment`).

```json
{"command": "track", "ok": true, "action": "fit", "kind": "flip", "clock": "vsync",
 "capture": {"median_interval_ms": 21.6, "fps": 46.4, "p10_interval_ms": 16.3, "p90_interval_ms": 26.1, "timing_qualified": true},
 "frames": {"total": 172, "used": 138, "thin": 4, "width_unmeasured": 6, "flagged": [], "face_mismatches": 0},
 "repeats": [{"id": "r01", "rejected": false, "holdout": false, "t0_ms": 9776.0, "t0_uncertainty_ms": 1.1, "phase_ms": 2.4, "rms_px": 0.04, "max_px": 0.12},
             {"id": "r04", "rejected": true, "reason": "capture gap 32.4 ms inside the motion window exceeds 1.5x the median interval (21.6 ms)"}],
 "holdout": [{"id": "r03", "rms_px": 0.04, "max_px": 0.11}],
 "best": {"family": "ExponentialEase/EaseInOut", "duration_ms": 420.9, "duration_uncertainty_ms": 0.5,
          "easing": {"type": "ExponentialEase", "mode": "EaseInOut", "Exponent": 3.01}, "t50_ms": 210.4, "t90_ms": 301.2,
          "perspective": {"d_px": 524.9, "d_logical": 699.9}, "geometry": {"top": 18.0, "height": 129.75, "width": 129.75, "axis": 0.5},
          "rms_px": 0.038, "max_px": 0.10, "residual_rms_by_component": {...}, "correlation": {"T~Exponent": 0.98}},
 "families": [{"family": "...", "rms_px": 0.038, "bic": -2221.7, "duration_ms": 420.9, "easing": {...}}],
 "acceptance": {"rms_px": 1.0, "max_px": 2.5, "passed": true, "reasons": []},
 "row_hints": {"source": "tracked", "t0_kind": "pixel_onset", "uncertainty_ms": 21.6, "uncertainty_px": 0.05, "latency_claimed": false}}
```

- **Residuals:** all residuals are pixels (edge positions and widths, or the
  slide's visible front height). Families are ranked by BIC.
- **Evidence rules** (plan section "Evidence rules"):
  - A repeat is rejected when a capture gap inside its motion window exceeds
    1.5× the median interval, or when its first or last frame is not at rest.
  - `r03` is held out and confirmed with the curve frozen.
  - Below 40 fps a `timing_unqualified` note is added.
  - Frames whose residual exceeds `outlier_px` (3) are excluded and listed
    under `flagged`. Flagged frames fail acceptance unless allowed by
    `max_flagged_frames`.
- **`t0_ms`** is the host time of the animation start plus the capture
  latency. Only gate 2 separates the latency.
- **`clock_check`** (`vsync` only): in this mode timestamps only choose
  ticks, so `frame_period_ms` sets the time scale. The check regresses host
  time on the assigned tick and fails acceptance when the implied period
  disagrees. Its resolution is about 0.6% (1-sigma) at 47 fps with 4
  repeats, so a 1% period error (+1% on T) can pass unnoticed.
- **Times:** `best` has `t10_ms`, `t50_ms`, `t90_ms` and `span_10_90_ms`.
  For flat-tailed easings, T and times measured from the fitted start trade
  against the easing parameter; the 10-90% span is the robust duration.
- **Hold-out:** acceptance fails when no held-out repeat was confirmed.
- **`row_hints`** maps the result onto tracked motion rows (#124).
- **Uncertainties** are formal 1-sigma values from the fit covariance, and
  optimistic. Gate 1 gives the empirical error.

**`synth`** writes Pillow-rendered marker-art captures with exact truth
(`<kind>-<profile>/` with `frames.json`, `spec.json`, `truth.json` and
480×800 PNGs scaled by the profile). Profiles:
- `emulator`: 20 fps.
- `lumia`: 47 fps, 0.75× area-exact downscale, 0.6 px blur.
- `lumia-box`: the same through Pillow's non-area-preserving BOX resize, as a
  stress case.

Every profile includes RGB565, vsync-quantised content, irregular intervals
and timestamp noise. `synth` never overwrites `--out`.

**`gate1`** runs validation gate 1 (synthesise, extract, fit, compare with
truth) over seeds and returns `table` (median and worst per kind and
profile: duration, t50, t90, trajectory px, rms, max, t0), `failures` and
`cases`. Exit 1 when any case misses `track_synth.GATE1`. It is
Pillow-synthetic and shares the projection code with the fitter, so it
validates the extractor and the fitter, not the projection convention.
**Gate 2** (the native calibration page against FidelityProbe,
`track.compare_to_probe`) must pass before any shell number is accepted.

## Stability

- Fields may be added in a minor version; existing fields keep their meaning.
- Finding ids are stable across runs for the same node and property.
- Every command is deterministic for the same inputs, apart from
  `elapsed_ms` and temporary paths.
