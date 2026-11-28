# Flutter probe

Test-only Dart code that renders a component scene and dumps the same
`tree.json` and `motion.jsonl` as the native probe, so `diff` compares
structured data. Nothing here ships in the package.

- `probe.dart`: map.json-driven snapshot of every mapped node. Widgets are
  found by `key:<ValueKey>`; painted parts by `adapter:<name>` functions from
  the scene; the instance itself by `root:`. Text nodes carry the resolved
  `TextStyle`, line bounds and first alphabetic baseline. Motion is sampled
  at the reference `t_ms` values after replaying `inputs.jsonl` with
  `TestGesture` on the fake clock (t = 0 at the first pointer down), so no
  clock alignment is needed.
- `scenes.dart`: component id -> scene. Each scene lives in
  `components/<component>/scene.dart` and mirrors the native fixture page at
  480x800, device pixel ratio 1.
- `render_test.dart`: the entry point `wpfidelity render` drives with
  `--dart-define=WPF_REQUEST=<request.json>`. It writes raw files that
  `wpfidelity.candidate.finalize` turns into a candidate pack.
- Fonts: Segoe WP from the local font directory when all six faces are
  present (never committed; `font: segoe-wp`), otherwise the package's
  Selawik (`font: selawik-fallback`).

Run by hand:

```sh
flutter test --no-pub tools/wpfidelity/flutter/render_test.dart --dart-define=WPF_REQUEST=request.json
```
