#!/usr/bin/env bash
# The world report for a fresh world (ask world_report): founded on SEED, DAYS lived hour by hour,
# then YEARS skipped, all on a new world's own made map as the phone makes. Needs only this repo
# and the engine, so it can run on any spare machine; copy the folder back afterwards.
#   scripts/report_fresh.sh SEED DAYS YEARS [OUT_DIR]
#   scripts/report_fresh.sh 5 3 10              # -> build/reports/fresh-s5-d3-y10/report.md
# GODOT names the engine (default godot-4.8); TIMEOUT the limit in seconds (default 7200).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-godot-4.8}"
[ $# -ge 3 ] || { sed -n 2,7p "$0"; exit 2; }
seed="$1"; days="$2"; years="$3"
out="${4:-$ROOT/build/reports/fresh-s$seed-d$days-y$years}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
nice -n 10 timeout "${TIMEOUT:-7200}" "$GODOT" --headless --path "$ROOT/game" --script res://tools/world_report.gd -- \
    --fresh --seed "$seed" --days "$days" --years "$years" --out "$out/report.json" | grep -E '^REPORT' || true
[ -s "$out/report.json" ] || { echo "the report tool wrote nothing" >&2; exit 1; }
python3 "$ROOT/scripts/world_report.py" "$out/report.json" --out "$out/report.md"
cat "$out/report.md"
if [ -n "${REPORT_DROP:-}" ] && [ -f "$ROOT/scripts/report_drop.py" ]; then   # (the private report browser's folder)
    python3 "$ROOT/scripts/report_drop.py" "$out" --kind fresh --batch "${REPORT_BATCH:-}" --note "${REPORT_NOTE:-}" \
        --seed "$seed" --days "$days" --years "$years"
fi
