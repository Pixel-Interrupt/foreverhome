#!/usr/bin/env bash
# The world report for a phone pull (ask world_report): run after a deploy's pull, not inside it.
# Reads the pull folder's world.json and the debug day log (days.jsonl, days.prev.jsonl) and writes
# report.json and report.md beside them.
#   scripts/report_pull.sh                      # the newest build/logs/phone/pull-*/
#   scripts/report_pull.sh build/logs/phone/pull-1
#   BENCH=1 scripts/report_pull.sh ...          # also time the day log on that world
#   LIVE=1 scripts/report_pull.sh ...           # also live N days on it (the AI's reasons, what villagers do)
# GODOT names the engine (default godot-4.8). Runs under nice and a timeout.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-godot-4.8}"
main="$(cd "$(git -C "$ROOT" rev-parse --git-common-dir 2>/dev/null)/.." 2>/dev/null && pwd || echo "$ROOT")"
dir="${1:-}"
if [ -z "$dir" ]; then
    dir="$(ls -1d "$main"/build/logs/phone/pull-* 2>/dev/null | sort | tail -1 || true)"
fi
[ -n "$dir" ] && [ -f "$dir/world.json" ] || { echo "no pull folder with a world.json (${dir:-none})" >&2; exit 1; }
dir="$(cd "$dir" && pwd)"
extra=()
[ -n "${BENCH:-}" ] && extra=(--bench)
[ -n "${LIVE:-}" ] && extra+=(--live "$LIVE")
nice -n 10 timeout "${TIMEOUT:-900}" "$GODOT" --headless --path "$ROOT/game" --script res://tools/world_report.gd -- \
    --pull "$dir" --out "$dir/report.json" "${extra[@]}" | grep -E '^(REPORT|could not)' || true
[ -s "$dir/report.json" ] || { echo "the report tool wrote nothing" >&2; exit 1; }
python3 "$ROOT/scripts/world_report.py" "$dir/report.json" --out "$dir/report.md"
cat "$dir/report.md"
if [ -n "${REPORT_DROP:-}" ] && [ -f "$ROOT/scripts/report_drop.py" ]; then   # (the private report browser's folder)
    python3 "$ROOT/scripts/report_drop.py" "$dir" --kind phone --batch "${REPORT_BATCH:-phone pulls}" --note "${REPORT_NOTE:-}"
fi
