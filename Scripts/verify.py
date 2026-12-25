#!/usr/bin/env python3
"""One verification entrypoint. No system service changes; fixtures own their cleanup."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]


def plan(tier):
    fast = [
        ['swift', 'test'],
        ['npm', 'run', 'check', '--prefix', 'Frontend'],
        ['npm', 'test', '--prefix', 'Frontend'],
        [sys.executable, 'Scripts/generate-api.py', '--check'],
        [sys.executable, '-m', 'unittest', 'discover', '-s', 'Scripts/tests', '-p', 'test_*.py'],
        ['git', 'diff', '--check'],
    ]
    runtime = [
        ['swift', 'build'], ['npm', 'run', 'build', '--prefix', 'Frontend'],
        *[[sys.executable, f'Scripts/tests/{name}.py'] for name in ['smoke', 'base-path-smoke', 'daemon-lifecycle-smoke']],
        [sys.executable, 'Scripts/tests/base-path-smoke.py', '--yolo-fixture'],
    ]
    transports = runtime + [
        *[[sys.executable, f'Scripts/tests/{name}.py'] for name in ['ssh-fixture-smoke', 'daemon-smoke', 'terminal-files-smoke', 'tmux-pins-smoke']],
        [sys.executable, 'Scripts/tests/ssh-fixture-smoke.py', '--daemon-fixture'],
    ]
    return {'fast': fast, 'runtime': runtime, 'transports': transports, 'all': fast + transports}[tier]


def preflight(tier):
    missing = [name for name in ['swift', 'node', 'npm', 'git'] if not shutil.which(name)]
    if not (ROOT / 'Frontend/node_modules').is_dir():
        missing.append('frontend dependencies (run npm ci --prefix Frontend)')
    if tier != 'fast':
        for name in ['tmux', 'ssh', 'ssh-keygen']:
            if not shutil.which(name): missing.append(name)
        if not Path('/usr/bin/openssl').is_file(): missing.append('/usr/bin/openssl')
        if tier in ['transports', 'all'] and not (shutil.which('sshd') or Path('/usr/sbin/sshd').is_file()):
            missing.append('OpenSSH server (sshd)')
        browser = os.environ.get('AELAB_TEST_BROWSER')
        if not browser and Path('/Applications/Brave Browser.app/Contents/MacOS/Brave Browser').is_file():
            browser = '/Applications/Brave Browser.app/Contents/MacOS/Brave Browser'
        if not browser and shutil.which('node') and (ROOT / 'Frontend/node_modules').is_dir():
            result = subprocess.run(['node', '--input-type=module', '-e', "import {chromium} from './Frontend/node_modules/playwright/index.mjs'; console.log(chromium.executablePath())"], cwd=ROOT, capture_output=True, text=True)
            browser = result.stdout.strip() if result.returncode == 0 else None
        if not browser or not Path(browser).is_file():
            missing.append('Chromium (cd Frontend && npx playwright install chromium, or set AELAB_TEST_BROWSER)')
    if missing:
        raise RuntimeError('Missing prerequisites: ' + ', '.join(missing))
    # Report explicit supported toolchain requirements before starting long suites.
    swift = subprocess.check_output(['swift', '--version'], text=True).splitlines()[0]
    node = subprocess.check_output(['node', '--version'], text=True).strip()
    print(f'{swift}\nNode {node}; required Swift >=6.4, Node >=26', flush=True)
    import re
    match = re.search(r'Swift version (\d+)\.(\d+)', swift)
    if not match or tuple(map(int, match.groups())) < (6, 4) or int(node.lstrip('v').split('.')[0]) < 26:
        raise RuntimeError('Unsupported toolchain: install Swift >=6.4 and Node >=26')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('tier', choices=['fast', 'runtime', 'transports', 'all'], nargs='?', default='fast')
    args = parser.parse_args()
    preflight(args.tier)
    directory = ROOT / '.verification' / args.tier
    directory.mkdir(parents=True, exist_ok=True)
    results = []
    (directory / 'results.json').write_text('[]\n')
    try:
        for index, command in enumerate(plan(args.tier)):
            env = dict(os.environ)
            if command[-1] == '--daemon-fixture':
                command = command[:-1]; env['AELAB_TEST_DAEMON'] = '1'
            elif command[-1] == '--yolo-fixture':
                command = command[:-1]; env['AELAB_TEST_BROWSER_SCRIPT'] = 'yolo-browser-smoke.mjs'
            print('+ ' + ' '.join(command), flush=True)
            started = time.monotonic()
            with (directory / f'{index:02d}.log').open('w') as log:
                process = subprocess.run(command, cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT)
            results.append(dict(command=command, status=process.returncode, seconds=round(time.monotonic() - started, 2)))
            (directory / 'results.json').write_text(json.dumps(results, indent=2) + '\n')
            if process.returncode:
                print((directory / f'{index:02d}.log').read_text(), file=sys.stderr)
                return process.returncode
        print(f'PASS: {args.tier}; results in {directory}')
        return 0
    finally:
        (directory / 'results.json').write_text(json.dumps(results, indent=2) + '\n')


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print(f'Verification could not complete: {error}', file=sys.stderr)
        sys.exit(2)
