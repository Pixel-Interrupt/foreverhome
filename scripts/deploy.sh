#!/usr/bin/env bash
# Install build/foreverhome.apk on the phone over wireless adb and launch it. Built to be
# quick: the phone drops Wireless debugging when it locks, so the whole thing has to
# finish inside the screen timeout. No fixed waits: the phone is found by mDNS at once
# and the first connect attempt usually works; while the install runs the screen is kept
# on (restored after). Typical run: ~10 s, of which the install is ~6 s.
#
# The phone must be paired once (Developer options > Wireless debugging > Pair device
# with pairing code, then: adb pair IP:PAIR_PORT CODE). The connect port changes whenever
# wireless debugging restarts, so it is found by mDNS when PHONE_ADB (IP:PORT) is not set.
# When PHONE_ADB is set but its port refuses (wireless debugging restarted; mDNS doesn't work
# on every LAN), the phone's IP is port-scanned for 30000-50000 (a threaded stdlib python3
# connect scan, ~10-20 s at most, no nmap) and `adb connect` tried on each open port until one
# answers as a device. SCAN_ONLY=IP runs just the scan and prints the open ports (to try it).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a
ADB="${ANDROID_HOME:-$HOME/opt/android-sdk}/platform-tools/adb"
PKG="app.foreverhome.game"
APK="$ROOT/build/foreverhome.apk"

device() { "$ADB" devices 2>/dev/null | awk 'NR > 1 && $2 == "device" {print $1; exit}'; }

# Whether TCP port $2 on $1 accepts a connection (one try, under a second).
port_open() {
    python3 -c 'import socket, sys
s = socket.socket(); s.settimeout(0.8)
sys.exit(0 if s.connect_ex((sys.argv[1], int(sys.argv[2]))) == 0 else 1)' "$1" "$2" 2>/dev/null
}

# The open TCP ports of $1 between 30000 and 50000, one a line, lowest first: 512 threads each
# connecting with a 0.25 s timeout (a refused port answers at once; an absent host costs
# 20001 x 0.25 / 512 ~ 10 s), the whole bounded at 40 s. No sleeps.
scan_ports() {
    timeout 40 python3 - "$1" <<'PY' || true
import socket, sys, threading
ip = sys.argv[1]
ports = iter(range(30000, 50001))
take, keep, found = threading.Lock(), threading.Lock(), []
def work():
    while True:
        with take:
            p = next(ports, None)
        if p is None:
            return
        s = socket.socket()
        s.settimeout(0.25)
        try:
            if s.connect_ex((ip, p)) == 0:
                with keep:
                    found.append(p)
        except OSError:
            pass
        finally:
            s.close()
threads = [threading.Thread(target=work, daemon=True) for _ in range(512)]
for t in threads:
    t.start()
for t in threads:
    t.join()
print("\n".join(str(p) for p in sorted(found)))
PY
}

# Fallback for a stale PHONE_ADB: scan its IP and `adb connect` each open port (at most 8, each
# bounded at 5 s) until one is a device. Prints the IP:PORT that worked, or nothing.
scan_connect() {
    local ip="$1" p
    for p in $(scan_ports "$ip" | head -8); do
        timeout 5 "$ADB" connect "$ip:$p" >/dev/null 2>&1 || true
        if [ -n "$(device)" ]; then
            echo "$ip:$p"
            return 0
        fi
        "$ADB" disconnect "$ip:$p" >/dev/null 2>&1 || true
    done
    return 1
}

if [ -n "${SCAN_ONLY:-}" ]; then
    s0=$(date +%s)
    open="$(scan_ports "$SCAN_ONLY" | paste -sd' ' -)"
    echo "open on $SCAN_ONLY (30000-50000): ${open:-none} in $(( $(date +%s) - s0 )) s"
    exit 0
fi

[ -s "$APK" ] || { echo "no APK; run scripts/build_apk.sh first" >&2; exit 1; }
t0=$(date +%s)

if [ -z "$(device)" ]; then
    target="${PHONE_ADB:-}"
    if [ -n "$target" ] && ! port_open "${target%:*}" "${target##*:}"; then
        # The connect port moves whenever wireless debugging restarts: find the new one.
        echo "PHONE_ADB port ${target##*:} refuses: scanning ${target%:*} for the new one" >&2
        found="$(scan_connect "${target%:*}" || true)"
        if [ -n "$found" ]; then
            echo "found the phone at $found (set PHONE_ADB=$found in .env)" >&2
            target="$found"
        else
            echo "no port on ${target%:*} answered as adb: is Wireless debugging on?" >&2
            exit 1
        fi
    fi
    if [ -z "$target" ]; then
        # mDNS discovery is sometimes stale right after the phone comes back; one restart fixes it.
        for attempt in 1 2; do
            target="$("$ADB" mdns services 2>/dev/null | awk '/_adb-tls-connect/ {print $NF; exit}')"
            [ -n "$target" ] && break
            "$ADB" kill-server >/dev/null 2>&1 || true
            "$ADB" start-server >/dev/null 2>&1 || true
            sleep 1
        done
    fi
    [ -n "$target" ] || { echo "phone not found: enable Wireless debugging (it turns off when the phone locks), or set PHONE_ADB=IP:PORT" >&2; exit 1; }
    for attempt in 1 2 3 4; do
        "$ADB" connect "$target" >/dev/null 2>&1 || true
        [ -n "$(device)" ] && break
        sleep 1
    done
fi
dev="$(device)"
[ -n "$dev" ] || { echo "could not connect to the phone" >&2; exit 1; }
echo "connected in $(( $(date +%s) - t0 )) s"

# Keep the screen on for the install, then put the timeout back.
timeout_was="$("$ADB" -s "$dev" shell settings get system screen_off_timeout 2>/dev/null | tr -d '\r' || true)"
"$ADB" -s "$dev" shell settings put system screen_off_timeout 600000 >/dev/null 2>&1 || true
restore() { [ -n "${timeout_was:-}" ] && "$ADB" -s "$dev" shell settings put system screen_off_timeout "$timeout_was" >/dev/null 2>&1 || true; }
trap restore EXIT

# Before the new version goes on: take what the phone has to tell (the playtest's word: pull the
# logs every deploy and review them for the next release). Into the main checkout's
# build/logs/phone/pull-<when>/, wherever this runs from (deploys often run from a worktree):
# the game's logcat, the world save, the Arena's match log. A failed pull never stops the deploy;
# NO_PULL=1 skips it.
if [ -z "${NO_PULL:-}" ]; then
    main="$(cd "$(git -C "$ROOT" rev-parse --git-common-dir 2>/dev/null)/.." 2>/dev/null && pwd || echo "$ROOT")"
    out="$main/build/logs/phone/pull-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$out"
    "$ADB" -s "$dev" logcat -d -s 'godot:*' > "$out/logcat.txt" 2>/dev/null || true
    for f in world/world.json world/atlas.json arena/matches.jsonl arena/matches.prev.jsonl; do
        # (run-as prints cat's "No such file" to stdout: ask first, so an absent file stays absent)
        if "$ADB" -s "$dev" shell run-as "$PKG" ls "files/$f" >/dev/null 2>&1; then
            "$ADB" -s "$dev" exec-out run-as "$PKG" cat "files/$f" > "$out/$(basename "$f")" 2>/dev/null || true
        fi
    done
    # 0.79 (Here Be Dragons): the world is many maps: the cylinder (atlas.json, above) and each
    # frozen map (world/maps/<c>_<r>.json) into maps/. Names checked as the logs' are.
    maps="$("$ADB" -s "$dev" shell run-as "$PKG" ls -1 files/world/maps 2>/dev/null | tr -d '\r' | grep -E '^[0-9]+_[0-9]+\.json$' || true)"
    if [ -n "$maps" ]; then
        mkdir -p "$out/maps"
        for f in $maps; do
            "$ADB" -s "$dev" exec-out run-as "$PKG" cat "files/world/maps/$f" > "$out/maps/$f" 2>/dev/null || rm -f "$out/maps/$f"
        done
    fi
    # Godot's own log files (project setting debug/file_logging: godot.log and the last few
    # rotated ones), since logcat came back empty more often than not. One listing, then only
    # names that are plain *.log files (an error line from ls matches none, so nothing is made).
    # 1.3 (world_report): the same listing brings the debug day log (days.jsonl, days.prev.jsonl:
    # view/day_log.gd), so it costs a cat each and no extra round trip; absent, nothing is asked.
    # scripts/report_pull.sh makes report.md from the folder afterwards (not here: not in the way).
    logs="$("$ADB" -s "$dev" shell run-as "$PKG" ls -1 files/logs 2>/dev/null | tr -d '\r' | grep -E '^([A-Za-z0-9._-]+\.log|days(\.prev)?\.jsonl)$' || true)"
    for f in $logs; do
        "$ADB" -s "$dev" exec-out run-as "$PKG" cat "files/logs/$f" > "$out/$f" 2>/dev/null || rm -f "$out/$f"
    done
    [ -s "$out/days.jsonl" ] || echo "WARNING: no day log (days.jsonl) in this pull: the world report can't judge villagers' behaviour" >&2
    # 0.98 (Try as a new player, sim/save/trial.gd): while a trial runs, world/ above is the trial's and
    # the real world is kept_world/; and each trial put aside is trials/<n>/ (world/, logs/,
    # trial.json). Pull the kept world, the running trial's start, and the newest trial put aside.
    pull() {   # pull <phone path under files/> <local path>
        if "$ADB" -s "$dev" shell run-as "$PKG" ls "files/$1" >/dev/null 2>&1; then
            mkdir -p "$(dirname "$2")"
            "$ADB" -s "$dev" exec-out run-as "$PKG" cat "files/$1" > "$2" 2>/dev/null || rm -f "$2"
        fi
    }
    pull kept_world/world.json "$out/kept_world/world.json"
    pull kept_world/atlas.json "$out/kept_world/atlas.json"
    pull trial.json "$out/trial.json"
    newest="$("$ADB" -s "$dev" shell run-as "$PKG" ls -1 files/trials 2>/dev/null | tr -d '\r' | grep -E '^[0-9]+$' | sort -n | tail -1 || true)"
    if [ -n "$newest" ]; then
        t="trials/$newest"
        pull "$t/trial.json" "$out/$t/trial.json"
        pull "$t/world/world.json" "$out/$t/world.json"
        tlogs="$("$ADB" -s "$dev" shell run-as "$PKG" ls -1 "files/$t/logs" 2>/dev/null | tr -d '\r' | grep -E '^[A-Za-z0-9._-]+\.log$' || true)"
        for f in $tlogs; do
            pull "$t/logs/$f" "$out/$t/logs/$f"
        done
    fi
    echo "pulled $(ls "$out" | tr '\n' ' ')to $out in $(( $(date +%s) - t0 )) s"
fi

"$ADB" -s "$dev" install -r "$APK" | tail -1
# Launch with am start, not monkey: monkey switches the phone's auto-rotate on.
"$ADB" -s "$dev" shell am start -n "$PKG/com.godot.game.GodotAppLauncher" >/dev/null 2>&1 \
    || "$ADB" -s "$dev" shell am start -n "$("$ADB" -s "$dev" shell cmd package resolve-activity --brief "$PKG" | tail -1 | tr -d '\r')" >/dev/null
echo "installed and launched on $dev in $(( $(date +%s) - t0 )) s"
