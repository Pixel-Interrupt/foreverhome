#!/usr/bin/env bash
# Build the APK (arm64-v8a) into build/foreverhome.apk, signed with Foreverhome's own key.
#
# The key matters more than usual: Android only installs an update signed with the same
# key, and a different key means uninstalling, which deletes the homestead (unless it is
# restored from an export). So this refuses to build without the key, and checks the
# result was signed with it. Paths and password come from .env (see .env.example).
#
#   scripts/build_apk.sh            the designer's phone build: debuggable (deploy.sh's run-as needs it)
#   scripts/build_apk.sh --public   a public release's APK: a plain release export, not debuggable,
#                                   into build/foreverhome-public.apk (1.1, apk_download)
set -euo pipefail
PUBLIC=0
[ "${1:-}" = "--public" ] && PUBLIC=1
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a
[ -x "$ROOT/scripts/before_build.sh" ] && "$ROOT/scripts/before_build.sh" "$@"   # whoever builds may have a check of their own
GODOT="${GODOT_BIN:-godot}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/opt/android-sdk}"
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}"
SETTINGS="$HOME/.config/godot/editor_settings-4.8.tres"

: "${FOREVERHOME_KEYSTORE:?set FOREVERHOME_KEYSTORE in .env (the signing key; see README.md, Building, Signing)}"
: "${FOREVERHOME_KEYSTORE_USER:?set FOREVERHOME_KEYSTORE_USER in .env}"
: "${FOREVERHOME_KEYSTORE_PASSWORD:?set FOREVERHOME_KEYSTORE_PASSWORD in .env}"
[ -s "$FOREVERHOME_KEYSTORE" ] || { echo "keystore not found: $FOREVERHOME_KEYSTORE" >&2; exit 1; }
# Godot reads these instead of its own debug key.
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$FOREVERHOME_KEYSTORE"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER="$FOREVERHOME_KEYSTORE_USER"
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="$FOREVERHOME_KEYSTORE_PASSWORD"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$FOREVERHOME_KEYSTORE"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$FOREVERHOME_KEYSTORE_USER"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$FOREVERHOME_KEYSTORE_PASSWORD"

# Godot reads the SDK and JDK locations from its editor settings, not the environment.
if [ -f "$SETTINGS" ]; then
    sed -i "s|^export/android/android_sdk_path = .*|export/android/android_sdk_path = \"$ANDROID_HOME\"|; \
            s|^export/android/java_sdk_path = .*|export/android/java_sdk_path = \"$JAVA_HOME\"|" "$SETTINGS"
fi

APK="$ROOT/build/foreverhome.apk"
[ "$PUBLIC" = 1 ] && APK="$ROOT/build/foreverhome-public.apk"
mkdir -p "$ROOT/build"
rm -f "$APK"
TEMPLATES="${GODOT_TEMPLATES:-$HOME/.local/share/godot/export_templates/4.8.stable}"
SO="lib/arm64-v8a/libgodot_android.so"

if [ "$PUBLIC" = 1 ]; then
    # Strangers get the plain release export: not debuggable, so nobody can run-as into it or
    # attach a debugger, and the gate blocks a debuggable artifact.
    # 1.3 (version_on_settings): the build says what it is on the Settings sheet ("1.3 Public
    # Release"); the committed project.godot says Playtesting, so it is set for this export only.
    PROJECT="$ROOT/game/project.godot"
    cp "$PROJECT" "$ROOT/build/project.godot.kept"
    trap 'cp "$ROOT/build/project.godot.kept" "$PROJECT"' EXIT
    sed -i 's|^build/kind=.*|build/kind="Public Release"|' "$PROJECT"
    grep -q '^build/kind="Public Release"$' "$PROJECT" || { echo "project.godot has no build/kind to set" >&2; exit 1; }
    cd "$ROOT/game"
    "$GODOT" --headless --import >/dev/null 2>&1 || true
    "$GODOT" --headless --export-release "Android" "$APK" 2>&1 | grep -vE "^Godot Engine|^$|^ADDING:|^[0-9]+ param:|first_scan_filesystem|Adding application metadata" || true
    cp "$ROOT/build/project.godot.kept" "$PROJECT"
fi

# 1.0 (startup_100): the release engine in a debuggable app. The debug template's engine is about 18%
# slower at everything (start-up 15.5 s against 13.0 on the phone), but a release-template app isn't
# debuggable, and deploy.sh and the live save edits need `run-as`. So the template is the debug one
# (its manifest, its Java) with the release template's arm64 engine in it, made here from the
# installed templates, and handed to the export as its debug template for this build only.
HYBRID="$ROOT/build/android_hybrid.apk"
if [ "$PUBLIC" = 0 ]; then
python3 - "$TEMPLATES/android_debug.apk" "$TEMPLATES/android_release.apk" "$HYBRID" "$SO" <<'PY'
import sys, zipfile
debug, release, out, so = sys.argv[1:]
engine = zipfile.ZipFile(release).read(so)
with zipfile.ZipFile(debug) as z, zipfile.ZipFile(out, "w") as o:
    for i in z.infolist():
        o.writestr(i, engine if i.filename == so else z.read(i.filename), compress_type=i.compress_type)
PY
PRESETS="$ROOT/game/export_presets.cfg"
cp "$PRESETS" "$ROOT/build/export_presets.cfg.kept"
trap 'cp "$ROOT/build/export_presets.cfg.kept" "$PRESETS"' EXIT
sed -i "s|^custom_template/debug=.*|custom_template/debug=\"$HYBRID\"|" "$PRESETS"

cd "$ROOT/game"
"$GODOT" --headless --import >/dev/null 2>&1 || true
"$GODOT" --headless --export-debug "Android" "$APK" 2>&1 | grep -vE "^Godot Engine|^$|^ADDING:|^[0-9]+ param:|first_scan_filesystem|Adding application metadata" || true
cp "$ROOT/build/export_presets.cfg.kept" "$PRESETS"
fi
[ -s "$APK" ] || { echo "build failed: no APK" >&2; exit 1; }
python3 - "$APK" "$TEMPLATES/android_release.apk" "$SO" <<'PY' || { rm -f "$APK"; exit 1; }
import hashlib, sys, zipfile
apk, release, so = sys.argv[1:]
h = lambda b: hashlib.sha256(b).hexdigest()
if h(zipfile.ZipFile(apk).read(so)) != h(zipfile.ZipFile(release).read(so)):
    sys.exit("the APK's engine isn't the release template's")
print("engine: the release template's (arm64)")
PY
AAPT="$(ls -d "$ANDROID_HOME"/build-tools/*/aapt 2>/dev/null | sort -V | tail -1)"
if [ -n "$AAPT" ]; then
    # (the manifest read whole first: `aapt ... | grep -q` under pipefail failed now and then, grep
    # leaving at the first match and aapt dying of the closed pipe, on a debuggable APK: 1.0.1's build)
    manifest="$("$AAPT" dump xmltree "$APK" AndroidManifest.xml)"
    if [ "$PUBLIC" = 1 ]; then
        ! grep -q "android:debuggable.*0xffffffff" <<<"$manifest" \
            || { echo "a public APK must not be debuggable" >&2; rm -f "$APK"; exit 1; }
        echo "debuggable: no"
    else
        grep -q "android:debuggable.*0xffffffff" <<<"$manifest" \
            || { echo "the APK isn't debuggable (deploy.sh's run-as needs it)" >&2; rm -f "$APK"; exit 1; }
        echo "debuggable: yes"
    fi
fi

APKSIGNER="$(ls -d "$ANDROID_HOME"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1)"
if [ -n "$APKSIGNER" ]; then
    certs="$("$APKSIGNER" verify --print-certs "$APK" 2>/dev/null)"
    echo "$certs" | grep -q "CN=Foreverhome" || { echo "APK is not signed with the Foreverhome key:" >&2; echo "$certs" >&2; rm -f "$APK"; exit 1; }
    echo "$certs" | grep -m1 "SHA-256" | sed 's/^/signed: /'
fi
ls -lh "$APK"
