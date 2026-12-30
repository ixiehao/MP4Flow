#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: Scripts/check-maintenance.sh [quick|native]

quick   Website source checks, app localization and Python regression tests.
native  All quick checks, strict Swift release build and tests, and synthetic
        media regression. Run on macOS with Swift, FFmpeg and ffprobe available.

Both profiles stop on the first failed check. Default: quick.
EOF
}

if [[ $# -gt 1 ]]; then
  usage >&2
  exit 64
fi
profile="${1:-quick}"
case "$profile" in
  quick|native) ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 64 ;;
esac

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$PROJECT_DIR"

printf '\n== Website source ==\n'
npm run check:website:source
printf '\n== App localization ==\n'
./Scripts/validate-localizations.sh
printf '\n== Python regression tests ==\n'
python3 -m unittest discover -s Scripts/tests -v

if [[ "$profile" == native ]]; then
  printf '\n== Strict Swift release build ==\n'
  swift build -c release -Xswiftc -strict-concurrency=complete
  printf '\n== Strict Swift tests ==\n'
  swift test -Xswiftc -strict-concurrency=complete
  printf '\n== Synthetic media regression ==\n'
  ./Scripts/run-media-regression.sh
fi

printf '\nMaintenance checks passed (%s).\n' "$profile"
