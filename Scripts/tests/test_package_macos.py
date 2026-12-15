"""Exercise universal dylib packaging, relocation and dependency rejection on macOS."""
import contextlib
import importlib.util
import io
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('package_macos', ROOT/'Scripts/package-macos.py')
packager = importlib.util.module_from_spec(spec)
spec.loader.exec_module(packager)


@unittest.skipUnless(sys.platform == 'darwin', 'Requires macOS Mach-O tools')
class UniversalLibraryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='aelab-universal-')
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        self.source = self.root/'toolchain'
        self.source.mkdir()
        self.library = self.source/'libswiftCompatibilityFixture.dylib'
        source = self.source/'fixture.c'
        source.write_text('int fixture(void) { return 7; }\n')
        subprocess.run(['clang', '-dynamiclib', '-arch', 'arm64', '-arch', 'x86_64',
                        '-mmacosx-version-min=14.0', '-Wl,-install_name,@rpath/'+self.library.name,
                        str(source), '-o', str(self.library)], check=True, capture_output=True)

    def test_rejects_dependency_in_either_architecture(self):
        original_output = packager.output
        for architecture in ['arm64', 'x86_64']:
            with self.subTest(architecture=architecture):
                thin = self.root/(architecture+'.dylib')
                combined = self.root/('bad-'+architecture+'.dylib')
                subprocess.run(['lipo', str(self.library), '-thin', architecture, '-output', str(thin)], check=True, capture_output=True)
                subprocess.run(['install_name_tool', '-change', '/usr/lib/libSystem.B.dylib',
                                '/opt/build-machine/libUnexpected.dylib', str(thin)], check=True, capture_output=True)
                subprocess.run(['lipo', str(self.library), '-replace', architecture, str(thin),
                                '-output', str(combined)], check=True, capture_output=True)
                # Model an Intel tool that defaults to showing just its host slice.
                # Verification must explicitly inspect all slices regardless of that default.
                def intel_tool_output(*args):
                    if args[0] == 'otool' and '-arch' not in args:
                        return original_output('otool', '-arch', 'x86_64', *args[1:])
                    return original_output(*args)
                with patch.object(packager, 'output', side_effect=intel_tool_output):
                    with contextlib.redirect_stdout(io.StringIO()), self.assertRaisesRegex(RuntimeError, 'unsupported dependency'):
                        packager.verify(combined)

    def test_prepared_universal_library_runs_after_relocation(self):
        package = self.root/'package'
        executable = package/'bin/aelab'
        executable.parent.mkdir(parents=True)
        source = self.source/'main.c'
        source.write_text('int fixture(void); int main(void) { return fixture() == 7 ? 0 : 1; }\n')
        subprocess.run(['clang', '-mmacosx-version-min=14.0', str(source), str(self.library),
                        '-Wl,-rpath,'+str(self.source), '-o', str(executable)], check=True, capture_output=True)
        original_output = packager.output
        def tool_output(*args):
            if args[:2] == ('swiftc', '-print-target-info'):
                return json.dumps({'paths': {'runtimeResourcePath': str(self.source/'usr/lib/swift')}})
            if Path(args[0]).name == 'swift-stdlib-tool':
                return str(self.library)+'\n'
            return original_output(*args)
        with patch.object(packager, 'output', side_effect=tool_output):
            packager.prepare(executable)
        with contextlib.redirect_stdout(io.StringIO()):
            packager.verify(executable)
        relocated = self.root/'relocated package'
        shutil.move(package, relocated)
        self.library.unlink()
        executable = relocated/'bin/aelab'
        with contextlib.redirect_stdout(io.StringIO()):
            packager.verify(executable)
        subprocess.run([str(executable)], cwd=self.root, check=True, capture_output=True)


if __name__ == '__main__':
    unittest.main()
