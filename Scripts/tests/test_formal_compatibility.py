import hashlib
from pathlib import Path
import tempfile
import unittest
import zipfile
from unittest.mock import patch
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import formal_compatibility as formal


class CorrespondingSourceTests(unittest.TestCase):
    def source_fixture(self, root, corrupt=False):
        path = root / 'source.zip'
        source = b'upstream source'
        tool = b'pinned wheel'
        checksums = f'{hashlib.sha256(source).hexdigest()}  source.tar.xz\n{hashlib.sha256(tool).hexdigest()}  tool.whl\n'
        with zipfile.ZipFile(path, 'w') as archive:
            archive.writestr('source/sources/source.tar.xz', b'wrong' if corrupt else source)
            archive.writestr('source/build-tools/tool.whl', tool)
            for architecture in formal.MANIFEST:
                archive.writestr(f'source/{architecture}/build-records/INPUTS.sha256', checksums)
                archive.writestr(f'source/{architecture}/licenses/LICENSE.txt', 'copyright and license')
                archive.writestr(f'source/{architecture}/README-Release.md', 'rebuild instructions')
        return path

    def test_source_archive_keeps_both_architectures_and_exact_inputs(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            prior = self.source_fixture(root)
            final = root / formal.SOURCE_NAME
            formal.prepare_source(prior, formal.digest(prior), final)
            with zipfile.ZipFile(final) as archive:
                for arch in formal.MANIFEST:
                    formal.verify_build_inputs(archive, final.stem, arch)
                    self.assertEqual(archive.read(f'{final.stem}/{arch}/licenses/LICENSE.txt'), b'copyright and license')
                self.assertEqual(archive.read(f'{final.stem}/sources/source.tar.xz'), b'upstream source')
            with self.assertRaisesRegex(ValueError, 'replace'):
                formal.prepare_source(prior, formal.digest(prior), final)

    def test_changed_input_or_release_digest_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            prior = self.source_fixture(root, corrupt=True)
            final = root / formal.SOURCE_NAME
            with self.assertRaisesRegex(ValueError, 'SHA-256 mismatch'):
                formal.prepare_source(prior, '0' * 64, final)
            with self.assertRaisesRegex(ValueError, 'input mismatch'):
                formal.prepare_source(prior, formal.digest(prior), final)
            self.assertFalse(final.exists())

    def test_split_updates_nested_macos_bundle_and_retains_license_material(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            source = self.source_fixture(root)
            app = root / 'MP4Flow.app'
            res = formal.resources(app)
            dist = res / 'G0Distribution'
            for directory in ('sources', 'build-records', 'licenses'):
                (dist / directory).mkdir(parents=True)
            with zipfile.ZipFile(source) as archive:
                for relative in ('sources/source.tar.xz', 'build-records/INPUTS.sha256', 'licenses/LICENSE.txt', 'README-Release.md'):
                    prefix = 'source/' if relative.startswith('sources/') else 'source/arm64/'
                    (dist / relative).write_bytes(archive.read(prefix + relative))
            (dist / 'LGPL-NOTICE.txt').write_text(
                "The corresponding source archives, exact dependency hashes, upstream license texts, local patches, and build instructions are included in each application's Contents/Resources/G0Distribution directory. The separate pinned build-tools archive accompanies every release and is available alongside the binary packages."
            )
            (res / 'NextFramePlayerKit-build.json').write_text('{}')
            catalogs = res / 'NextFramePlayer_NextFramePlayerKit.bundle/Contents/Resources'
            for language in formal.NOTICES:
                catalog = catalogs / f'{language}.lproj/Localizable.strings'
                catalog.parent.mkdir(parents=True)
                catalog.write_text('"Compatibility libraries notice" = "old";\n')
            with patch.object(formal, 'verify_runtime'):
                formal.split(app, 'arm64', source, formal.digest(source))
            self.assertFalse((dist / 'sources').exists())
            self.assertTrue((dist / 'licenses/LICENSE.txt').exists())
            self.assertTrue((dist / 'Download Corresponding Source.webloc').exists())
            for language, notice in formal.NOTICES.items():
                self.assertIn(notice, (catalogs / f'{language}.lproj/Localizable.strings').read_text())

    def test_external_metadata_requires_expected_release_and_architecture(self):
        record = {"architecture": "arm64", "runtimeManifestSHA256": formal.MANIFEST["arm64"],
                  "sourceURL": formal.SOURCE_URL, "sourceSHA256": "a" * 64,
                  "fileName": "MP4Flow-1.7.0-Mac-AppleSilicon-CompatibilityEngine.zip",
                  "url": "https://github.com/ixiehao/MP4Flow/releases/download/v1.7.0/MP4Flow-1.7.0-Mac-AppleSilicon-CompatibilityEngine.zip",
                  "archiveRoot": "engine-arm64", "sha256": "b" * 64, "bytes": 100}
        formal.validate_external_metadata(record, "arm64")
        with self.assertRaises(ValueError):
            formal.validate_external_metadata(record, "x86_64")
        with self.assertRaises(ValueError):
            formal.validate_external_metadata({**record, "url": "https://example.invalid/engine.zip"}, "arm64")
        with self.assertRaises(ValueError):
            formal.validate_external_metadata({**record, "archiveRoot": "../outside"}, "arm64")

    def test_stage_rejects_wrong_source_before_unpack(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            prior = self.source_fixture(root)
            with self.assertRaisesRegex(ValueError, 'SHA-256 mismatch'):
                formal.stage(root / 'MP4Flow.app', 'arm64', prior, '0' * 64)


if __name__ == '__main__':
    unittest.main()
