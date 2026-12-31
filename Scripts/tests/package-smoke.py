#!/usr/bin/env python3
"""Verify an extracted release without a checkout, build tools or production state."""
import json
import os
from pathlib import Path
import pty
import re
import secrets
import select
import signal
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request


def main():
    package = Path(sys.argv[1]).resolve()
    executable = package/'bin/aelab'
    version = (package/'VERSION').read_text().strip()
    build = (package/'BUILD').read_text().strip()
    template = json.loads((package/'config/aelab.example.json').read_text())
    with tempfile.TemporaryDirectory(prefix='aelab-package-') as temporary:
        work = Path(temporary)
        home = work/'runtime'
        command = work/'commands/aelab'
        command.parent.mkdir()
        command.symlink_to(executable)
        env = {key: value for key, value in os.environ.items()
               if not key.startswith(('AELAB_', 'DYLD_', 'LD_'))}
        env.update(HOME=str(work), XDG_CONFIG_HOME=str(work/'config'),
                   XDG_DATA_HOME=str(work/'data'), PATH='/usr/bin:/bin:/usr/sbin:/sbin')
        def run(*args):
            return subprocess.check_output([str(command), *args], cwd=work, env=env, text=True, timeout=15).strip()
        assert re.fullmatch(r'[0-9a-f]{40}|[0-9a-f]{64}', build), f'expected clean Git commit hash in BUILD, got {build!r}'
        actual_version = run('--version')
        expected_version = f'{version} ({build[:7]})'
        assert actual_version == expected_version, f'version mismatch: got {actual_version!r}, expected {expected_version!r} (BUILD={build!r})'
        actual_build = run('--build')
        assert actual_build == build, f'build mismatch: got {actual_build!r}, expected {build!r}'
        assert 'Usage: aelab' in run('--help')
        assert not home.exists()
        password = secrets.token_urlsafe(24)
        preserved = None
        for attempt in range(2):
            with socket.socket() as sock:
                sock.bind(('127.0.0.1', 0))
                port = sock.getsockname()[1]
            origin = f'http://localhost:{port}'
            master, slave = pty.openpty()
            process = subprocess.Popen([str(command), 'server', '--home', str(home), '--port', str(port)],
                                       cwd=work, env=env, stdin=slave, stdout=slave, stderr=slave, start_new_session=True)
            os.close(slave)
            output = b''
            prompted = repeated = ready = False
            try:
                deadline = time.monotonic() + 30
                while time.monotonic() < deadline:
                    if select.select([master], [], [], .05)[0]:
                        try:
                            output += os.read(master, 65536)
                        except OSError:
                            break
                    if not prompted and b'Administrator password' in output:
                        assert attempt == 0, 'Existing credentials must not prompt again'
                        os.write(master, (password+'\n').encode())
                        prompted = True
                    if prompted and not repeated and b'Repeat the password' in output:
                        os.write(master, (password+'\n').encode())
                        repeated = True
                    if process.poll() is not None:
                        break
                    try:
                        with urllib.request.urlopen(origin+'/health', timeout=.2) as response:
                            ready = response.status == 200
                    except (OSError, urllib.error.URLError):
                        continue
                    if ready:
                        break
                assert ready, output.decode(errors='replace')
                assert prompted == (attempt == 0)
                with urllib.request.urlopen(origin+'/', timeout=3) as response:
                    html = response.read().decode()
                assets = re.findall(r'(?:src|href)="((?:\./|/)assets/[^\"]+)"', html)
                assert assets, 'Dashboard must reference built assets'
                for asset in assets:
                    with urllib.request.urlopen(urllib.parse.urljoin(origin+'/', asset), timeout=3) as response:
                        assert response.status == 200 and response.read()
                request = urllib.request.Request(origin+'/api/auth/session',
                    data=json.dumps({'password': password}).encode(),
                    headers={'Origin': origin, 'Content-Type': 'application/json'})
                with urllib.request.urlopen(request, timeout=5) as response:
                    assert response.status == 200
                current = ((home/'config/aelab.json').read_bytes(), (home/'state/admin.json').read_bytes())
                config = json.loads(current[0])
                assert config['ttyButtons'] == template['ttyButtons']
                assert config['hosts'][0]['transport'] == 'local'
                if preserved is not None:
                    assert current == preserved, 'Restart must preserve configuration and credentials'
                preserved = current
            finally:
                if process.poll() is None:
                    process.send_signal(signal.SIGINT)
                    try:
                        process.wait(timeout=8)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()
                        raise AssertionError('Foreground server failed to stop')
                os.close(master)
            assert process.returncode in (0, -signal.SIGINT), process.returncode
        print('PASS: packaged identity, first-run setup, dashboard/assets, login, restart preservation and Ctrl+C without checkout/build tools')


if __name__ == '__main__':
    main()
