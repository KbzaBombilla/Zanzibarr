import tempfile
import unittest
from pathlib import Path
from publish_library import inventory, digest

class PublisherTests(unittest.TestCase):
    def test_synthetic_nzb_and_manifest(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'sample.nzb'
            data = b'<nzb><head><meta type="title">Sample (2026)</meta></head></nzb>'
            path.write_bytes(data)
            records = list(inventory(Path(tmp)))
            self.assertEqual(len(records), 1)
            entry, actual, manifest = records[0]
            self.assertEqual(entry['releaseName'], 'Sample (2026)')
            self.assertEqual(entry['nzb'], digest(data))
            self.assertEqual(entry['id'], digest((digest(data) + ':').encode()))
            self.assertEqual(actual, data)
            self.assertIsNone(manifest)
            path.with_suffix('.manifest.json').write_text('{"files":[{"original_name":"Sample 1080p.mkv","size":100}]}')
            entry2, _, manifest2 = next(inventory(Path(tmp)))
            self.assertEqual(entry2['releaseName'], 'Sample 1080p.mkv')
            self.assertEqual(entry2['manifest'], digest(manifest2))
            self.assertNotEqual(entry['id'], entry2['id'])

    def test_invalid_xml_never_enters_catalog(self):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / 'invalid.nzb').write_text('<not-nzb/>')
            with self.assertRaises(ValueError):
                list(inventory(Path(tmp)))

if __name__ == '__main__':
    unittest.main()
