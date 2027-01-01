# Building the DMG installer

`Scripts/package-dmg.sh` builds a self-contained drag-to-install DMG. Its Finder window uses the MP4Flow app icon on the left and an Applications shortcut on the right, with the same 960 × 600 installation layout used by ShotTessera. MP4Flow's background artwork and text are original to this project.

## Prerequisites

- Xcode Command Line Tools
- Python 3.10 or newer with `venv`; set `PACKAGING_PYTHON` to select an executable
- Network access on the first run to install the pinned `dmgbuild` dependency
- FFmpeg is not required to build the app or DMG

## Create a local installer

```sh
./Scripts/package-dmg.sh
```

The default command creates **two independent native installers**, Apple Silicon (`arm64`) and Intel (`x86_64`). Both use the same conversion rules. Each verified group is published into `dist/MP4Flow-<version>-<arch>/` and contains the DMG, SHA-256 file, stripped app, matching external dSYM and build provenance. The script signs ad hoc, remounts the final image, validates the actual CPU slice, macOS minimum, resources, signature and Finder layout. It never replaces an existing artifact group, including a dangling symbolic link.

For a test build, use a dedicated output directory to preserve existing installers:

```sh
OUTPUT_DIR="$PWD/dist/local-test" ./Scripts/package-dmg.sh
```

Build just one architecture with `--arch arm64` or `--arch x86_64`. Use `--preflight-only` to check both destination names before compiling. Relative output directories are relative to the caller. Choose a new output directory when retaining an earlier test build with the same version.

For GitHub Releases, use `MP4Flow-<version>-Mac-AppleSilicon.dmg` and `MP4Flow-<version>-Mac-Intel.dmg` for the verified DMGs. Generate each `.sha256` file using its public filename. Keep the build provenance and dSYM in the release archive.

Architecture-specific SwiftPM caches are separate (`.build/native-arm64` and `.build/native-x86_64`). A packaging lock protects the shared tool environment. Owned staging directories are removed on failure; a mounted image that cannot be detached is preserved with its lock for diagnosis. Publication uses an exclusive atomic directory rename, so a concurrent file or directory cannot be overwritten.

For an app-only build, set `MP4FLOW_ARCH=arm64` (or `x86_64`) and `APP_OUTPUT_PATH` to a **new** `.app` inside the project or the temporary build directory, then run `./Scripts/build-app.sh`. This entry point also refuses to replace an existing app. Both build entry points obtain the executable/resource location from SwiftPM instead of assuming `.build/release`.

## Signing and distribution

The default local test workflow uses ad-hoc signing and is not notarized; it requires no Developer ID certificate. Verify the final mounted app with `codesign --verify --deep --strict --verbose=2`, verify the exact single architecture in each native build, and test launch, dependency detection and conversion from the packaged app. An ad-hoc signature verifies the bundle's integrity but does not establish an Apple-verified publisher identity. Gatekeeper may require the user to approve the downloaded app in macOS Privacy & Security; describe that limitation accurately without recommending that users disable Gatekeeper globally.

The formal `--formal` workflow preserves the verified nested Developer ID runtime, signs the app, notarizes and staples the app, then signs, notarizes and staples the final DMG. It verifies the mounted app and the final image, and records the submission identities and logs in the specified evidence directory. Verify Gatekeeper and the actual installation on the target environments. Generate the checksum only after the final artifact is complete. Do not label an ad-hoc build as notarized.

## Formal 1.7.0 Build 35 DMG repack

Build 35 uses the fixed Kit 0.3.1 and the separately delivered, previously notarized engine archives. The native app is rebuilt from the release source with a matching external dSYM and contains only the engine metadata and offline license material. Runtime installation is initiated by the user; it verifies the exact archive SHA-256 and size and the fixed signed runtime before selection. The complete corresponding source and pinned build tools accompany the installers and engines in the same release.

Use `Scripts/formal_compatibility.py prepare-source INPUT INPUT_SHA256 OUTPUT --external-engine` to prepare `MP4Flow-1.7.0-CompatibilitySource.zip`. With the verified, published engine archive bytes under the corresponding MP4Flow public filename, `Scripts/formal_compatibility.py external-metadata ARCH ENGINE ENGINE_SHA256 SOURCE SOURCE_SHA256 OUTPUT_JSON` creates the architecture-specific pinned metadata. Older engine archive root names are recorded separately so the public filename may be product-specific while the notarized bytes remain identical.

```sh
DEVELOPER_ID_APPLICATION="Developer ID Application: …" \
NOTARYTOOL_PROFILE="…" \
MP4FLOW_ENGINE_METADATA="/path/to/engine-arm64.json" \
MP4FLOW_CORRESPONDING_SOURCE="/path/to/MP4Flow-1.7.0-CompatibilitySource.zip" \
MP4FLOW_CORRESPONDING_SOURCE_SHA256="…" \
./Scripts/package-dmg.sh --formal --external-engine --arch arm64 --output-dir /path/to/new-output
```

Run separately with `--arch x86_64` and its matching metadata. The final DMG, SHA-256, app, dSYM and provenance are written to the fresh architecture-specific group. The independent engine and source archives are published as separate attachments. The original `--formal` bundled-runtime path is retained for the earlier repackage comparison.

## Compatibility evidence

Cross-compiling Intel on Apple Silicon proves the binary can be built, not that it ran on physical Intel hardware. Rosetta execution, native hardware tests and old/new macOS acceptance are separate results. See [platform support and future macOS readiness](PLATFORMS.md). Preserve each matching dSYM outside disposable caches. `python3 -m unittest discover -s Scripts/tests -v` covers failure and concurrent-publication boundaries without touching installed apps.
## NextFramePlayerKit and installer licenses

The default SwiftPM build resolves the pinned public NextFramePlayerKit commit.
A local checkout override for an installer must be a clean Git checkout of the
same commit. The app builder copies the three frozen licenses (Kit,
MediaPlayback, and Tabler) and records the Kit version, revision, and license
hashes in `NextFramePlayerKit-build.json`. The app and final mounted DMG are
checked for the linked playback session, Kit resource bundle, and license
integrity. Build provenance includes the same Kit record. Installer builds
require the Kit; the explicit legacy comparison switch is only for SwiftPM
development tests.
