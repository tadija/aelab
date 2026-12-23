#!/usr/bin/env python3
"""Credential replacement and failed-renewal recovery on disposable loopback homes."""
import json
import os
from pathlib import Path
import socket
import ssl
import subprocess
import tempfile
import time

from fixtures import ROOT, Wire, free_port, stop_process

BINARY = ROOT / '.build/debug/aelab'


def main():
    with tempfile.TemporaryDirectory(prefix='aelab-renew-') as folder:
        root = Path(folder)
        home, candidate, backup = (root / name for name in ('daemon', 'candidate', 'backup'))
        endpoint = f'https://localhost:{free_port()}'
        env = dict(os.environ, HOME=str(root))

        def initialize(target, url=endpoint):
            return subprocess.run([str(BINARY), '__run-daemon', '--home', str(target), 'init', '--endpoint', url, '--bind', '127.0.0.1'], env=env, capture_output=True, timeout=45)

        def start(target):
            process = subprocess.Popen([str(BINARY), '__run-daemon', '--home', str(target)], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                for _ in range(100):
                    if process.poll() is not None:
                        raise AssertionError('daemon exited during startup')
                    try:
                        with socket.create_connection(('127.0.0.1', int(endpoint.rsplit(':', 1)[1])), timeout=.2):
                            return process
                    except OSError:
                        time.sleep(.05)
                raise AssertionError('daemon startup timeout')
            except BaseException:
                stop_process(process)
                raise

        assert initialize(home).returncode == 0
        original = json.loads((home / 'pairing.json').read_text())
        process = start(home)
        try:
            wire = Wire(original); assert wire.accepted; wire.close()
            # A failed preparation leaves the active credentials and home intact.
            assert initialize(candidate, 'http://invalid').returncode != 0
            assert not candidate.exists()
            wire = Wire(original); assert wire.accepted; wire.close()
            assert initialize(candidate).returncode == 0
        finally:
            stop_process(process)
        replacement = json.loads((candidate / 'pairing.json').read_text())
        assert original['certificate'] != replacement['certificate']
        assert original['token'] != replacement['token']
        home.rename(backup); candidate.rename(home)
        process = start(home)
        try:
            wire = Wire(replacement); assert wire.accepted; wire.close()
            # Even with the NEW trusted certificate, the revoked token fails.
            wire = Wire(replacement, token=original['token']); assert not wire.accepted; wire.close()
            try:
                wire = Wire(original)
            except ssl.SSLCertVerificationError:
                pass
            else:
                wire.close(); raise AssertionError('old certificate accepted')
        finally:
            stop_process(process)
        # Serve an actually expired, trusted certificate. Both Python's TLS client
        # and the application client must reject it without changing the OS clock.
        request = root / 'expired.csr'
        expired = root / 'expired.pem'
        database = root / 'index'; database.write_text('')
        serial = root / 'serial'; serial.write_text('01\n')
        issued = root / 'issued'; issued.mkdir()
        ca_config = root / 'ca.cnf'
        ca_config.write_text(f"""[ca]
default_ca = local
[local]
database = {database}
serial = {serial}
new_certs_dir = {issued}
default_md = sha256
policy = policy
x509_extensions = server
[policy]
commonName = supplied
[server]
subjectAltName = DNS:localhost
basicConstraints = critical,CA:TRUE
keyUsage = critical,digitalSignature,keyEncipherment,keyCertSign
extendedKeyUsage = serverAuth
""")
        subprocess.run(['/usr/bin/openssl', 'req', '-new', '-key', str(home / 'key.pem'), '-subj', '/CN=aelab-daemon', '-out', str(request)], check=True, capture_output=True, timeout=10)
        subprocess.run(['/usr/bin/openssl', 'ca', '-batch', '-selfsign', '-notext', '-config', str(ca_config), '-keyfile', str(home / 'key.pem'), '-cert', str(home / 'certificate.pem'), '-in', str(request), '-out', str(expired), '-startdate', '20200101000000Z', '-enddate', '20200102000000Z'], check=True, capture_output=True, timeout=10)
        expired_pairing = dict(replacement, certificate=expired.read_text())
        (home / 'certificate.pem').write_text(expired_pairing['certificate'])
        (home / 'pairing.json').write_text(json.dumps(expired_pairing))
        process = start(home)
        try:
            try:
                wire = Wire(expired_pairing)
            except ssl.SSLCertVerificationError as error:
                assert 'expired' in error.verify_message.lower(), error
            else:
                wire.close(); raise AssertionError('expired certificate accepted')
            central = root / 'central'
            subprocess.run([str(BINARY), '--home', str(central), 'init'], env=env, check=True, capture_output=True, timeout=15)
            refused = subprocess.run([str(BINARY), '--home', str(central), 'pair', 'Expired', '--file', str(home / 'pairing.json')], env=env, capture_output=True, timeout=15)
            assert refused.returncode != 0 and b'Daemon connection failed' in refused.stderr, refused.stderr
            assert expired_pairing['token'].encode() not in refused.stderr
        finally:
            stop_process(process)
        # A valid certificate with the same key, subject and extensions must work:
        # this isolates expiry from certificate-purpose or trust-anchor failures.
        control = root / 'valid-control.pem'
        subprocess.run(['/usr/bin/openssl', 'x509', '-req', '-sha256', '-in', str(request), '-signkey', str(home / 'key.pem'), '-days', '365', '-extfile', str(ca_config), '-extensions', 'server', '-out', str(control)], check=True, capture_output=True, timeout=10)
        control_pairing = dict(replacement, certificate=control.read_text())
        (home / 'certificate.pem').write_text(control_pairing['certificate'])
        (home / 'pairing.json').write_text(json.dumps(control_pairing))
        process = start(home)
        try:
            wire = Wire(control_pairing); assert wire.accepted; wire.close()
            accepted = subprocess.run([str(BINARY), '--home', str(central), 'pair', 'Expiry Control', '--file', str(home / 'pairing.json')], env=env, capture_output=True, timeout=15)
            assert accepted.returncode == 0, accepted.stderr
        finally:
            stop_process(process)
        before = json.loads((central / 'config/aelab.json').read_text())
        previous_host = next(host for host in before['hosts'] if host['name'] == 'Expiry Control')
        previous_host['projects'] = [dict(name='Keep this project', dir=str(root))]
        (central / 'config/aelab.json').write_text(json.dumps(before))
        # Re-pair the existing host by ID, retaining its display name and settings.
        (home / 'certificate.pem').write_text(replacement['certificate'])
        (home / 'pairing.json').write_text(json.dumps(replacement))
        process = start(home)
        try:
            wire = Wire(replacement); assert wire.accepted; wire.close()
            subprocess.run([str(BINARY), '--home', str(central), 'pair', 'expiry-control', '--file', str(home / 'pairing.json')], env=env, check=True, capture_output=True, timeout=15)
        finally:
            stop_process(process)
        after = json.loads((central / 'config/aelab.json').read_text())
        assert len(after['hosts']) == len(before['hosts'])
        recovered_host = next(host for host in after['hosts'] if host['name'] == 'Expiry Control')
        assert recovered_host['daemon'] != previous_host['daemon']
        assert {key: value for key, value in recovered_host.items() if key != 'daemon'} == {key: value for key, value in previous_host.items() if key != 'daemon'}
        # Failed activation must exit without consuming or modifying the backup.
        (home / 'key.pem').write_text('invalid replacement key')
        failed = subprocess.run([str(BINARY), '__run-daemon', '--home', str(home)], env=env, capture_output=True, timeout=10)
        assert failed.returncode != 0
        assert json.loads((backup / 'pairing.json').read_text()) == original
        # Restore the saved directory while stopped.
        home.rename(candidate); backup.rename(home)
        process = start(home)
        try:
            wire = Wire(original); assert wire.accepted; wire.close()
        finally:
            stop_process(process)
        print('PASS: staged renewal, failed preparation, new credentials, old certificate/token rejection, expired-certificate rejection by Python/Swift clients, recovery and stopped rollback')


if __name__ == '__main__':
    main()
