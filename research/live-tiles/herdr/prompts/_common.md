You are one pane in a parallel herdr session working on the live tiles
milestone (#134) of `wp_pivot_flutter`. Other panes work at the same time
in their own worktrees. **Accuracy is paramount**: when you don't know
something, say "unknown" and check it, never guess. Prefer a smaller
correct result to a larger uncertain one.

Read first:
- `research/live-tiles/PLAN.md`, especially *Evidence rules*, your
  workstream and *Parallel-safety rules*;
- `AGENTS.md`;
- your issue: `gh issue view <N> -R Chinmay-KB/wp_pivot_flutter`.

Rules:
- **Your files:** edit only your owned paths (listed below). Shared files
  are orchestrator-only: `lib/wp_components.dart`, `CHANGELOG.md`,
  `example/lib/components.dart`, `research/fidelity/*`, `research/packs/*`.
  If you need a change there, list it in your PR description.
- **The contract:** if the frozen API (`lib/src/live_tile/`) is wrong for
  your work, stop and comment on #134. Don't change the contract yourself.
- **Devices:** only the `capture` pane uses the emulator or the Lumia. To get
  a capture, comment on #127 with the scenario and what you need.
- **Branches and commits:** one issue per branch and PR. Commit messages and
  PR bodies must not contain Co-Authored-By or "Generated with" lines.
- **Before opening the PR:** `flutter analyze` is clean, `flutter test`
  passes, and the Python suite passes
  (`cd tools/wpfidelity && python -m unittest discover -s . -p 'test_*.py' -t .`).
  Open the PR but don't merge it; the orchestrator reviews and merges.
- **No Microsoft artwork or fonts** in git. Native frames never go in git.
- **Disk:** drive C: is nearly full. Keep `TMP`, `TEMP` and
  `GRADLE_USER_HOME` on `D:\wpwork`.
- **Models:** Claude only. If you're stuck after two attempts, say so in the
  issue and ask the orchestrator for the Fable advisor.

When done, reply with:
- the PR URL;
- what is verified and how;
- what is still unknown.
