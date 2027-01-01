#!/usr/bin/env python3
"""Reuse the verified 1.7.0 runtime and publish its corresponding source separately."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import plistlib
import re
import shutil
import subprocess
import tempfile
import zipfile


MANIFEST = {
    "arm64": "32b04a696010d0f2e173c5cf320392a2202274b377fccfa649942165964cba8b",
    "x86_64": "ff3db4353f508e5632e26cbb57be5fc03c9dd3bdd9d90904e1cf14dba4c3152c",
}
SOURCE_NAME = "MP4Flow-1.7.0-CompatibilitySource.zip"
SOURCE_URL = f"https://github.com/ixiehao/MP4Flow/releases/download/v1.7.0/{SOURCE_NAME}"
RELEASE_URL = "https://github.com/ixiehao/MP4Flow/releases/tag/v1.7.0"
KIT_COMMIT = "1951fbce7e7502d63e89b4f0ef4404fec0188a58"
NOTICES = {
    "en": "The optional runtime uses FFmpeg and libmpv under LGPL 2.1 or later. Licenses and rebuild instructions are included; corresponding source and build tools are available separately from the same release.",
    "zh-Hans": "可选运行时使用 LGPL 2.1 或更新版本许可的 FFmpeg 和 libmpv。随附许可及本地重建说明，对应源码和构建工具可在同一发行页面单独下载。",
    "zh-Hant": "選用執行環境使用 LGPL 2.1 或更新版本授權的 FFmpeg 和 libmpv。隨附授權及本機重建說明，對應原始碼和建置工具可在同一發行頁面另行下載。",
    "ja": "オプションのランタイムは LGPL 2.1 以降の FFmpeg と libmpv を使用します。ライセンスと再ビルド手順を同梱し、対応するソースとビルドツールは同じリリースから別途入手できます。",
}


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def verify_hash(path, expected):
    if not re.fullmatch(r"[0-9a-f]{64}", expected) or digest(path) != expected:
        raise ValueError(f"SHA-256 mismatch for {Path(path).name}")


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def run(*args):
    subprocess.run(args, check=True)


def metadata(app):
    with (app / "Contents/Info.plist").open("rb") as stream:
        return plistlib.load(stream)


def resources(app):
    return app / "Contents/Resources"


def verify_runtime(app, architecture):
    runtime = resources(app) / "G0Runtime"
    manifest = runtime / "bin/trusted-manifest.txt"
    expected = MANIFEST[architecture]
    verify_hash(manifest, expected)
    binary = app / "Contents/MacOS/MP4Flow"
    if expected.encode() not in binary.read_bytes():
        raise ValueError("The executable is not bound to the fixed runtime manifest")
    if output("/usr/bin/lipo", "-archs", str(binary)) != architecture:
        raise ValueError("The application has an unexpected architecture")
    run(str(runtime / "bin/trusted-launcher"), "--verify")


def stage(app, architecture, source, expected):
    verify_hash(source, expected)
    with tempfile.TemporaryDirectory(prefix="mp4flow-released-runtime-") as scratch:
        run("/usr/bin/ditto", "-x", "-k", str(source), scratch)
        original = Path(scratch) / "MP4Flow.app"
        reference = metadata(original)
        target = metadata(app)
        for key in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion", "LSMinimumSystemVersion"):
            if reference[key] != target[key]:
                raise ValueError(f"Released runtime source has a mismatched {key}")
        run("/usr/bin/codesign", "--verify", "--deep", "--strict", str(original))
        record = json.loads((resources(original) / "NextFramePlayerKit-build.json").read_text())
        target_record = json.loads((resources(app) / "NextFramePlayerKit-build.json").read_text())
        if record["commit"] != KIT_COMMIT or target_record["commit"] != KIT_COMMIT:
            raise ValueError("Unexpected Kit revision for the 1.7.0 runtime")
        if record["runtimeManifestSHA256"] != MANIFEST[architecture] or record["runtimeArchitecture"] != architecture:
            raise ValueError("Released runtime identity is inconsistent")
        verify_runtime(original, architecture)
        for name in ("G0Runtime", "G0Distribution"):
            destination = resources(app) / name
            if destination.exists() or destination.is_symlink():
                raise ValueError(f"Compatibility destination already exists: {name}")
            run("/usr/bin/ditto", str(resources(original) / name), str(destination))
        target_record.update({
            "hostCommit": record["hostCommit"],
            "runtimeManifestSHA256": MANIFEST[architecture],
            "runtimeMinimumMacOS": "13.0",
            "runtimeArchitecture": architecture,
            "reusedReleasedZipSHA256": expected,
        })
        (resources(app) / "NextFramePlayerKit-build.json").write_text(json.dumps(target_record, indent=2) + "\n")
        verify_runtime(app, architecture)


def zip_digest(archive, name):
    with archive.open(name) as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def archive_root(archive):
    names = [PurePosixPath(info.filename) for info in archive.infolist()]
    if any(path.is_absolute() or ".." in path.parts for path in names):
        raise ValueError("Unsafe archive path")
    roots = {path.parts[0] for path in names if path.parts}
    if len(roots) != 1:
        raise ValueError("Expected a single corresponding source root")
    return roots.pop()


def verify_build_inputs(archive, root, architecture):
    checksums = archive.read(f"{root}/{architecture}/build-records/INPUTS.sha256").decode()
    for line in checksums.splitlines():
        expected, name = line.split(maxsplit=1)
        directory = "build-tools" if name.endswith(".whl") else "sources"
        if zip_digest(archive, f"{root}/{directory}/{name}") != expected:
            raise ValueError(f"Corresponding build input mismatch: {name}")


def prepare_source(source, expected, destination):
    verify_hash(source, expected)
    if destination.exists():
        raise ValueError("Refusing to replace a corresponding source archive")
    with zipfile.ZipFile(source) as original:
        root = archive_root(original)
        for architecture in MANIFEST:
            verify_build_inputs(original, root, architecture)
        new_root = destination.stem
        with zipfile.ZipFile(destination, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as result:
            for info in original.infolist():
                relative = PurePosixPath(info.filename).relative_to(root)
                if info.is_dir() or any(part.startswith("._") for part in relative.parts) or relative == PurePosixPath("README.md"):
                    continue
                if relative.name == "Compatibility-README.md":
                    payload = (f"MP4Flow 1.7.0 fixed optional compatibility runtime ({relative.parts[0]}).\n"
                               f"The runtime is bundled in the installer; source, patches and build tools are included in this archive.\n"
                               f"See README-Release.md for rebuild and replacement instructions. {RELEASE_URL}\n").encode()
                elif relative.name == "LGPL-NOTICE.txt":
                    payload = (f"FFmpeg and libmpv are distributed under LGPL 2.1 or later. The original copyrights remain with their respective authors. "
                               f"Users may modify the libraries for their own use and reverse engineer the combined work to debug those modifications. "
                               f"Complete corresponding source, licenses, patches and build tools are in this archive at {RELEASE_URL}.\n").encode()
                else:
                    payload = original.read(info)
                result.writestr(f"{new_root}/{relative}", payload)
            result.writestr(f"{new_root}/README.md", f"""# MP4Flow 1.7.0 compatibility libraries — corresponding source

MP4Flow bundles the fixed optional FFmpeg/libmpv runtime for the selected architecture. FFmpeg and libmpv are distributed under LGPL 2.1 or later; their original copyrights and the user's modification and reverse-engineering rights are preserved. See each architecture's licenses and README-Release.md for build and replacement instructions.

The shared `sources/` and `build-tools/` directories contain the exact inputs for both architecture-specific build records. The included Kit source archive is the fixed 0.3.1 revision {KIT_COMMIT}. The host application source is available at {RELEASE_URL}.

Complete corresponding source and build tools are available free of charge with the binary installers at {RELEASE_URL}. The app includes the runtime, license texts and instructions, so playback does not require a separate download.
""")
    with zipfile.ZipFile(destination) as result:
        for architecture in MANIFEST:
            verify_build_inputs(result, destination.stem, architecture)


def split(app, architecture, source, expected):
    verify_hash(source, expected)
    verify_runtime(app, architecture)
    distribution = resources(app) / "G0Distribution"
    source_dir = distribution / "sources"
    if not source_dir.is_dir():
        raise ValueError("Full corresponding source is required before optimizing the installer")
    with zipfile.ZipFile(source) as archive:
        root = archive_root(archive)
        verify_build_inputs(archive, root, architecture)
        for path in distribution.rglob("*"):
            if not path.is_file() or path.name in {"Compatibility-README.md", "LGPL-NOTICE.txt"}:
                continue
            relative = path.relative_to(distribution).as_posix()
            member = f"{root}/{relative}" if relative.startswith("sources/") else f"{root}/{architecture}/{relative}"
            if zip_digest(archive, member) != digest(path):
                raise ValueError(f"Corresponding source or build material mismatch: {relative}")
    bundle = resources(app) / "NextFramePlayer_NextFramePlayerKit.bundle"
    localized = {}
    for language, notice_text in NOTICES.items():
        catalogs = list(bundle.rglob(f"{language}.lproj/Localizable.strings"))
        if len(catalogs) != 1:
            raise ValueError(f"Expected one compatibility catalog in {language}")
        catalog = catalogs[0]
        text, count = re.subn(r'(?m)^"Compatibility libraries notice" = "[^"\n]*";$',
                             lambda _: f'"Compatibility libraries notice" = "{notice_text}";', catalog.read_text())
        if count != 1:
            raise ValueError(f"Missing compatibility source notice in {language}")
        localized[catalog] = text
    notice = distribution / "LGPL-NOTICE.txt"
    text = notice.read_text()
    old = "The corresponding source archives, exact dependency hashes, upstream license texts, local patches, and build instructions are included in each application's Contents/Resources/G0Distribution directory. The separate pinned build-tools archive accompanies every release and is available alongside the binary packages."
    replacement = f"The corresponding source archives, exact dependency hashes, upstream license texts, local patches, build instructions, and pinned build tools are freely available in {SOURCE_NAME} alongside the binary installers at {RELEASE_URL}. License texts and the local rebuild/replacement instructions remain available in the application's Contents/Resources/G0Distribution directory."
    if old not in text:
        raise ValueError("Unexpected LGPL notice; review before changing source placement")
    # Complete source and localization checks before altering the candidate.
    shutil.rmtree(source_dir)
    notice.write_text(text.replace(old, replacement))
    rebuild = distribution / "README-Release.md"
    rebuild.write_text(f"Complete sources and build tools are in {SOURCE_URL}; download and extract that archive before following these rebuild instructions.\n\n" + rebuild.read_text())
    (distribution / "Compatibility-README.md").write_text(f"""# MP4Flow optional compatibility runtime

The signed runtime is bundled. License texts, build and replacement instructions remain available here.
Download the complete architecture-specific corresponding source and pinned build tools from the same release:

- {SOURCE_URL}
- SHA-256: `{expected}`

In the archive select the `{architecture}` build records; the shared sources and tools are the exact inputs.
Runtime manifest SHA-256: `{MANIFEST[architecture]}`.
""")
    with (distribution / "Download Corresponding Source.webloc").open("wb") as stream:
        plistlib.dump({"URL": SOURCE_URL}, stream)
    for catalog, text in localized.items():
        catalog.write_text(text)
    record_path = resources(app) / "NextFramePlayerKit-build.json"
    record = json.loads(record_path.read_text())
    record["correspondingSource"] = {"url": SOURCE_URL, "sha256": expected}
    record_path.write_text(json.dumps(record, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    for command in ("stage", "split"):
        sub = commands.add_parser(command)
        sub.add_argument("app", type=Path)
        sub.add_argument("architecture", choices=MANIFEST)
        sub.add_argument("source", type=Path)
        sub.add_argument("sha256")
    verify = commands.add_parser("verify")
    verify.add_argument("app", type=Path)
    verify.add_argument("architecture", choices=MANIFEST)
    source = commands.add_parser("prepare-source")
    source.add_argument("source", type=Path)
    source.add_argument("sha256")
    source.add_argument("destination", type=Path)
    args = parser.parse_args()
    if args.action == "prepare-source":
        prepare_source(args.source, args.sha256, args.destination)
    elif args.action == "verify":
        verify_runtime(args.app, args.architecture)
    elif args.action == "stage":
        stage(args.app, args.architecture, args.source, args.sha256)
    else:
        split(args.app, args.architecture, args.source, args.sha256)


if __name__ == "__main__":
    main()
