#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_ENV:?Run only in a GitHub Actions job}"
: "${GITHUB_PATH:?Run only in a GitHub Actions job}"

case "${MP4FLOW_ARCH:?Specify the native architecture}" in
  arm64)
    brew list ffmpeg >/dev/null 2>&1 || brew install ffmpeg
    brew list ffmpeg-full >/dev/null 2>&1 || brew install ffmpeg-full
    mp4flow_media_bin="$(brew --prefix ffmpeg-full)/bin"
    ;;
  x86_64)
    # Use MacPorts Intel packages with VideoToolbox support. /opt/local/bin
    # is already part of the App's normal dependency lookup.
    cd "${RUNNER_TEMP:?Run only in a GitHub Actions job}"
    package=MacPorts-2.12.7-26-Tahoe.pkg
    curl --proto '=https' --fail --silent --show-error --location --retry 3 \
      --max-time 120 --output "$package" \
      "https://github.com/macports/macports-base/releases/download/v2.12.7/$package"
    printf '%s  %s\n' 588f14ccd3c6199559a070a80e6cddd6871721a08cc434775bf54378fd667910 "$package" | shasum -a 256 -c
    pkgutil --check-signature "$package"
    sudo installer -pkg "$package" -target /
    mp4flow_media_bin=/opt/local/bin
    "$mp4flow_media_bin/port" info ffmpeg >/dev/null 2>&1 || sudo "$mp4flow_media_bin/port" -N sync
    # Prefer signed binary archives, but allow MacPorts to build a
    # dependency from source when its archive has not been published yet.
    sudo "$mp4flow_media_bin/port" -N install ffmpeg
    "$mp4flow_media_bin/ffmpeg" -hide_banner -filters | grep -E '[[:space:]]transpose_vt[[:space:]]'
    "$mp4flow_media_bin/ffprobe" -version
    ;;
  *)
    printf 'Unsupported native architecture: %s\n' "$MP4FLOW_ARCH" >&2
    exit 2
    ;;
esac

printf '%s\n' "$mp4flow_media_bin" >> "$GITHUB_PATH"
printf 'MP4FLOW_TEST_FFMPEG=%s/ffmpeg\n' "$mp4flow_media_bin" >> "$GITHUB_ENV"
