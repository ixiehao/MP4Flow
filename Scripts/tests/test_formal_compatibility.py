import hashlib
from pathlib import Path
import tempfile
import unittest
import zipfile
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

    def test_stage_rejects_wrong_source_before_unpack(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            prior = self.source_fixture(root)
            with self.assertRaisesRegex(ValueError, 'SHA-256 mismatch'):
                formal.stage(root / 'MP4Flow.app', 'arm64', prior, '0' * 64)


if __name__ == '__main__':
    unittest.main()
