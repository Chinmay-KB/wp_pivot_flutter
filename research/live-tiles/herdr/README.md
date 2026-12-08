# herdr launch kit: live tiles Wave 1

This starts the Wave 1 workstreams of the live tiles plan
([`../PLAN.md`](../PLAN.md), #134) as parallel Claude Code agents in
[herdr](https://herdr.dev). Each pane gets its own git worktree, issue and
model.

## When

After Freeze B has merged, which follows the device spikes in #126. Panes
started earlier would code against an API that is about to change.

## How

1. Start herdr and open a Git Bash pane.
2. From the repository root, run:

   ```bash
   research/live-tiles/herdr/launch.sh               # all eight panes
   research/live-tiles/herdr/launch.sh tiles sched   # or only some
   ```
3. Watch progress with `herdr agent list`. Read a pane with
   `herdr agent read <name>`.

Each pane opens a PR and stops. The orchestrator reviews and merges, and owns
the shared files.

| Pane | Issue | Model | Worktree |
|---|---|---|---|
| `capture` | #127 | claude-sonnet-5-5 | `D:/wpwork/capture` (Glance repo) |
| `fixture` | #136 | claude-sonnet-5-5 | `D:/wpwork/fixture` |
| `tracker` | #128 | claude-opus-5-5 | `D:/wpwork/tracker` |
| `bench` | #129 | claude-sonnet-5-5 | `D:/wpwork/bench` |
| `tiles` | #130 | claude-opus-5-5 | `D:/wpwork/tiles` |
| `sched` | #131 | claude-sonnet-5-5 | `D:/wpwork/sched` |
| `edit` | #132 | claude-opus-5-5 | `D:/wpwork/edit` |
| `launcher` | #133 | claude-sonnet-5-5 | `D:/wpwork/launcher` (wp-launcher repo) |

## Settings

These environment variables override the defaults:

| Variable | Default | Meaning |
|---|---|---|
| `WP_PKG_REPO` | `C:/Users/Chinmay/wp_pivot_flutter_site` | Package checkout that worktrees branch from |
| `WP_WORK` | `D:/wpwork` | Where worktrees go. Drive C: is nearly full |
| `WP_PERMISSION_MODE` | `acceptEdits` | Claude Code permission mode for every pane |

Every pane gets [`prompts/_common.md`](prompts/_common.md), which holds the
rules (owned paths, shared files, device lease, accuracy, no attribution),
followed by its own prompt in [`prompts/`](prompts).
