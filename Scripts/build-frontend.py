#!/usr/bin/env python3
"""Reuse matching frontend dependencies and verified build output; --clean rebuilds both.

Without npm, use the finished dashboard of the matching release instead.
"""
import argparse
import hashlib
import fcntl
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tarfile
import tempfile
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
FRONTEND = ROOT/'Frontend'
CACHE = FRONTEND/'node_modules/.cache/aelab'
RELEASES = 'https://github.com/tadija/aelab/releases/download'
MAXIMUM_DOWNLOAD = 20 * 1024 * 1024


def fingerprint(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, ensure_ascii=True).encode()).hexdigest()


def tree_digest(root, excluded=()):
    digest = hashlib.sha256()
    seen = set()
    for directory, folders, files in os.walk(root, followlinks=True):
        digest.update(str(Path(directory).relative_to(root)).encode()+b'\0')
        real = os.path.realpath(directory)
        if real in seen:
            folders[:] = []; continue
        seen.add(real)
        folders[:] = sorted(name for name in folders if name not in excluded)
        for name in sorted(files):
            if name in excluded or name == '.DS_Store': continue
            path = Path(directory)/name
            digest.update(str(path.relative_to(root)).encode()+b'\0')
            with path.open('rb') as source:
                while chunk := source.read(1024 * 1024): digest.update(chunk)
            digest.update(b'\0')
    return digest.hexdigest()


def read_stamp(path):
    try: return json.loads(path.read_text())
    except (OSError, ValueError): return None


def write_stamp(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False) as file:
        temporary = Path(file.name)
        json.dump(value, file, sort_keys=True)
    try: temporary.replace(path)
    finally: temporary.unlink(missing_ok=True)


def tool_version(tool):
    return subprocess.check_output([tool, '--version'], cwd=ROOT, text=True).strip()


def run(*arguments):
    subprocess.run(arguments, cwd=ROOT, check=True)


def changed_since(version):
    """Whether the dashboard sources differ from a release; None when that cannot be determined."""
    def git(*arguments):
        return subprocess.run(['git', *arguments], cwd=ROOT, text=True, capture_output=True)
    if git('rev-parse', '--verify', '--quiet', f'refs/tags/{version}').returncode: return None
    difference = git('diff', '--quiet', f'refs/tags/{version}', '--', 'Frontend', ':(exclude)Frontend/*.test.ts').returncode
    untracked = git('ls-files', '--others', '--exclude-standard', '--', 'Frontend')
    if difference not in [0, 1] or untracked.returncode: return None
    return difference == 1 or bool(untracked.stdout.strip())


def download(url):
    with urllib.request.urlopen(url, timeout=30) as response:
        data = response.read(MAXIMUM_DOWNLOAD + 1)
    if len(data) > MAXIMUM_DOWNLOAD: raise SystemExit(f'Unexpectedly large download: {url}')
    return data


def use_released_dashboard(clean, check):
    """An older dashboard may not match this server, so accept only one built from the same sources."""
    version = (ROOT/'VERSION').read_text().strip()
    install_npm = 'Install Node 26+ with npm to build the dashboard'
    changed = changed_since(version)
    if changed is None: raise SystemExit(f'npm is missing, and these sources cannot be compared with release {version} (its Git tag is not available). {install_npm}, or run: git fetch --tags')
    if changed: raise SystemExit(f'npm is missing, and the dashboard has changed since release {version}. {install_npm}, or build the release itself: git checkout {version}')
    if check: return
    stamp, assets = ROOT/'.swiftpm/aelab-dashboard.json', FRONTEND/'dist'
    previous = read_stamp(stamp)
    if not clean and isinstance(previous, dict) and previous.get('version') == version and (assets/'index.html').is_file() and previous.get('output') == tree_digest(assets):
        print(f'npm is missing; reusing the dashboard of release {version}.', flush=True)
        return
    name = f'aelab-{version}-dashboard.tar.gz'
    url = f"{os.environ.get('AELAB_RELEASES_URL', RELEASES)}/{version}/{name}"
    print(f'npm is missing; downloading the dashboard of release {version}.', flush=True)
    try: archive, checksum = download(url), download(url+'.sha256').decode().split()[0]
    except (OSError, urllib.error.URLError, IndexError, UnicodeDecodeError) as error: raise SystemExit(f'Cannot download {url}: {error}. {install_npm}')
    if hashlib.sha256(archive).hexdigest() != checksum: raise SystemExit(f'Checksum mismatch for {url}')
    stamp.unlink(missing_ok=True)
    with tempfile.TemporaryDirectory(dir=FRONTEND, prefix='.dashboard-') as folder:
        file = Path(folder)/name; file.write_bytes(archive)
        with tarfile.open(file) as source: source.extractall(folder, filter='data')
        fresh = Path(folder)/'public'
        if not (fresh/'index.html').is_file(): raise SystemExit(f'No dashboard in {url}')
        if assets.exists(): shutil.rmtree(assets)
        fresh.rename(assets)
    write_stamp(stamp, dict(version=version, output=tree_digest(assets)))


def build():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--configuration', choices=['debug', 'release'], default='release')
    parser.add_argument('--clean', action='store_true')
    parser.add_argument('--check', action='store_true', help='only report whether the dashboard can be built or downloaded')
    args = parser.parse_args()
    if not shutil.which('npm') or not shutil.which('node'):
        use_released_dashboard(args.clean, args.check)
        return
    if args.check: return
    configs = [ROOT/'.npmrc', FRONTEND/'.npmrc', Path(os.environ.get('npm_config_userconfig') or os.environ.get('NPM_CONFIG_USERCONFIG') or Path.home()/'.npmrc')]
    dependency_key = fingerprint(dict(
        package=(FRONTEND/'package.json').read_text(), lock=(FRONTEND/'package-lock.json').read_text(),
        node=tool_version('node'), npm=tool_version('npm'), platform=platform.system(), architecture=platform.machine(),
        npmrc=[path.read_text() if path.is_file() else None for path in configs],
        environment={key: value for key, value in os.environ.items() if key.lower().startswith('npm_config_') or key in ['NODE_ENV', 'NODE_OPTIONS']}
    ))
    dependency_stamp = CACHE/'dependencies.json'
    tools = [FRONTEND/'node_modules/.bin'/name for name in ['vite', 'svelte-check', 'tsc']]
    install = args.clean or read_stamp(dependency_stamp) != dependency_key or not all(path.is_file() and os.access(path, os.X_OK) for path in tools)
    if install:
        dependency_stamp.unlink(missing_ok=True)
        run('npm', 'ci', '--include=dev', '--prefix', 'Frontend')
        if not all(path.is_file() and os.access(path, os.X_OK) for path in tools): raise SystemExit('Frontend dependency installation is incomplete')
        write_stamp(dependency_stamp, dependency_key)
    else: print('Frontend dependencies unchanged; reusing node_modules.', flush=True)
    build_key = fingerprint(dict(
        dependencies=dependency_key, configuration=args.configuration, root=str(ROOT),
        sources=tree_digest(FRONTEND, excluded=['node_modules', 'dist', '.git', '.svelte-kit']),
        environment={key: value for key, value in os.environ.items() if key.startswith('VITE_') or key in ['NODE_ENV', 'NODE_OPTIONS']},
        helper=Path(__file__).read_text()
    ))
    build_stamp = CACHE/'frontend.json'
    previous = read_stamp(build_stamp)
    assets = FRONTEND/'dist'
    if not install and isinstance(previous, dict) and previous.get('inputs') == build_key and (assets/'index.html').is_file() and previous.get('output') == tree_digest(assets):
        print('Frontend sources unchanged; reusing dist.', flush=True)
        return
    build_stamp.unlink(missing_ok=True)
    arguments = ['npm', 'run', 'build', '--prefix', 'Frontend']
    if args.configuration == 'debug': arguments += ['--', '--mode', 'development', '--sourcemap']
    run(*arguments)
    if not (assets/'index.html').is_file(): raise SystemExit('Frontend build did not produce index.html')
    write_stamp(build_stamp, dict(inputs=build_key, output=tree_digest(assets)))


def main():
    lock_path = ROOT/'.swiftpm/aelab-frontend.lock'
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    with lock_path.open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        build()


if __name__ == '__main__':
    try: main()
    except subprocess.CalledProcessError as error: raise SystemExit(error.returncode if error.returncode >= 0 else 128 - error.returncode)
    except OSError as error: raise SystemExit('Frontend build failed: ' + str(error))
