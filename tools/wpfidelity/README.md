# wpfidelity

A harness-agnostic testbench that reports where a `wp_pivot_flutter` control
differs from the real Windows Phone control, in units an agent can act on:
node, property, expected, actual and time. Tracking issue: #68.

- **Interface**: [CONTRACT.md](CONTRACT.md). Every command prints exactly one
  JSON object on stdout and exits 0 (pass), 1 (fidelity failures) or
  2 (tool or environment error).
- **Configuration**: [wpfidelity.toml](wpfidelity.toml). Put machine paths
  (for example `glance_app`) in `wpfidelity.local.toml`, which git ignores.

## Run

```sh
pip install -e tools/wpfidelity         # once; or set PYTHONPATH=tools/wpfidelity
python -m wpfidelity doctor
python -m wpfidelity check toggle-switch
```

For the fix loop agents and people follow, see [AGENTS.md](../../AGENTS.md).

## What is here

| command | does | needs |
|---|---|---|
| `doctor`, `list` | what works on this machine; components, scenarios, pack status | Python |
| `check` | `render` + `diff` (+ pixel diff); `--baseline REF` shows only what changed | Flutter |
| `diff`, `explain` | ranked findings; one finding's crops, spec provenance and Dart line | Flutter, Pillow |
| `render --target tester\|chrome\|all` | Flutter candidate packs: headless `flutter test`, or real CanvasKit in pinned headless Chrome | Flutter (+ Chrome, auto-installed) |
| `golden check\|update` | Flutter's own regression goldens: numeric data and frame strips | Flutter |
| `score` | the fidelity score and scoreboard (`research/fidelity/`) | Flutter |
| `spec` | expected values from Toolkit and SDK XAML | Python (+ local WP SDK) |
| `capture` | native reference packs from the emulator | Windows, WP SDK, Glance, emulator |
| `study list\|run\|test` | the evidence-study tools behind the published research ([`studies/`](studies)) | study dependencies |
| `track fit\|synth\|gate1` | shell motion (live tiles) from captures: one parametric curve fitted to tracked edges; validation gate 1 | Pillow |

Source layout. This directory holds every fidelity tool in the repository;
`tools/` has nothing else.
- `wpfidelity/`: the CLI.
- `fixtures/`: the native reference apps
  ([`fixtures/README.md`](fixtures/README.md)).
- `studies/`: the pre-testbench evidence pipelines behind the published Pivot,
  Start-screen and component research
  ([`studies/README.md`](studies/README.md)).
- `schema/`: the pack format.
- `components/<id>/`: the node map, tolerances and scene for each component.
- `native/`: the C# probe.
- `flutter/`: the Dart probe, the `flutter test` entry point and the Chrome
  web harness.
- `goldens/`: regression goldens.
- `spikes/`: findings from #69, #70 and #86.

## Pack storage policy

This policy (#73, extending the media policy in #9) makes the testbench work
on a fresh clone and in CI without putting Microsoft-rendered pixels in git or
in the pub.dev archive.

| what | where | why |
|---|---|---|
| `pack.json`, `tree.json`, `motion.jsonl`, `inputs.jsonl`, `frames.json` | git, `research/packs/<component>/<scenario>/` | Small structured measurements (numbers, ids, times). Everything `check` needs. |
| `spec.json` | git, `research/packs/<component>/spec.json` | Values read from the MS-PL Toolkit XAML, plus resolved theme values (colours, sizes) from the local SDK, each with provenance. |
| `frames/*.png` (native stills) | GitHub Release bundle, downloaded on demand | Microsoft-rendered pixels, including Segoe WP glyphs. Never in git. |
| candidate packs (Flutter renders) | a fresh temp directory per `render` | Regenerated on demand; never written into the repository. |
| Toolkit or SDK binaries, SDK XAML, Segoe WP fonts | never stored | Restored from pinned, hash-checked sources (`Restore-Toolkit.ps1`, `wpfidelity.sources`) or read from the local install. |

- **Location**: `research/packs/<component>/<scenario>/`, configured as
  `paths.packs` in `wpfidelity.toml`.
- **Release tags** follow the existing `<topic>-evidence-YYYY-MM-DD`
  convention: `fidelity-frames-<component>-YYYY-MM-DD`. Each release has one
  asset, `<component>-frames.zip` (`<scenario>/frames/*.png`), and a
  `SHA256SUMS` inventory. `frames.json` names the bundle in `bundle`
  (`<tag>/<asset>`). Existing evidence releases keep their names.
- **Fetch behaviour**: when a check needs frames, `wpfidelity` downloads the
  bundle named in `frames.json` (with `gh release download`, or plain HTTPS
  for public releases), extracts it into the pack's `frames/` directory, and
  verifies every PNG against the SHA-256 in `pack.json`. A mismatch is a tool
  error (exit 2). If the bundle is absent or cannot be downloaded, structured
  checks still run, and the output carries a non-fatal `frames_unavailable`
  note instead of pixel findings.
- **Ignore rules**: `.gitignore` excludes `research/packs/**/frames/` and
  `research/packs/**/*.png`. `.pubignore` already excludes `/research/` and
  `/tools/`, so no pack or tool ships to pub.dev.

**Licence position** (to be confirmed by the owner on #73):

- **Structured measurements** (bounds, colours, timings, sampled animation
  values) are factual observations of a running control, recorded by this
  project's own probe. They are kept in git under the repository licence,
  with the observed platform and versions in `pack.json`.
- **`spec.json`** quotes values from Windows Phone Toolkit XAML, which is
  MS-PL licensed (`licenses/MS-PL.txt`); provenance names the file and hash.
  Theme values from the SDK are recorded as resolved facts (a colour, a font
  size), never as copies of SDK files.
- **Frames** are screenshots of Microsoft software, kept only for research
  comparison. They stay out of git and the package, and live in GitHub
  Release bundles like the existing evidence releases.

## Test

```sh
python -m unittest discover -s tools/wpfidelity -p "test_*.py"
```

## MCP server

`python -m wpfidelity.mcp` serves the CLI over MCP (stdio). There is one tool
per command: `fidelity_doctor`, `fidelity_list`, `fidelity_check`,
`fidelity_explain`, `fidelity_diff`, `fidelity_render`, `fidelity_capture`,
`fidelity_spec`, `fidelity_validate`, `fidelity_golden` and `fidelity_score`.
Each tool returns the CLI's JSON unchanged, with PNGs under 512 KiB attached as
images. Exit 1 (fidelity findings) is a successful call; exit 2 sets `isError`.
Python 3.11 or newer is the only requirement; run it from the repository
root.

**Claude Code**: the checked-in [`.mcp.json`](../../.mcp.json) registers the
server for this repository. Approve it when prompted, or check it with
`claude mcp list`.

**Codex CLI** (`~/.codex/config.toml`):

```toml
[mcp_servers.wpfidelity]
command = "python"
args = ["-m", "wpfidelity.mcp"]
env = { PYTHONPATH = "tools/wpfidelity" }
cwd = "/path/to/wp_pivot_flutter"
```

**Any other MCP client**: run `python -m wpfidelity.mcp` with
`PYTHONPATH=tools/wpfidelity` and the repository root as the working
directory.
