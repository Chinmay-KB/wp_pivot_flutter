---
name: wp-fidelity
description: Make a wp_pivot_flutter control match the native Windows Phone control using the wpfidelity testbench (check, explain, fix, re-check). Use when asked to fix fidelity findings, improve a control's match with Windows Phone, or run wpfidelity.
---

# wp-fidelity: the fix loop

Run from the repository root with `PYTHONPATH=tools/wpfidelity` (or use the
`fidelity_*` MCP tools from `.mcp.json`). Every command prints one JSON
object. Exit 0 means within tolerance, 1 means findings, 2 means a tool
error; read `error.message`.

1. `python -m wpfidelity check <component>` (for example `toggle-switch`).
   Read `findings` top-down. Each has `message`, `node`
   (`<instance>.<part>`), `property`, `expected`, `actual`, `delta`, and
   `t_ms`/`hint` for motion. `occurrences` > 1 means one root cause.
2. If the fix isn't obvious, run `python -m wpfidelity explain <id>`. It
   returns the Dart file and line, the source spec value with provenance,
   and native/Flutter crops.
3. Change the widget in `lib/src/`. Never change the probe, the scene
   adapters, tolerances or reference packs to clear a finding.
4. Re-run `check` until `ok` is true. Then run
   `check <component> --baseline origin/master` to show only what your change
   altered.
5. Finish with `flutter analyze`, `flutter test`, and
   `python -m unittest discover -s tools/wpfidelity -p "test_*.py"`.

Stop and report instead of tuning when:
- a finding has `kind: reference_disagrees`: the reference needs fixing;
- text findings are `unverified`: Segoe WP is missing;
- a fix needs a public API change.

Full rules: `AGENTS.md`. Interface: `tools/wpfidelity/CONTRACT.md`.
