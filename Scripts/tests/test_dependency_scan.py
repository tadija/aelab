import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('scanner', Path(__file__).resolve().parents[1] / 'scan-dependencies.py')
scanner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(scanner)


class DependencyScanTests(unittest.TestCase):
    def test_resolved_transitive_scoped_and_branch_dependencies(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'Frontend').mkdir()
            (root / 'Package.resolved').write_text(json.dumps(dict(pins=[
                dict(location='https://github.com/org/lib.git', state=dict(version='1.2.3')),
                dict(location='https://github.com/org/branch', state=dict(revision='a' * 40)),
            ])))
            (root / 'Frontend/package-lock.json').write_text(json.dumps(dict(packages={
                '': dict(name='app'),
                'node_modules/@scope/lib': dict(version='2.0.0'),
                'node_modules/parent/node_modules/nested': dict(version='3.0.0'),
                'node_modules/alias': dict(name='actual-package', version='4.0.0'),
                'node_modules/local': dict(link=True),
            })))
            queries = scanner.queries(root)
            self.assertEqual(len(queries), 5)
            self.assertIn(dict(package=dict(ecosystem='SwiftURL', name='github.com/org/lib'), version='1.2.3'), queries)
            self.assertIn(dict(commit='a' * 40), queries)
            self.assertEqual({q['package']['name'] for q in queries if q.get('package', {}).get('ecosystem') == 'npm'}, {'@scope/lib', 'nested', 'actual-package'})

    def test_swift_url_normalization_matches_advisory_names(self):
        for location in ['https://github.com/Apple/swift-crypto.git', 'ssh://git@github.com/apple/swift-crypto.git', 'git@github.com:apple/swift-crypto.git', 'github.com/apple/swift-crypto']:
            self.assertEqual(scanner.swift_name(location), 'github.com/apple/swift-crypto')
