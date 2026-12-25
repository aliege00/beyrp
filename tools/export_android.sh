#!/usr/bin/env bash
# Build, install and watch a debug APK for Beyrp (Linux/macOS).
#
#   tools/export_android.sh            # full run
#   tools/export_android.sh --dry-run  # check the setup and print the commands
#   tools/export_android.sh --skip-bake
#
# The script never writes a keystore password into the repo. It uses the
# standard Android debug keystore (androiddebugkey / android), generates one
# when it is missing, and lets Godot read it from the standard location.
#
# Exit codes: 0 success or a clean dry run, 1 a missing tool or a failed step.
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
JAVA="${JAVA_HOME:-}"
TEMPLATES="${GODOT_TEMPLATES:-$HOME/.local/share/godot/export_templates}"
VERSION_FILE="4.7.2.stable"
KEYSTORE="${BEYRP_KEYSTORE:-$HOME/.android/debug.keystore}"
APK="$PROJECT_DIR/build/beyrp-debug.apk"
DRY_RUN=0
SKIP_BAKE=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --skip-bake) SKIP_BAKE=1 ;;
    -h|--help)
      sed -n '2,15p' "$0"
      exit 0
      ;;
    *)
      echo "unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

MISSING=()
note() { printf '  %s\n' "$*"; }
missing() { MISSING+=("$1"); }

check_file() {
  if [ -e "$1" ]; then note "OK   $2"; else note "MISS $2"; missing "$2"; fi
}

echo "Beyrp Android debug export"
echo "project: $PROJECT_DIR"
echo

echo "1. Godot"
if command -v "$GODOT" >/dev/null 2>&1; then
  VERSION="$("$GODOT" --version 2>/dev/null || true)"
  if [[ "$VERSION" == 4.7* ]]; then note "OK   $GODOT ($VERSION)"; else
    note "MISS Godot 4.7 ($VERSION)"; missing "Godot 4.7.2"
  fi
else
  note "MISS Godot binary: $GODOT"
  missing "Godot 4.7.2 binary and export templates"
fi

echo
echo "2. Android SDK"
check_file "$SDK/platform-tools/adb" "Android SDK platform-tools (adb)"
check_file "$SDK/build-tools/35.0.1" "Android SDK build-tools 35.0.1"
check_file "$SDK/platforms/android-35" "Android SDK platform 35"
check_file "$TEMPLATES/$VERSION_FILE/android_debug.apk" "Godot Android export template 4.7.2"

echo
echo "3. Java and keystore"
if [ -n "$JAVA" ] && [ -x "$JAVA/bin/keytool" ]; then
  note "OK   JAVA_HOME=$JAVA"
elif command -v keytool >/dev/null 2>&1; then
  note "OK   keytool on PATH"
else
  note "MISS JDK 17 (keytool)"
  missing "OpenJDK 17"
fi
if [ -f "$KEYSTORE" ]; then
  note "OK   debug keystore: $KEYSTORE"
else
  note "INFO no debug keystore yet (the script creates one with keytool)"
fi

if [ "${#MISSING[@]}" -gt 0 ]; then
  echo
  echo "Missing:"
  for item in "${MISSING[@]}"; do echo "  - $item"; done
  echo
  echo "Read ANDROID_EXPORT.md for the exact versions and install steps."
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "dry-run: setup is incomplete; no command was run."
    exit 0
  fi
  exit 1
fi

echo
if [ "$DRY_RUN" -eq 1 ]; then
  echo "dry-run commands:"
  echo "  keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android \\"
  echo "    -keystore \"$KEYSTORE\" -storepass android \\"
  echo "    -dname \"CN=Android Debug,O=Android,C=US\" -validity 9999 -deststoretype pkcs12"
  echo "  \"$GODOT\" --headless --path \"$PROJECT_DIR\" tools/bake_world.tscn"
  echo "  \"$GODOT\" --headless --path \"$PROJECT_DIR\" --export-debug \"Android\" \"$APK\""
  echo "  adb install -r \"$APK\""
  echo "  adb logcat -v time godot:V GodotEngine:V AndroidRuntime:E '*:S'"
  echo "dry-run: setup looks complete."
  exit 0
fi

mkdir -p "$PROJECT_DIR/build"
if [ ! -f "$KEYSTORE" ]; then
  echo "4. Creating the standard Android debug keystore"
  mkdir -p "$(dirname "$KEYSTORE")"
  keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android \
    -keystore "$KEYSTORE" -storepass android \
    -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12
fi

if [ "$SKIP_BAKE" -eq 0 ]; then
  echo "5. Baking the world (needed by the baked loader)"
  "$GODOT" --headless --path "$PROJECT_DIR" tools/bake_world.tscn
fi

echo "6. Exporting the debug APK"
"$GODOT" --headless --path "$PROJECT_DIR" --export-debug "Android" "$APK"
if [ ! -f "$APK" ]; then
  echo "export failed: no APK at $APK" >&2
  exit 1
fi

echo "7. Installing on the first connected device"
adb install -r "$APK"
echo
echo "8. Watching the Godot log (Ctrl+C to stop)"
echo "   screenshots and the session log:"
echo "   adb pull /data/data/com.beyrp.game/files/screenshots"
echo "   adb pull /data/data/com.beyrp.game/files/logs"
exec adb logcat -v time godot:V GodotEngine:V AndroidRuntime:E '*:S'
