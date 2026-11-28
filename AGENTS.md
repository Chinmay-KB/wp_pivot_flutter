# AGENTS.md

Instructions for coding agents working on `wp_pivot_flutter`, a Flutter
package that reproduces Windows Phone 8 controls. The goal is fidelity: each
Flutter control should match the real Windows Phone control in geometry,
colour, typography and motion.

## The testbench: `wpfidelity`

`tools/wpfidelity` measures where a Flutter control differs from the native
Windows Phone control. It reports each difference as a **finding**: node,
property, expected, actual, delta and time. You don't need to look at images
or read the tool's source to use it. Full interface:
[`tools/wpfidelity/CONTRACT.md`](tools/wpfidelity/CONTRACT.md).

Run it from the repository root (Python 3.11+, Flutter on PATH):

```sh
export PYTHONPATH=tools/wpfidelity      # PowerShell: $env:PYTHONPATH = "tools/wpfidelity"
python -m wpfidelity doctor             # what works on this machine
python -m wpfidelity list               # components and scenarios
python -m wpfidelity check toggle-switch
```

Or use the MCP server in [`.mcp.json`](.mcp.json) (`fidelity_check`,
`fidelity_explain`, ...). Every command prints **one JSON object**:
- exit **0**: everything is within tolerance;
- exit **1**: there are findings;
- exit **2**: tool or environment error (read `error.code` and
  `error.message`).

The native reference is already in git (`research/packs/<component>/`). You
never need the emulator to check or fix a widget.

Everything for fidelity work is under `tools/wpfidelity/`:
- `wpfidelity/`: the CLI.
- `components/`: maps, tolerances and scenes.
- `fixtures/`: the native reference apps.
- `studies/`: the older evidence pipelines behind the published research.
  Reach them with `wpfidelity study`, but don't use them for new work.
- `goldens/` and `schema/`.

`tool/` holds only release scripts.

## The fix loop

1. **Check.** `python -m wpfidelity check <component>`. Read
   `findings`, most severe first. Each one carries a `message` such as
   `bluetooth.thumb.x (relative to bluetooth.root) expected 421 actual 432`.
   - `id`: pass it to `explain`.
   - `category`: structure, geometry, motion, colour, text or pixels.
   - `node`: `<instance>.<part>`, for example `wifi.thumb`.
   - `property`, `expected`, `actual`, `delta`, `unit`, `tolerance`.
   - `t_ms`: for motion, milliseconds after the touch-down.
   - `hint`: for motion, which duration or easing fits best.
   - `occurrences` and `also`: the same root cause seen in other
     scenarios, instances or parts. Fix it once.
2. **Explain, if needed.** `python -m wpfidelity explain <finding id>`.
   Returns enlarged native, Flutter and difference crops; the expected
   value's source (Toolkit/SDK XAML, with element and attribute); and the
   **Dart file and line** to change.
3. **Change the widget** (`lib/src/...`). Fix the cause, not the symptom: one
   finding with many occurrences is usually one constant. **Fix structure and
   geometry first, then re-check before chasing pixels**: pixel `region`
   findings are usually the visible side effect of a geometry finding (a 2 px
   offset shows up as thin strips at both edges of the part). For painted parts
   (`flutter: adapter:` in the map), `explain` lists the widget's geometry
   constants; the layout code that positions them is in the same file.
4. **Check again.** Repeat until `ok` is true.
5. **Prove you changed nothing else.**
   `python -m wpfidelity check <component> --baseline <ref>` lists only the
   findings that differ between `<ref>` and your working tree: added, removed
   or changed. Use `origin/master` to show your branch's net effect. For a
   refactor that must not change rendering, compare against the commit before
   it: zero changes is the proof.
6. Always finish with `flutter analyze`, `flutter test` and
   `python -m unittest discover -s tools/wpfidelity -p "test_*.py"`, whether or
   not you open a PR.

**Reading the summary.** `ok` and the exit code count only unwaived, verified
findings. `checks.passed` is lower than `checks.total` when waived findings
exist: a waiver excuses the finding, it does not make the check pass. One
waiver in `tolerances.toml` can cover several findings (for example a drag's
tracking and its duration).

## Stop conditions

Stop and report (in the issue or PR) instead of continuing when:

- **All findings are within tolerance.** You are done.
- **A finding has `kind: reference_disagrees`.** The native measurement
  disagrees with the source spec, so the reference needs attention (a new
  capture or a spec fix), not the widget. Never tune the widget toward it.
- **Text findings are `unverified`.** Segoe WP isn't installed (see `doctor`).
  They don't fail the check. Don't adjust typography until they're verified.
- **The finding asks for something the widget cannot do** without changing
  its public API. Ask first.

## Rules that are easy to break

- **Never weaken a tolerance** to make a check pass. Fix the widget. If a
  finding truly cannot be fixed, add a **waiver** to
  `tools/wpfidelity/components/<component>/tolerances.toml`, with `node`,
  `property`, a written `reason`, an issue link and a `max_delta` cap.
- **Never edit the probe or a scene adapter to clear a finding.**
  `tools/wpfidelity/flutter/` and `components/<component>/scene.dart` measure
  the widget. Painted parts are read from the widget's own painter getters
  (for example `ToggleTrackPainter.thumbRect`), and those are what you change.
- **Never edit a reference pack by hand** (`research/packs/`). Packs are
  captured with `wpfidelity capture` (Windows + emulator only) and validated.
- **Never commit** Microsoft SDK or Toolkit binaries, Segoe WP font files, or
  native frame PNGs. Frames live in `fidelity-frames-*` releases.
- Keep the public API of `package:wp_pivot_flutter` stable unless an issue
  says otherwise. The package's minimum Flutter is 3.22 (CI checks it).
- **Never publish to pub.dev.** The owner does that.

## Adding a scenario

1. Add it to the fixture's `scenarios.json` (`tools/wpfidelity/fixtures/native_<fixture>/`): an
   `id` and its `actions` (`tap`, `swipe`, `hold`, `wait`, `key`) in 480×800
   page coordinates.
2. On the Windows machine with the emulator, run
   `python -m wpfidelity capture <component> --scenario <id> --repeat 2` and
   check the `repeat` block (tree identical, motion within tolerance).
3. Commit the structured pack files. `frames/` is git-ignored: publish the
   stills with the next `fidelity-frames-<component>-YYYY-MM-DD` release, and
   set `bundle` in `frames.json`.
4. `python -m wpfidelity check <component> --scenario <id>`.

## Adding a component

See [`tools/wpfidelity/README.md`](tools/wpfidelity/README.md). In short:
- Link `tools/wpfidelity/native/FidelityProbe.cs` into the fixture.
- Write `components/<component>/component.toml` and `map.json` (node ids
  `<instance>.<part>`; Flutter side `key:`, `adapter:` or `root:`).
- Write `scene.dart` (mirror the fixture page; adapters read painter
  getters) and register it in `tools/wpfidelity/flutter/scenes.dart`.
- Then run `wpfidelity spec <component>` and `wpfidelity capture <component>`.

## Working rules for the fidelity milestone

The tracking issue is #68.
- **Branches and PRs:** one issue per branch (`fidelity/<n>-<slug>`) and one
  PR per issue, with `Closes #N`.
- **Wrong premises:** if an issue's premise turns out wrong, write the
  finding on that issue and adjust the dependent issues. Don't work around
  it silently.
- **Emulator:** one owner at a time. `capture` refuses to run while another
  emulator bridge is attached.
