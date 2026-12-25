#!/usr/bin/env python3
"""Embedded version/build identity, changing Git HEADs, worktrees and source archives."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from fixtures import ROOT


def git(root, *arguments):
    return subprocess.check_output(['git', '-C', str(root), '-c', 'user.name=Build fixture', '-c', 'user.email=fixture@example.invalid', '-c', 'core.hooksPath=/dev/null', '-c', 'commit.gpgsign=false', *arguments], text=True, stderr=subprocess.PIPE).strip()


def main():
    version = (ROOT/'VERSION').read_text().strip()
    configuration = os.environ.get('AELAB_TEST_CONFIGURATION', 'debug')
    expected_build = subprocess.check_output(['sh', str(ROOT/'Scripts/build-metadata.sh'), '--build'], text=True, timeout=10).strip()
    expected_version = subprocess.check_output(['sh', str(ROOT/'Scripts/build-metadata.sh'), '--version'], text=True, timeout=10).strip()
    binaries = ROOT/'.build'/configuration
    with tempfile.TemporaryDirectory(prefix='aelab-version-', dir='/tmp') as directory:
        root = Path(directory); home = root/'uninitialized'
        env = dict(os.environ, AELAB_HOME=str(home), AELAB_PORT='invalid', AELAB_ORIGIN='invalid', AELAB_PUBLIC=str(root/'missing-assets'))
        shutil.copy2(binaries/'aelab', root/'aelab')
        for flag, expected in [('--version', expected_version), ('--build', expected_build)]:
            result = subprocess.run([str(ROOT/'.ae'), flag], cwd=root, env=env, text=True, capture_output=True, timeout=10)
            assert result.returncode == 0 and result.stdout == expected+'\n', result.stderr+result.stdout
        status = subprocess.run(['git', '-C', str(ROOT), 'status', '--porcelain=v1', '--untracked-files=all'], text=True, capture_output=True, timeout=10)
        dirty_checkout = status.returncode == 0 and bool(status.stdout.strip())
        binary_build = subprocess.run([str(root/'aelab'), '--build'], cwd=root, env=env, text=True, capture_output=True, timeout=10)
        binary_version = subprocess.run([str(root/'aelab'), '--version'], cwd=root, env=env, text=True, capture_output=True, timeout=10)
        assert binary_build.returncode == 0 and binary_version.returncode == 0, binary_build.stderr+binary_version.stderr
        actual_build = binary_build.stdout.strip()
        actual_version = binary_version.stdout.strip()
        if configuration == 'debug' and dirty_checkout:
            assert actual_build.startswith(expected_build+'-dirty.') and len(actual_build) == len(expected_build) + len('-dirty.') + 7, actual_build
            assert actual_version == f'{version} ({expected_build[:7]}{actual_build[len(expected_build):]})', (actual_version, actual_build)
        else:
            assert actual_build == expected_build and actual_version == expected_version, (actual_build, actual_version, expected_build, expected_version)
        assert not home.exists(), 'Metadata queries must not initialize runtime state'
        fixture = root/'fixture'; fixture.mkdir()
        for path in ['Plugins/BuildVersion', 'Scripts']:
            shutil.copytree(ROOT/path, fixture/path)
        (fixture/'Sources/Core').mkdir(parents=True)
        (fixture/'Sources/Core/Empty.swift').write_text('public enum Empty {}\n')
        (fixture/'Sources/Example').mkdir()
        (fixture/'Sources/Example/main.swift').write_text('import Core\nprint(CommandLine.arguments.contains("--build") ? AelabVersion.build : AelabVersion.display)\n')
        (fixture/'Package.swift').write_text('''// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "VersionFixture", targets: [
    .plugin(name: "BuildVersion", capability: .buildTool()),
    .target(name: "Core", plugins: [.plugin(name: "BuildVersion")]),
    .executableTarget(name: "Example", dependencies: ["Core"])
])
''')
        (fixture/'VERSION').write_text('1.2.3\n')
        (fixture/'.gitignore').write_text('.build/\n.swiftpm/\n.DS_Store\n__pycache__/\nBUILD\nsource-archive/\n')
        def build(package, value, identity, error=None):
            result = subprocess.run(['swift', 'build', '--package-path', str(package), '--product', 'Example'], capture_output=True, text=True, timeout=120)
            assert (result.returncode == 0) == (error is None), result.stdout+result.stderr
            if error:
                assert error in result.stdout+result.stderr
            else:
                command = str(package/'.build/debug/Example')
                assert subprocess.check_output([command], text=True, timeout=5).strip() == f'{value} ({identity[:7]})'
                assert subprocess.check_output([command, '--build'], text=True, timeout=5).strip() == identity
        build(fixture, '1.2.3', 'unknown')
        timestamp = (fixture/'.build/debug/Example').stat().st_mtime_ns
        build(fixture, '1.2.3', 'unknown')
        assert (fixture/'.build/debug/Example').stat().st_mtime_ns == timestamp, 'Unchanged metadata must not relink the executable'
        archive_hash = '0123456789abcdef0123456789abcdef01234567'
        (fixture/'BUILD').write_text(archive_hash+'\n')
        build(fixture, '1.2.3', archive_hash)
        (fixture/'BUILD').write_text('invalid\n')
        build(fixture, '', '', error='BUILD must contain a full Git commit hash')
        (fixture/'BUILD').write_text(archive_hash+'\n')
        git(fixture, 'init', '--template=')
        git(fixture, 'add', 'VERSION', 'Package.swift', 'Plugins', 'Scripts', 'Sources', '.gitignore')
        git(fixture, 'commit', '-m', 'Initial fixture')
        first = git(fixture, 'rev-parse', 'HEAD')
        build(fixture, '1.2.3', first)
        # Dirty working tree changes embed a deterministic content hash in debug builds only,
        # without relinking when unchanged and without affecting release builds.
        (fixture/'Sources/Core/Empty.swift').write_text('public enum Empty { public static let marker = 1 }\n')
        assert subprocess.check_output(['sh', str(fixture/'Scripts/build-metadata.sh'), '--build'], text=True, timeout=10).strip() == first
        assert subprocess.check_output(['sh', str(fixture/'Scripts/build-metadata.sh'), '--version'], text=True, timeout=10).strip() == f'1.2.3 ({first[:7]})'
        subprocess.run(['swift', 'build', '--package-path', str(fixture), '--product', 'Example'], check=True, capture_output=True, text=True, timeout=120)
        dirty_one = subprocess.check_output([str(fixture/'.build/debug/Example'), '--build'], text=True, timeout=5).strip()
        assert dirty_one.startswith(first+'-dirty.') and len(dirty_one) == len(first) + len('-dirty.') + 7, dirty_one
        assert subprocess.check_output([str(fixture/'.build/debug/Example')], text=True, timeout=5).strip() == f'1.2.3 ({first[:7]}{dirty_one[len(first):]})'
        dirty_timestamp = (fixture/'.build/debug/Example').stat().st_mtime_ns
        subprocess.run(['swift', 'build', '--package-path', str(fixture), '--product', 'Example'], check=True, capture_output=True, text=True, timeout=120)
        assert (fixture/'.build/debug/Example').stat().st_mtime_ns == dirty_timestamp, 'Unchanged dirty tree must not relink'
        subprocess.run(['swift', 'build', '-c', 'release', '--package-path', str(fixture), '--product', 'Example'], check=True, capture_output=True, text=True, timeout=120)
        assert subprocess.check_output([str(fixture/'.build/release/Example'), '--build'], text=True, timeout=5).strip() == first
        assert subprocess.check_output([str(fixture/'.build/release/Example')], text=True, timeout=5).strip() == f'1.2.3 ({first[:7]})'
        (fixture/'Sources/Core/Untracked.swift').write_text('public let untracked = true\n')
        subprocess.run(['swift', 'build', '--package-path', str(fixture), '--product', 'Example'], check=True, capture_output=True, text=True, timeout=120)
        dirty_two = subprocess.check_output([str(fixture/'.build/debug/Example'), '--build'], text=True, timeout=5).strip()
        assert dirty_two.startswith(first+'-dirty.') and dirty_two != dirty_one, (dirty_one, dirty_two)
        (fixture/'Sources/Core/Untracked.swift').unlink()
        git(fixture, 'checkout', '--', 'Sources/Core/Empty.swift')
        build(fixture, '1.2.3', first)
        git(fixture, 'commit', '--allow-empty', '-m', 'New build, same sources')
        second = git(fixture, 'rev-parse', 'HEAD'); assert second != first
        build(fixture, '1.2.3', second)
        git(fixture, 'checkout', '-b', 'another-branch')
        git(fixture, 'commit', '--allow-empty', '-m', 'Another branch build')
        build(fixture, '1.2.3', git(fixture, 'rev-parse', 'HEAD'))
        worktree = root/'worktree'
        git(fixture, 'worktree', 'add', '--detach', str(worktree), 'HEAD')
        git(worktree, 'commit', '--allow-empty', '-m', 'Worktree build')
        build(worktree, '1.2.3', git(worktree, 'rev-parse', 'HEAD'))
        archive = fixture/'source-archive'; archive.mkdir()
        for name in ['VERSION', 'Package.swift']: shutil.copy2(fixture/name, archive/name)
        for name in ['Plugins', 'Scripts', 'Sources']: shutil.copytree(fixture/name, archive/name)
        build(archive, '1.2.3', 'unknown')  # Never borrow an enclosing repository's HEAD.
        (archive/'BUILD').write_text(archive_hash+'\n')
        build(archive, '1.2.3', archive_hash)
        (fixture/'VERSION').write_text('1.3.0-beta.1+fixture\n')
        git(fixture, 'add', 'VERSION')
        git(fixture, 'commit', '-m', 'Update fixture version')
        build(fixture, '1.3.0-beta.1+fixture', git(fixture, 'rev-parse', 'HEAD'))
        for invalid in ['1.02.0', r'1.2.3\x2ddev']:
            (fixture/'VERSION').write_text(invalid+'\n')
            build(fixture, '', '', error='VERSION must contain a Semantic Version')
        print('PASS: embedded version/build output, relocated binaries, no runtime setup, incremental HEAD/branch/worktree changes, unchanged-build caching, archive BUILD/unknown handling and invalid metadata rejection')


if __name__ == '__main__': main()
