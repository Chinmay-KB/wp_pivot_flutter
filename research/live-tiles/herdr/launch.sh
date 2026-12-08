#!/usr/bin/env bash
# Start the live tiles Wave 1 panes in herdr (#134). Run from a pane inside
# herdr, in Git Bash, after Freeze B has merged:
#
#   research/live-tiles/herdr/launch.sh            # every pane
#   research/live-tiles/herdr/launch.sh tiles sched  # only these
#
# Each pane gets its own git worktree under D:/wpwork and a Claude Code agent
# with the lane's model, then its prompt. Prompts are sent without waiting,
# so the panes work in parallel; watch them with `herdr agent list`.
set -euo pipefail

test "${HERDR_ENV:-}" = 1 || { echo "Run this from a pane inside herdr." >&2; exit 2; }
command -v jq >/dev/null || { echo "jq is required." >&2; exit 2; }

KIT="$(cd "$(dirname "$0")" && pwd)"
PKG="${WP_PKG_REPO:-C:/Users/Chinmay/wp_pivot_flutter_site}"
WORK="${WP_WORK:-D:/wpwork}"
PERMISSION="${WP_PERMISSION_MODE:-acceptEdits}"

# name | repo | branch | model | base
PANES="
capture|C:/Users/Chinmay/wp-mirror|lt/capture|claude-sonnet-5-5|origin/main
fixture|$PKG|lt/fixture-e2|claude-sonnet-5-5|origin/master
tracker|$PKG|lt/tracker-gate2|claude-opus-5-5|origin/master
bench|$PKG|lt/bench|claude-sonnet-5-5|origin/master
tiles|$PKG|lt/tiles|claude-opus-5-5|origin/master
sched|$PKG|lt/sched|claude-sonnet-5-5|origin/master
edit|$PKG|lt/edit|claude-opus-5-5|origin/master
launcher|$WORK/wp-launcher|lt/adapters|claude-sonnet-5-5|origin/main
"

want() { [ "$#" -eq 0 ] && return 0; for w in "${SELECTED[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
SELECTED=("$@")

echo "$PANES" | while IFS='|' read -r name repo branch model base; do
  [ -n "$name" ] || continue
  if [ "${#SELECTED[@]}" -gt 0 ] && ! want "$name"; then continue; fi
  path="$WORK/$name"
  git -C "$repo" fetch -q origin
  git config --global --get-all safe.directory | grep -qx "$path" || git config --global --add safe.directory "$path"
  created="$(herdr worktree create --cwd "$repo" --branch "$branch" --base "$base" --path "$path" --label "$name" --no-focus)"
  pane="$(echo "$created" | jq -r '.result.root_pane.pane_id // .result.pane.pane_id // empty')"
  [ -n "$pane" ] || { echo "$name: no pane id in: $created" >&2; exit 1; }
  # herdr panes on Windows start PowerShell.
  herdr pane run "$pane" "\$env:TMP='D:/wpwork/tmp'; \$env:TEMP='D:/wpwork/tmp'; \$env:GRADLE_USER_HOME='D:/wpwork/gradle'" >/dev/null 2>&1 || true
  herdr agent start "$name" --kind claude --pane "$pane" --timeout 120000 -- --model "$model" --permission-mode "$PERMISSION"
  # A first run in a repo Claude Code hasn't seen asks whether to trust it;
  # the prompt then fails. Answer the pane and rerun the printed command.
  if herdr agent prompt "$name" "$(cat "$KIT/prompts/_common.md" "$KIT/prompts/$name.md")" >/dev/null; then
    echo "started $name ($model) in $path"
  else
    echo "$name: agent started but not prompted; answer its pane, then:" >&2
    echo "  herdr agent prompt $name \"\$(cat $KIT/prompts/_common.md $KIT/prompts/$name.md)\"" >&2
  fi
done
herdr agent list
