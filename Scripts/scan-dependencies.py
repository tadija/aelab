#!/usr/bin/env python3
"""Query OSV for every resolved Swift and npm dependency; fail closed on scan errors."""
import json
from pathlib import Path
import sys
import urllib.request
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]


def swift_name(location):
    # SwiftURL uses host/owner/repository, without scheme, credentials or .git.
    if location.startswith('git@'):
        location = location[4:].replace(':', '/', 1)
    elif '://' in location:
        url = urlsplit(location)
        location = (url.hostname or '') + url.path
    return location.rstrip('/').removesuffix('.git').lower()


def queries(root=ROOT):
    result = []
    for pin in json.loads((root / 'Package.resolved').read_text())['pins']:
        location = swift_name(pin['location'])
        version = pin['state'].get('version')
        if version:
            result.append(dict(package=dict(ecosystem='SwiftURL', name=location), version=version))
        else:
            result.append(dict(commit=pin['state']['revision']))
    lock = json.loads((root / 'Frontend/package-lock.json').read_text())
    for path, package in lock['packages'].items():
        if not path or package.get('link'):
            continue
        name = package.get('name') or path.rsplit('node_modules/', 1)[-1]
        result.append(dict(package=dict(ecosystem='npm', name=name), version=package['version']))
    return list({json.dumps(query, sort_keys=True): query for query in result}.values())


def scan(root=ROOT):
    dependencies = queries(root)
    findings = []
    for offset in range(0, len(dependencies), 100):
        batch = dependencies[offset:offset + 100]
        request = urllib.request.Request('https://api.osv.dev/v1/querybatch', data=json.dumps(dict(queries=batch)).encode(), headers={'Content-Type': 'application/json'})
        with urllib.request.urlopen(request, timeout=60) as response:
            results = json.load(response)['results']
        if len(results) != len(batch):
            raise ValueError('OSV returned incomplete scan results')
        for query, result in zip(batch, results):
            if 'error' in result or result.get('next_page_token'):
                raise ValueError('OSV returned incomplete dependency results')
            for vulnerability in result.get('vulns', []):
                findings.append(dict(dependency=query, advisory=vulnerability['id']))
    print(json.dumps(dict(dependencies=len(dependencies), findings=findings), indent=2))
    return 1 if findings else 0


if __name__ == '__main__':
    try:
        sys.exit(scan())
    except (OSError, ValueError, KeyError) as error:
        print(f'Dependency scan incomplete: {error}', file=sys.stderr)
        sys.exit(2)
