#!/usr/bin/env python3
"""Read-only discovery and registry plan; never read stored login credentials."""

import configparser
import io
import json
from pathlib import Path
import re
import sys


def read_ini(path):
    result = configparser.RawConfigParser()
    result.optionxform = str
    if path.exists():
        with path.open() as source:
            result.read_file(source)
    return result


def preferences(path):
    if not path.exists():
        return {}
    result = {}
    for key, value in re.findall(
        r'^\s*user_pref\("([^"\n]+)",\s*(.*?)\);',
        path.read_text(), re.MULTILINE,
    ):
        try:
            result[key] = json.loads(value)
        except ValueError:
            continue
    return result


def has_account(path):
    # user.js alone is only a bootstrap, not an account used by Thunderbird.
    prefs = preferences(path / 'prefs.js')
    for account in str(prefs.get('mail.accountmanager.accounts', '')).split(','):
        server = prefs.get('mail.account.' + account.strip() + '.server')
        prefix = 'mail.server.' + str(server) + '.'
        if (prefs.get(prefix + 'type') in ('imap', 'pop3', 'nntp')
                and prefs.get(prefix + 'hostname')):
            return True
    return False


def profile_path(root, registry, section):
    value = registry.get(section, 'Path')
    return (root / value if registry.get(section, 'IsRelative', fallback='1') == '1'
            else Path(value)).resolve()


def render(registry):
    output = io.StringIO()
    registry.write(output, space_around_delimiters=False)
    return output.getvalue()


FLATPAK_ROOT = '.var/app/org.mozilla.thunderbird/.thunderbird'
# Locations of the native package. The Flatpak cannot read them.
NATIVE_ROOTS = ['.thunderbird', '.config/thunderbird']


def find_account(roots):
    """Return the configured profile to use, preferring registered defaults."""
    root = next((p for p in roots if p.exists()), roots[-1])
    candidates = []
    for base in roots:
        registry = read_ini(base / 'profiles.ini')
        installs = read_ini(base / 'installs.ini')
        defaults = {registry.get(s, 'Default', fallback='')
                    for s in registry.sections() if s.startswith('Install')}
        defaults.update(installs.get(s, 'Default', fallback='')
                        for s in installs.sections())
        for section in registry.sections():
            if not re.fullmatch(r'Profile\d+', section):
                continue
            path = profile_path(base, registry, section)
            if has_account(path):
                candidates.append((registry.get(section, 'Path') not in defaults,
                                   base != root, str(path), path))
        # Also find unregistered profiles, without following arbitrary subtrees.
        if base.exists():
            for child in sorted(base.iterdir()):
                if child.is_dir() and has_account(child):
                    candidates.append((True, base != root, str(child.resolve()), child.resolve()))
    return min(candidates)[3] if candidates else None


def find_native_account(home):
    return find_account([Path(home) / p for p in NATIVE_ROOTS])


def plan(home, profile_dir, profile_name):
    root = (Path(home) / FLATPAK_ROOT).resolve()
    selected = find_account([root])
    existing = selected is not None
    native = None if existing else find_native_account(home)
    if not existing:
        selected = root / profile_dir
        number = 0
        while selected.exists():
            bootstrap = selected / 'user.js'
            if (not (selected / 'prefs.js').exists() and bootstrap.exists()
                    and bootstrap.read_text().startswith('// Managed by Ansible from profile_desktop_gnome')):
                break
            number += 1
            selected = root / (profile_dir + '-' + str(number))
    registry = read_ini(root / 'profiles.ini')
    installs = read_ini(root / 'installs.ini')
    install_ids = {s[7:] for s in registry.sections() if s.startswith('Install')}
    install_ids.update(installs.sections())
    section = next((s for s in registry.sections()
                    if re.fullmatch(r'Profile\d+', s)
                    and profile_path(root, registry, s) == selected), None)
    if section is None:
        number = 0
        while registry.has_section('Profile' + str(number)):
            number += 1
        section = 'Profile' + str(number)
        registry.add_section(section)
        registry.set(section, 'Name', profile_name if not existing else selected.name)
        inside = selected.is_relative_to(root)
        registry.set(section, 'IsRelative', '1' if inside else '0')
        registry.set(section, 'Path', str(selected.relative_to(root) if inside else selected))
    for other in registry.sections():
        if re.fullmatch(r'Profile\d+', other):
            registry.remove_option(other, 'Default')
    registry.set(section, 'Default', '1')
    if not registry.has_section('General'):
        registry.add_section('General')
    registry.set('General', 'StartWithLastProfile', '1')
    registry.set('General', 'Version', '2')
    value = registry.get(section, 'Path')
    for install in sorted(install_ids):
        # Do not redirect a separate installation with another configured account.
        defaults = [registry.get('Install' + install, 'Default', fallback=''),
                    installs.get(install, 'Default', fallback='')]
        paths = [(root / d).resolve() for d in defaults if d]
        if any(p != selected and has_account(p) for p in paths):
            continue
        for target, name in ((registry, 'Install' + install), (installs, install)):
            if not target.has_section(name):
                target.add_section(name)
            target.set(name, 'Default', value)
            target.set(name, 'Locked', '1')
    return dict(root=str(root), profile=str(selected), existing_account=existing,
                native_profile=str(native) if native else None,
                profiles_ini=render(registry), installs_ini=render(installs))


if __name__ == '__main__':
    print(json.dumps(plan(*sys.argv[1:])))
