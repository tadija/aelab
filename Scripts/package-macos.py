#!/usr/bin/env python3
"""Bundle Swift compatibility libraries and reject build-machine linkage."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess


def output(*args):
    return subprocess.check_output(args, text=True)


DYLIB_LOAD_COMMANDS = {
    'LC_LOAD_DYLIB', 'LC_LOAD_WEAK_DYLIB', 'LC_REEXPORT_DYLIB',
    'LC_LAZY_LOAD_DYLIB', 'LC_LOAD_UPWARD_DYLIB',
}


def load_commands(image):
    command = None
    for line in output('otool', '-arch', 'all', '-l', str(image)).splitlines():
        line = line.strip()
        if line.startswith('cmd '):
            command = line.split()[1]
        elif command == 'LC_RPATH' and line.startswith('path '):
            yield command, line[5:].rsplit(' (offset ', 1)[0]
        elif command in DYLIB_LOAD_COMMANDS | {'LC_ID_DYLIB'} and line.startswith('name '):
            yield command, line[5:].rsplit(' (offset ', 1)[0]


def dependencies(image):
    # otool -L includes a dylib's own ID and a header for every architecture.
    # Only load commands represent dependencies, including those in non-host slices.
    listing = output('otool', '-arch', 'all', '-L', str(image))
    links = dict.fromkeys(name for command, name in load_commands(image) if command in DYLIB_LOAD_COMMANDS)
    return listing, list(links)


def rpaths(image):
    return list(dict.fromkeys(name for command, name in load_commands(image) if command == 'LC_RPATH'))


def images(executable):
    return [executable, *sorted(executable.parent.glob('libswiftCompatibility*.dylib'))]


def prepare(executable):
    info = json.loads(output('swiftc', '-print-target-info'))
    # Match the compiler that built the executable, including Swiftly toolchains.
    tool = Path(info['paths']['runtimeResourcePath']).parents[1]/'bin/swift-stdlib-tool'
    libraries = output(str(tool), '--print', '--platform', 'macosx', '--scan-executable', str(executable))
    for line in libraries.splitlines():
        library = Path(line)
        if not library.name.startswith('libswiftCompatibility') or library.suffix != '.dylib':
            raise RuntimeError(f'Unexpected non-system Swift runtime dependency: {library}')
        shutil.copy2(library, executable.parent/library.name)
    for image in images(executable):
        if image != executable:
            subprocess.run(['install_name_tool', '-id', '@rpath/'+image.name, str(image)], check=True)
        _, links = dependencies(image)
        for link in links:
            if link.startswith('@rpath/') and (image.parent/Path(link).name).is_file():
                subprocess.run(['install_name_tool', '-change', link, '@loader_path/'+Path(link).name, str(image)], check=True)
        for path in rpaths(image):
            if path != '/usr/lib/swift' and not path.startswith('@'):
                subprocess.run(['install_name_tool', '-delete_rpath', path, str(image)], check=True)
        subprocess.run(['codesign', '--force', '--sign', '-', str(image)], check=True)


def verify(executable):
    for image in images(executable):
        if image != executable:
            identities = {name for command, name in load_commands(image) if command == 'LC_ID_DYLIB'}
            if identities != {'@rpath/'+image.name}:
                raise RuntimeError(f'{image.name}: unsupported library install names {identities}')
        listing, links = dependencies(image)
        for link in links:
            if link.startswith(('/System/Library/', '/usr/lib/')):
                continue
            if link.startswith('@loader_path/libswiftCompatibility') and (image.parent/Path(link).name).is_file():
                continue
            raise RuntimeError(f'{image.name}: unsupported dependency {link}')
        for path in rpaths(image):
            if path not in ('/usr/lib/swift', '@loader_path', '@executable_path'):
                raise RuntimeError(f'{image.name}: unsupported runtime search path {path}')
        subprocess.run(['codesign', '--verify', '--strict', str(image)], check=True)
        print(listing, end='')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='Validate an extracted package without modifying it')
    parser.add_argument('executable', type=Path)
    args = parser.parse_args()
    executable = args.executable.resolve()
    if not args.check:
        prepare(executable)
    verify(executable)


if __name__ == '__main__':
    main()
