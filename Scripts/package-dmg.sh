#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd -P)"
ARCHITECTURE="all"
OUTPUT_DIR="${OUTPUT_DIR:-$PROJECT_DIR/dist}"
PREFLIGHT_ONLY=false
FORMAL=false
EXTERNAL_ENGINE=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch|--output-dir)
      [[ $# -ge 2 && -n "$2" ]] || { printf 'Missing option value.\n' >&2; exit 2; }
      case "$1" in --arch) ARCHITECTURE="$2" ;; --output-dir) OUTPUT_DIR="$2" ;; esac
      shift 2 ;;
    --preflight-only) PREFLIGHT_ONLY=true; shift ;;
    --formal) FORMAL=true; shift ;;
    --external-engine) EXTERNAL_ENGINE=true; shift ;;
    --help|-h)
      printf 'Usage: %s [--arch all|arm64|x86_64] [--output-dir PATH] [--preflight-only] [--formal [--external-engine]]\n' "$0"
      exit 0 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
done
case "$ARCHITECTURE" in
  all) ARCHITECTURES=(arm64 x86_64) ;;
  arm64|x86_64) ARCHITECTURES=("$ARCHITECTURE") ;;
  *) printf 'Choose all, arm64 or x86_64.\n' >&2; exit 2 ;;
esac
if $FORMAL; then
  [[ "$ARCHITECTURE" != all ]] || { echo 'Formal builds require one explicit architecture and its frozen runtime input' >&2; exit 2; }
  : "${DEVELOPER_ID_APPLICATION:?Specify Developer ID Application identity}"
  : "${NOTARYTOOL_PROFILE:?Specify the existing notarytool keychain profile}"
  if $EXTERNAL_ENGINE; then
    : "${MP4FLOW_ENGINE_METADATA:?Specify the pinned architecture-specific engine metadata}"
  else
    : "${MP4FLOW_RELEASE_RUNTIME_ZIP:?Specify the frozen architecture-specific release ZIP}"
    : "${MP4FLOW_RELEASE_RUNTIME_SHA256:?Specify the frozen release ZIP SHA-256}"
  fi
  : "${MP4FLOW_CORRESPONDING_SOURCE:?Specify the complete corresponding source archive}"
  : "${MP4FLOW_CORRESPONDING_SOURCE_SHA256:?Specify the corresponding source archive SHA-256}"
  : "${MP4FLOW_NOTARY_EVIDENCE_DIR:?Specify a durable notarization evidence directory}"
  [[ "$DEVELOPER_ID_APPLICATION" == 'Developer ID Application: '* ]] || exit 2
  export NFP_ENABLE_LIBMPV=1
elif $EXTERNAL_ENGINE; then
  echo '--external-engine is part of the formal release path' >&2
  exit 2
fi
VERSION="$(python3 "$PROJECT_DIR/Scripts/build_contract.py" metadata "$PROJECT_DIR" CFBundleShortVersionString)"
[[ ! -L "$OUTPUT_DIR" && ( ! -e "$OUTPUT_DIR" || -d "$OUTPUT_DIR" ) ]] || {
  printf 'Output must be a real directory.\n' >&2; exit 1
}
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd -P)"
for target in "${ARCHITECTURES[@]}"; do
  DESTINATION="$OUTPUT_DIR/MP4Flow-$VERSION-$target"
  [[ ! -e "$DESTINATION" && ! -L "$DESTINATION" ]] || {
    printf 'Refusing to replace %s; choose a new output directory.\n' "$DESTINATION" >&2; exit 1
  }
done
if $PREFLIGHT_ONLY; then exit 0; fi

STAGE_DIR=""
APP_BUILD_DIR=""
VALIDATION_MOUNT=""
MOUNTED=false
FORMAL_COMPLETE=false
LOCK_PATH="$PROJECT_DIR/.build/package-dmg.lock"
LOCK_ACQUIRED=false
cleanup() {
  if $MOUNTED; then
    if ! hdiutil detach "$VALIDATION_MOUNT" -quiet; then
      printf 'Preserving mounted staging files and lock: %s\n' "$STAGE_DIR" >&2
      return
    fi
  fi
  [[ -z "$VALIDATION_MOUNT" ]] || rmdir "$VALIDATION_MOUNT" 2>/dev/null || true
  if $FORMAL && ! $FORMAL_COMPLETE && [[ -n "$STAGE_DIR" && -d "$STAGE_DIR" ]]; then
    printf 'Formal candidate preserved for diagnosis: %s\n' "$STAGE_DIR" >&2
  else
    [[ -z "$STAGE_DIR" ]] || rm -rf "$STAGE_DIR"
  fi
  [[ -z "$APP_BUILD_DIR" ]] || rm -rf "$APP_BUILD_DIR"
  if $LOCK_ACQUIRED; then rm -f "$LOCK_PATH/pid"; rmdir "$LOCK_PATH"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$PROJECT_DIR/.build"
if ! mkdir "$LOCK_PATH" 2>/dev/null; then
  printf 'Another installer build holds %s.\n' "$LOCK_PATH" >&2; exit 75
fi
LOCK_ACQUIRED=true
printf '%s\n' "$$" > "$LOCK_PATH/pid"
SOURCE_IDENTITY="$(python3 "$PROJECT_DIR/Scripts/build_contract.py" source-identity "$PROJECT_DIR")"
PACKAGING_PYTHON_PATH=""
for candidate in "${PACKAGING_PYTHON:-}" /opt/homebrew/bin/python3 /usr/local/bin/python3 python3; do
  [[ -n "$candidate" ]] || continue
  if "$candidate" -c 'import sys; raise SystemExit(sys.version_info < (3, 10))' 2>/dev/null; then
    PACKAGING_PYTHON_PATH="$candidate"; break
  fi
done
[[ -n "$PACKAGING_PYTHON_PATH" ]] || { printf 'Packaging requires Python 3.10+.\n' >&2; exit 1; }
TOOLS_DIR="$PROJECT_DIR/.build/dmg-tools"
cd "$PROJECT_DIR"
for target in "${ARCHITECTURES[@]}"; do
  DESTINATION="$OUTPUT_DIR/MP4Flow-$VERSION-$target"
  ARTIFACT_NAME="MP4Flow-$VERSION-$target"
  VERIFY_ARGS=(--arch "$target" --bundle --require-kit)
  if $FORMAL; then
    chip=AppleSilicon
    [[ "$target" == arm64 ]] || chip=Intel
    ARTIFACT_NAME="MP4Flow-$VERSION-Mac-$chip"
    if $EXTERNAL_ENGINE; then VERIFY_ARGS+=(--external-engine); else VERIFY_ARGS+=(--compatibility-runtime); fi
  fi
  STAGE_DIR="$(mktemp -d "$OUTPUT_DIR/.mp4flow-$target.XXXXXX")"
  [[ -n "$STAGE_DIR" && -d "$STAGE_DIR" && "$STAGE_DIR" == "$OUTPUT_DIR/.mp4flow-$target."* ]] || {
    STAGE_DIR=""; printf 'Unable to create an owned installer staging directory.\n' >&2; exit 1
  }
  APP_PATH="$STAGE_DIR/MP4Flow.app"
  SYMBOLS_PATH="$STAGE_DIR/MP4Flow.app.dSYM"
  DMG_PATH="$STAGE_DIR/$ARTIFACT_NAME.dmg"
  # Keep the compiler's own TMPDIR unchanged: a long/non-ASCII installer path
  # can exceed Darwin's short compiler/IPC temporary-path budget. The app-only
  # builder works in an owned system-temp directory, then we move the completed
  # bundle into this installer's still-unpublished group.
  APP_BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mp4flow-native-app.XXXXXX")"
  [[ -n "$APP_BUILD_DIR" && -d "$APP_BUILD_DIR" ]] || {
    APP_BUILD_DIR=""; printf 'Unable to create an app build directory.\n' >&2; exit 1
  }
  # Local Kit overrides make SwiftPM remove Package.resolved. Restore the exact
  # original lock after the formal build so source identity remains reproducible.
  LOCK_SNAPSHOT=""
  if $FORMAL && [[ -n "${MP4FLOW_NEXTFRAMEPLAYER_PATH:-}" && -f Package.resolved ]]; then
    LOCK_SNAPSHOT="$STAGE_DIR/resolved-before.json"
    cp Package.resolved "$LOCK_SNAPSHOT"
  fi
  BUILD_RC=0
  MP4FLOW_ARCH="$target" APP_OUTPUT_PATH="$APP_BUILD_DIR/MP4Flow.app" ./Scripts/build-app.sh || BUILD_RC=$?
  if [[ -n "$LOCK_SNAPSHOT" ]]; then
    [[ ! -e Package.resolved ]] && cp "$LOCK_SNAPSHOT" Package.resolved
    cmp -s Package.resolved "$LOCK_SNAPSHOT" || { echo 'Unexpected dependency lock change' >&2; exit 1; }
    rm "$LOCK_SNAPSHOT"
  fi
  [[ "$BUILD_RC" == 0 ]] || exit "$BUILD_RC"
  mv "$APP_BUILD_DIR/MP4Flow.app" "$APP_PATH"
  rmdir "$APP_BUILD_DIR"
  APP_BUILD_DIR=""
  xcrun dsymutil "$APP_PATH/Contents/MacOS/MP4Flow" -o "$SYMBOLS_PATH"
  xcrun strip -S -x "$APP_PATH/Contents/MacOS/MP4Flow"
  if $FORMAL; then
    if ! $EXTERNAL_ENGINE; then
      python3 Scripts/formal_compatibility.py split "$APP_PATH" "$target" \
        "$MP4FLOW_CORRESPONDING_SOURCE" "$MP4FLOW_CORRESPONDING_SOURCE_SHA256"
    fi
    codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID_APPLICATION" "$APP_PATH"
  else
    codesign --force --sign - --timestamp=none "$APP_PATH"
  fi
  codesign --verify --deep --strict --verbose=2 "$APP_PATH"
  python3 Scripts/verify_native_binary.py "${VERIFY_ARGS[@]}" --symbols "$SYMBOLS_PATH" "$APP_PATH"
  if $FORMAL; then
    APP_SUBMISSION="$STAGE_DIR/MP4Flow-app-notary.zip"
    ditto -c -k --keepParent "$APP_PATH" "$APP_SUBMISSION"
    ./Scripts/notarize-artifact.sh "$APP_SUBMISSION" "$MP4FLOW_NOTARY_EVIDENCE_DIR/$target/app" "$NOTARYTOOL_PROFILE"
    xcrun stapler staple "$APP_PATH"
    xcrun stapler validate "$APP_PATH"
    codesign --verify --deep --strict --verbose=2 "$APP_PATH"
    rm "$APP_SUBMISSION"
  fi
  if [[ ! -x "$TOOLS_DIR/bin/python3" ]]; then "$PACKAGING_PYTHON_PATH" -m venv "$TOOLS_DIR"; fi
  "$TOOLS_DIR/bin/python3" -m pip install --disable-pip-version-check --quiet -r Scripts/dmg-requirements.txt
  swift Scripts/create-dmg-background.swift "$STAGE_DIR/background.png" "$target"
  "$TOOLS_DIR/bin/dmgbuild" -s Scripts/dmg-settings.py -D app="$APP_PATH" -D background="$STAGE_DIR/background.png" \
    "MP4Flow $VERSION $target Installer" "$DMG_PATH"
  hdiutil verify "$DMG_PATH"
  if $FORMAL; then
    codesign --timestamp --sign "$DEVELOPER_ID_APPLICATION" --identifier "com.ixiehao.mp4flow.dmg.$target" "$DMG_PATH"
    codesign --verify --strict --verbose=2 "$DMG_PATH"
    ./Scripts/notarize-artifact.sh "$DMG_PATH" "$MP4FLOW_NOTARY_EVIDENCE_DIR/$target/dmg" "$NOTARYTOOL_PROFILE"
    xcrun stapler staple "$DMG_PATH"
    xcrun stapler validate "$DMG_PATH"
    codesign --verify --strict --verbose=2 "$DMG_PATH"
    hdiutil verify "$DMG_PATH"
    spctl --assess --type open --context context:primary-signature --verbose=4 "$DMG_PATH"
  fi
  VALIDATION_MOUNT="$(mktemp -d "${TMPDIR:-/tmp}/mp4flow-installer-check.XXXXXX")"
  [[ -n "$VALIDATION_MOUNT" && -d "$VALIDATION_MOUNT" ]] || {
    VALIDATION_MOUNT=""; printf 'Unable to create a validation mount.\n' >&2; exit 1
  }
  if ! hdiutil attach -readonly -noverify -noautoopen -mountpoint "$VALIDATION_MOUNT" "$DMG_PATH" >/dev/null; then
    [[ ! -d "$VALIDATION_MOUNT/MP4Flow.app" ]] || MOUNTED=true
    printf 'Unable to mount final installer.\n' >&2; exit 1
  fi
  MOUNTED=true
  "$TOOLS_DIR/bin/python3" Scripts/verify-dmg-layout.py "$VALIDATION_MOUNT" MP4Flow.app
  codesign --verify --deep --strict --verbose=2 "$VALIDATION_MOUNT/MP4Flow.app"
  python3 Scripts/verify_native_binary.py "${VERIFY_ARGS[@]}" --symbols "$SYMBOLS_PATH" "$VALIDATION_MOUNT/MP4Flow.app"
  if $FORMAL; then
    xcrun stapler validate "$VALIDATION_MOUNT/MP4Flow.app"
    spctl --assess --type execute --verbose=4 "$VALIDATION_MOUNT/MP4Flow.app"
  fi
  hdiutil detach "$VALIDATION_MOUNT" -quiet
  MOUNTED=false
  rmdir "$VALIDATION_MOUNT"
  VALIDATION_MOUNT=""
  (cd "$STAGE_DIR" && shasum -a 256 "$ARTIFACT_NAME.dmg" > "$ARTIFACT_NAME.dmg.sha256")
  [[ "$SOURCE_IDENTITY" == "$(python3 Scripts/build_contract.py source-identity "$PROJECT_DIR")" ]] || {
    printf 'Source changed during packaging; refusing publication.\n' >&2; exit 1
  }
  PROVENANCE_ARGS=()
  if $FORMAL; then PROVENANCE_ARGS+=(--formal); fi
  python3 Scripts/build_contract.py provenance "$PROJECT_DIR" "$target" "$STAGE_DIR/build-provenance.json" --bundle "$APP_PATH" "${PROVENANCE_ARGS[@]}"
  rm "$STAGE_DIR/background.png"
  python3 Scripts/build_contract.py publish "$STAGE_DIR" "$DESTINATION"
  STAGE_DIR=""
  FORMAL_COMPLETE=true
  printf 'Created %s/%s.dmg\n' "$DESTINATION" "$ARTIFACT_NAME"
done
