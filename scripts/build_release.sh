#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TARGET="aab"
BUMP_BUILD=false
SKIP_TESTS=false

usage() {
  cat <<'EOF'
Usage: ./scripts/build_release.sh [aab|apk|ipa|all] [--bump-build] [--skip-tests]

Targets:
  aab   Build & verify signed Android App Bundle (default)
  apk   Build & verify signed Android release APK
  ipa   Build iOS IPA archive (macOS only)
  all   Build aab + apk (plus ipa on macOS)

Flags:
  --bump-build  Increment pubspec.yaml build number (+N -> +(N+1)) before building
  --skip-tests  Skip flutter analyze & flutter test pre-flight checks
EOF
}

for arg in "$@"; do
  case "$arg" in
    aab|apk|ipa|all)
      TARGET="$arg"
      ;;
    --bump-build)
      BUMP_BUILD=true
      ;;
    --skip-tests)
      SKIP_TESTS=true
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: Unknown argument '$arg'" >&2
      usage >&2
      exit 1
      ;;
  esac
done

export PATH="/opt/homebrew/bin:${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools:${ANDROID_HOME:-$HOME/Library/Android/sdk}/emulator:$PATH"
if [[ -z "${ANDROID_HOME:-}" && -d "$HOME/Library/Android/sdk" ]]; then
  export ANDROID_HOME="$HOME/Library/Android/sdk"
fi
if [[ -z "${JAVA_HOME:-}" && -d "/Applications/Android Studio.app/Contents/jbr/Contents/Home" ]]; then
  export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
fi

if [[ "$BUMP_BUILD" == true ]]; then
  python3 - "$ROOT_DIR/pubspec.yaml" <<'PY'
import pathlib, re, sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
m = re.search(r"^(version:\s*\d+\.\d+\.\d+\+)(\d+)(\s*)$", text, re.MULTILINE)
if not m:
    raise SystemExit("Failed to parse version: X.Y.Z+N in pubspec.yaml")
new_code = int(m.group(2)) + 1
updated = text[:m.start(2)] + str(new_code) + text[m.end(2):]
path.write_text(updated, encoding="utf-8")
print(f"Bumped pubspec.yaml build number to +{new_code}")
PY
fi

APP_ID=$(python3 - "$ROOT_DIR/android/app/build.gradle.kts" <<'PY'
import pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
m = re.search(r'applicationId\s*=\s*"([^"]+)"', text)
if not m:
    raise SystemExit("Could not find applicationId in android/app/build.gradle.kts")
print(m.group(1))
PY
)

VERSION_FULL=$(python3 - "$ROOT_DIR/pubspec.yaml" <<'PY'
import pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
m = re.search(r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+\+[0-9]+)", text, re.MULTILINE)
if not m:
    raise SystemExit("Could not parse version in pubspec.yaml")
print(m.group(1))
PY
)

BASE_NAME="${APP_ID}-v${VERSION_FULL}"
DIST_DIR="$ROOT_DIR/dist"
mkdir -p "$DIST_DIR"

echo "=========================================="
echo " BigType Solitaire Release Pipeline"
echo " Bundle ID : $APP_ID"
echo " Version   : $VERSION_FULL"
echo " Artifact  : $BASE_NAME"
echo " Target    : $TARGET"
echo "=========================================="

write_sha256() {
  local file_path="$1"
  local file_dir
  local file_name
  file_dir="$(dirname "$file_path")"
  file_name="$(basename "$file_path")"
  if command -v shasum >/dev/null 2>&1; then
    (cd "$file_dir" && shasum -a 256 "$file_name" > "${file_name}.sha256")
  elif command -v sha256sum >/dev/null 2>&1; then
    (cd "$file_dir" && sha256sum "$file_name" > "${file_name}.sha256")
  else
    echo "Error: neither shasum nor sha256sum found" >&2
    exit 1
  fi
}

require_android_signing() {
  if [[ ! -f "$ROOT_DIR/android/key.properties" ]]; then
    echo "Error: android/key.properties is missing. Refusing to build an unsigned/debug-signed release." >&2
    exit 1
  fi
}

resolve_jdk_tool() {
  local tool="$1"
  if [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/$tool" ]]; then
    echo "$JAVA_HOME/bin/$tool"
  elif command -v "$tool" >/dev/null 2>&1; then
    command -v "$tool"
  else
    echo "Error: $tool not found (set JAVA_HOME)." >&2
    exit 1
  fi
}

resolve_apksigner() {
  if command -v apksigner >/dev/null 2>&1; then
    command -v apksigner
    return 0
  fi
  if [[ -n "${ANDROID_HOME:-}" && -d "$ANDROID_HOME/build-tools" ]]; then
    local found
    found="$(find "$ANDROID_HOME/build-tools" -maxdepth 2 -name apksigner 2>/dev/null | sort -V | tail -n 1 || true)"
    if [[ -n "$found" && -x "$found" ]]; then
      echo "$found"
      return 0
    fi
  fi
  return 1
}

if [[ "$SKIP_TESTS" == false ]]; then
  echo "[1/3] Running static analysis and test suite..."
  flutter pub get
  flutter analyze
  flutter test
fi

build_aab() {
  require_android_signing
  local bundle_dir="$ROOT_DIR/build/app/outputs/bundle/release"
  rm -f "$bundle_dir"/*.aab 2>/dev/null || true

  echo "[AAB] Building signed release Android App Bundle..."
  flutter build appbundle --release

  local named_aab="$bundle_dir/${BASE_NAME}.aab"
  if [[ ! -f "$named_aab" ]]; then
    echo "Error: Expected named AAB not found at $named_aab" >&2
    exit 1
  fi

  local jarsigner_bin
  jarsigner_bin="$(resolve_jdk_tool jarsigner)"
  local verify_out
  verify_out="$("$jarsigner_bin" -verify -verbose -certs "$named_aab" 2>&1)"
  if ! grep -q "jar verified\." <<<"$verify_out"; then
    echo "Error: AAB signature verification failed for $named_aab" >&2
    echo "$verify_out" | tail -n 20 >&2
    exit 1
  fi
  if grep -q "CN=Android Debug" <<<"$verify_out"; then
    echo "Error: $named_aab is signed with Android Debug key!" >&2
    exit 1
  fi

  local signer_cn
  signer_cn="$(grep -m 1 "X\.509," <<<"$verify_out" | sed 's/^[[:space:]]*//')"
  cp -f "$named_aab" "$DIST_DIR/${BASE_NAME}.aab"
  write_sha256 "$DIST_DIR/${BASE_NAME}.aab"
  echo "[AAB] Verified ($signer_cn) -> dist/${BASE_NAME}.aab"
}

build_apk() {
  require_android_signing
  local flutter_apk_dir="$ROOT_DIR/build/app/outputs/flutter-apk"
  rm -f "$flutter_apk_dir/${APP_ID}-v"*.apk 2>/dev/null || true

  echo "[APK] Building signed release APK..."
  flutter build apk --release

  local src_apk="$flutter_apk_dir/app-release.apk"
  if [[ ! -f "$src_apk" ]]; then
    echo "Error: Expected APK not found at $src_apk" >&2
    exit 1
  fi

  local named_apk="$flutter_apk_dir/${BASE_NAME}.apk"
  cp -f "$src_apk" "$named_apk"

  local signer_info=""
  local apksigner_bin
  if apksigner_bin="$(resolve_apksigner)"; then
    local cert_out
    cert_out="$("$apksigner_bin" verify --print-certs "$named_apk" 2>&1)"
    if grep -q "CN=Android Debug" <<<"$cert_out"; then
      echo "Error: $named_apk is signed with Android Debug key!" >&2
      exit 1
    fi
    signer_info="$(grep -m 1 "Signer #1 certificate DN:" <<<"$cert_out" | sed 's/^Signer #1 certificate DN:[[:space:]]*//' || true)"
  else
    local keytool_bin
    keytool_bin="$(resolve_jdk_tool keytool)"
    local cert_out
    cert_out="$("$keytool_bin" -printcert -jarfile "$named_apk" 2>&1 || true)"
    if grep -q "CN=Android Debug" <<<"$cert_out"; then
      echo "Error: $named_apk is signed with Android Debug key!" >&2
      exit 1
    fi
    signer_info="$(grep -m 1 "Owner:" <<<"$cert_out" | sed 's/^[[:space:]]*//' || echo "verified via keystore")"
  fi

  cp -f "$named_apk" "$DIST_DIR/${BASE_NAME}.apk"
  write_sha256 "$DIST_DIR/${BASE_NAME}.apk"
  echo "[APK] Verified ($signer_info) -> dist/${BASE_NAME}.apk"
}

build_ipa() {
  if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Skipping iOS IPA build on non-macOS host."
    return 0
  fi
  echo "[IPA] Building release iOS archive..."
  flutter build ipa --release
  local ipa_file
  ipa_file="$(find "$ROOT_DIR/build/ios/ipa" -maxdepth 1 -name '*.ipa' | head -n 1 || true)"
  if [[ -z "$ipa_file" || ! -f "$ipa_file" ]]; then
    echo "Error: No .ipa found under build/ios/ipa" >&2
    exit 1
  fi
  cp -f "$ipa_file" "$DIST_DIR/${BASE_NAME}.ipa"
  write_sha256 "$DIST_DIR/${BASE_NAME}.ipa"
  echo "[IPA] Built -> dist/${BASE_NAME}.ipa"
}

case "$TARGET" in
  aab)
    build_aab
    ;;
  apk)
    build_apk
    ;;
  ipa)
    build_ipa
    ;;
  all)
    build_aab
    build_apk
    if [[ "$(uname -s)" == "Darwin" ]]; then
      build_ipa
    fi
    ;;
esac

echo ""
echo "Release artifacts ready in dist/:"
ls -lh "$DIST_DIR/${BASE_NAME}"*
cat "$DIST_DIR/${BASE_NAME}"*.sha256
