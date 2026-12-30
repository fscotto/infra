#!/usr/bin/env python3
"""Copy the Thunderbird profile of the native package into the Flatpak.

Run it once per host, as the desktop user, with Thunderbird closed. The original
profile is never changed. Without --apply it only reports what it would do.
"""

import argparse
from datetime import datetime
import importlib.util
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

MODULE = (Path(__file__).resolve().parents[1]
          / 'ansible/roles/profile_desktop_gnome/files/thunderbird_profile.py')
spec = importlib.util.spec_from_file_location('thunderbird_profile', MODULE)
profiles = importlib.util.module_from_spec(spec)
spec.loader.exec_module(profiles)

LOCKS = {'lock', '.parentlock', 'parent.lock'}


def running():
    return subprocess.run(['pgrep', '-u', str(os.getuid()), '-x', 'thunderbird'],
                          stdout=subprocess.DEVNULL, check=False).returncode == 0


def tree_size(path):
    return sum(f.lstat().st_size for f in path.rglob('*') if not f.is_dir())


def relocate(text, old, new):
    """Replace the old profile path, but not longer paths that start with it."""
    return re.sub(re.escape(str(old)) + r'(?=[/"])', lambda _: str(new), text)


def outside_paths(prefs, profile, home):
    """Preferences that name a file which the sandbox cannot read."""
    visible = [profile, home / 'Downloads']
    return {key: value for key, value in prefs.items()
            if isinstance(value, str) and value.startswith(str(home) + '/')
            and not any(Path(value).is_relative_to(p) for p in visible)}


def adapt(copy, source, target):
    for name in ('prefs.js', 'user.js'):
        path = copy / name
        if path.exists():
            path.write_text(relocate(path.read_text(), source, target))
    # Without these two keys Thunderbird lets another installation adopt the
    # profile. Keep the rest: it records the version that last used the data.
    path = copy / 'compatibility.ini'
    lines = path.read_text().splitlines() if path.exists() else ['[Compatibility]']
    path.write_text('\n'.join(
        line for line in lines
        if not line.startswith(('LastPlatformDir=', 'LastAppDir='))) + '\n')


def write_registry(root, name, content):
    path = root / name
    if not content or (path.exists() and path.read_text() == content):
        return
    if path.exists():
        shutil.copy2(path, root / f'{name}.{datetime.now():%Y%m%d%H%M%S}.bak')
    path.write_text(content)
    path.chmod(0o600)


def migrate(home, apply):
    home = Path(home).resolve()
    root = home / profiles.FLATPAK_ROOT
    if profiles.find_account([root]):
        print('The Flatpak already has a configured account. Nothing to do.')
        return 0
    source = profiles.find_native_account(home)
    if source is None:
        print('No configured Thunderbird profile found. Nothing to do.')
        return 0
    target = root / source.name
    number = 0
    while target.exists():
        number += 1
        target = root / f'{source.name}-{number}'

    size = tree_size(source)
    print(f'From: {source}\nTo:   {target}\nSize: {size / 1e6:.0f} MB')
    outside = outside_paths(profiles.preferences(source / 'prefs.js'), source, home)
    for key, value in sorted(outside.items()):
        print(f'Warning: the Flatpak cannot read {value} ({key})')
    if not apply:
        print('Dry run: add --apply to copy the profile.')
        return 0

    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    if shutil.disk_usage(root).free < size * 1.1:
        print('Error: not enough free space for the copy', file=sys.stderr)
        return 1
    # Copy under a temporary name, so an interrupted run leaves no usable profile.
    partial = root / f'.migration-{os.getpid()}'
    try:
        shutil.copytree(source, partial, symlinks=True,
                        ignore=lambda folder, names: LOCKS & set(names)
                        if Path(folder) == source else set())
        adapt(partial, source, target)
        partial.rename(target)
    except BaseException:
        shutil.rmtree(partial, ignore_errors=True)
        raise
    result = profiles.plan(home, target.name, target.name)
    write_registry(root, 'profiles.ini', result['profiles_ini'])
    write_registry(root, 'installs.ini', result['installs_ini'])
    print('Done. Start it with: flatpak run org.mozilla.thunderbird\n'
          f'The original profile is still in {source}.')
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--apply', action='store_true', help='copy the profile')
    arguments = parser.parse_args()
    if os.getuid() == 0:
        sys.exit('Error: run it as your user, not as root')
    if arguments.apply and running():
        sys.exit('Error: close Thunderbird first')
    sys.exit(migrate(Path.home(), arguments.apply))


if __name__ == '__main__':
    main()
