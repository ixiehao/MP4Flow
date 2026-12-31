#!/usr/bin/env bash
# Prepare release and test binaries while the independent media tools install.
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$PROJECT_DIR"
: "${MP4FLOW_ARCH:?Specify the native architecture}"
: "${APP_OUTPUT_PATH:?Specify the CI app output path}"
[[ "$MP4FLOW_ARCH" == "$(uname -m)" ]] || exit 2

# Time each actual command even while the other preparation lane is running.
time_phase() {
  local phase="$1"
  shift
  local started completed status=0
  started="$(date +%s)"
  printf 'MP4FLOW_CI_PHASE start %s %s\n' "$phase" "$started"
  "$@" || status=$?
  completed="$(date +%s)"
  printf 'MP4FLOW_CI_PHASE end %s %s %s %s\n' "$phase" "$completed" "$((completed - started))" "$status"
  return "$status"
}

compile_native() {
  # These two SwiftPM operations share a scratch directory and must remain sequential.
  time_phase release ./Scripts/build-app.sh
  time_phase test-build swift build --build-tests --arch "$MP4FLOW_ARCH" \
    --scratch-path ".build/native-$MP4FLOW_ARCH" -Xswiftc -strict-concurrency=complete
}

compile_native &
compile_pid=$!
time_phase media ./Scripts/install-native-ci-media.sh &
media_pid=$!

# Wait for both children explicitly: the step must fail when either lane fails.
compile_status=0
media_status=0
wait "$compile_pid" || compile_status=$?
wait "$media_pid" || media_status=$?
if [[ "$compile_status" -ne 0 || "$media_status" -ne 0 ]]; then
  printf 'Native preparation failed: compile=%s media=%s\n' "$compile_status" "$media_status" >&2
  exit 1
fi
