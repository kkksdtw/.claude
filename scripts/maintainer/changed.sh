#!/bin/sh
set -e
repo="$HOME/02-project/02-squareknot/01-source/$1"
last=$(cat "$HOME/.claude/maintainer/$1/last-sha" 2>/dev/null || true)
git -C "$repo" fetch -q origin main
[ -n "$last" ] || exit 0
test -n "$(git -C "$repo" log --oneline --invert-grep --grep='image tag to' "$last..origin/main")"
