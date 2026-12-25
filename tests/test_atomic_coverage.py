"""Coverage engine for Fedora Silverblue on nymph.

The test reads the inventory variables that the playbook applies to nymph,
compares them with the classified inventory in tests/data/atomic_targets.yml and
reports how much of the declared surface can live in containers instead of the
OS image. See docs/atomic-mode.md for the mode it supports.

It is offline: no network, no host access, no container or application started.
"""
from collections import Counter
from pathlib import Path
import re
import unittest

import yaml

ROOT = Path(__file__).resolve().parents[1]
INVENTORY = ROOT / 'ansible' / 'inventory'
ROLE_DEFAULTS = ROOT / 'ansible' / 'roles' / 'platform_atomic' / 'defaults' / 'main.yml'
TARGETS_FILE = Path(__file__).resolve().parent / 'data' / 'atomic_targets.yml'
PROFILES_GO = ROOT / 'cmd' / 'devcontainer' / 'profiles.go'

# group_vars merged in the order Ansible resolves them for nymph, then host_vars.
# Only overlapping keys matter: emacs_enabled is false in all.yml and true in
# desktop_gnome.yml, and desktop_gnome must win.
VARS_FILES = (
    'group_vars/all.yml',
    'group_vars/platform_fedora.yml',
    'group_vars/fedora.yml',
    'group_vars/graphical_desktop.yml',
    'group_vars/desktop_gnome.yml',
    'host_vars/nymph.yml',
)

# Groups nymph belongs to, as declared in ansible/inventory/hosts.yml.
GROUPS = {'platform_fedora', 'fedora', 'graphical_desktop', 'desktop', 'desktop_gnome'}

CONTAINER_TARGETS = {'flatpak', 'distrobox', 'devcontainer', 'quadlet'}
HOST_TARGETS = {'rpm_ostree_layer', 'user_scope', 'gnome_extension'}
REASON_REQUIRED = {'rpm_ostree_layer', 'user_scope'}


def load_vars():
    merged = {}
    for name in VARS_FILES:
        with open(INVENTORY / name, encoding='utf-8') as handle:
            merged.update(yaml.safe_load(handle) or {})
    return merged


def resolve_flag(value, variables):
    """Resolve a literal or ``{{ var }}`` install flag used by ai_agents."""
    if isinstance(value, bool):
        return value
    if isinstance(value, str):
        match = re.fullmatch(r'\{\{\s*(\w+)\s*\}\}', value.strip())
        if match:
            return bool(variables.get(match.group(1), False))
        return value.strip().lower() in ('true', 'yes', '1')
    return bool(value)


def declared_rpms(variables):
    """Mirror the package union that packages_fedora builds for nymph."""
    packages = list(variables.get('common_packages') or [])
    packages += variables.get('fedora_packages_base') or []
    if 'workstation_dev_fedora' in GROUPS:
        packages += variables.get('fedora_docker_packages') or []
    packages += variables.get('profile_packages') or []
    if 'graphical_desktop' in GROUPS:
        packages += variables.get('fedora_desktop_packages') or []
    if variables.get('emacs_enabled'):
        packages += variables.get('fedora_emacs_packages') or []
    if 'workstation_dev_fedora' in GROUPS:
        packages += variables.get('fedora_dev_packages') or []
    if 'workstation_dev_wsl' in GROUPS:
        packages += variables.get('workstation_dev_wsl_packages') or []
    packages += variables.get('host_packages') or []
    if variables.get('vim_plugins_enabled'):
        packages += variables.get('vim_plugin_distro_packages') or []
    # Installed outside the package list: signing keys and HEIC codec from
    # packages_fedora, bat from dotfiles_common, the Go compiler required by
    # devcontainer_generator and the native VS Code RPM.
    packages += ['bat', 'code', 'distribution-gpg-keys', 'golang', 'libheif-freeworld']
    excluded = set(variables.get('fedora_excluded_packages') or [])
    return {name for name in packages if name not in excluded}


def declared_flatpaks(variables):
    return set(variables.get('fedora_flatpak_packages') or []) | set(
        variables.get('host_flatpak_packages') or []
    )


def declared_npm(variables):
    packages = set()
    for agent in (variables.get('ai_agents') or {}).values():
        if 'npm_package' not in agent:
            continue
        if resolve_flag(agent.get('install_enabled', False), variables):
            packages.add(agent['npm_package'])
    return packages


def declared_npm_tooling(variables):
    """npm packages installed for the devcontainer tooling."""
    return {variables['devcontainer_generator_cli_npm_package']}


def declared_apps(variables):
    """Desktop applications selected by their ``<name>_install_enabled`` flag."""
    apps = set()
    for name in variables.get('ai_desktop_apps') or {}:
        if variables.get(f'{name}_install_enabled', False):
            apps.add(name.replace('_', '-'))
    return apps


def defined_profiles():
    """Profile names actually declared by cmd/devcontainer/profiles.go."""
    text = PROFILES_GO.read_text(encoding='utf-8')
    return set(re.findall(r'^\t"([a-z0-9-]+)":\s+\{Image:', text, re.MULTILINE))


class Inventory:
    """Declared surface for nymph plus its classification."""

    def __init__(self):
        self.variables = load_vars()
        with open(TARGETS_FILE, encoding='utf-8') as handle:
            self.targets = yaml.safe_load(handle)
        self.threshold = int(self.targets['thresholds']['rpm_ostree_layer'])
        self.vocabulary = set(self.targets['vocabulary'])
        self.sections = {
            'rpm_packages': declared_rpms(self.variables),
            'flatpak_apps': declared_flatpaks(self.variables),
            'npm_packages': declared_npm(self.variables),
            'npm_tooling': declared_npm_tooling(self.variables),
            'rpm_apps': declared_apps(self.variables),
        }
        self.classified = {
            section: self.targets.get(section) or {} for section in self.sections
        }

    def entries(self):
        """Yield (section, name, entry) for every classified item."""
        for section, items in self.classified.items():
            for name, entry in items.items():
                yield section, name, entry or {}

    def counts(self):
        counts = Counter()
        for _, _, entry in self.entries():
            counts[entry.get('target')] += 1
        return counts

    def total(self):
        return sum(len(names) for names in self.sections.values())

    def report(self):
        counts = self.counts()
        total = self.total()
        in_base = counts['base_image']
        dropped = counts['drop']
        containerized = sum(counts[target] for target in CONTAINER_TARGETS)
        host_outside = sum(counts[target] for target in HOST_TARGETS)
        layered = counts['rpm_ostree_layer']
        lines = [
            f'nymph declared surface: {total} items '
            f"({len(self.sections['rpm_packages'])} RPM, "
            f"{len(self.sections['flatpak_apps'])} Flatpak, "
            f"{len(self.sections['npm_packages'])} npm agent, "
            f"{len(self.sections['npm_tooling'])} npm tooling, "
            f"{len(self.sections['rpm_apps'])} RPM app)",
            'by target: ' + ', '.join(f'{name}={counts[name]}' for name in sorted(counts)),
            f'in the base image: {in_base}',
            f'containerized: {containerized}',
            f'host outside the image: {host_outside} '
            f'({layered} layered, {counts["user_scope"]} user scope, '
            f'{counts["gnome_extension"]} shell extension)',
            f'dropped: {dropped}',
            f'coverage on the total: {containerized / total:.1%}',
        ]
        actionable = total - in_base - dropped
        if actionable:
            lines.append(
                f'coverage excluding base image and dropped: {containerized / actionable:.1%}'
            )
        verdict = 'required' if layered > self.threshold else 'not required'
        lines.append(
            f'layered residual {layered} vs threshold {self.threshold}: '
            f'derived image {verdict} (phase 3)'
        )
        return '\n'.join(lines)

    def gaps(self):
        """devcontainer entries that no generator profile provides yet."""
        profiles = defined_profiles()
        return sorted(
            name
            for _, name, entry in self.entries()
            if entry.get('target') == 'devcontainer'
            and entry.get('profile') not in profiles
        )


class AtomicCoverageTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.inventory = Inventory()

    def test_every_declared_item_is_classified(self):
        for section, names in self.inventory.sections.items():
            classified = set(self.inventory.classified[section])
            missing = sorted(names - classified)
            unexpected = sorted(classified - names)
            self.assertFalse(
                missing,
                f'{section}: declared but not classified: {missing}. '
                'Add them to tests/data/atomic_targets.yml.',
            )
            self.assertFalse(
                unexpected,
                f'{section}: classified but no longer declared: {unexpected}. '
                'Remove them from tests/data/atomic_targets.yml.',
            )

    def test_targets_use_the_vocabulary(self):
        vocabulary = self.inventory.vocabulary
        for section, name, entry in self.inventory.entries():
            self.assertIn(
                entry.get('target'),
                vocabulary,
                f'{section}.{name} uses an unknown target: {entry.get("target")!r}',
            )

    def test_entries_carry_the_evidence_they_promise(self):
        profiles = defined_profiles()
        self.assertTrue(profiles, 'no profile parsed from profiles.go')
        for section, name, entry in self.inventory.entries():
            label = f'{section}.{name}'
            target = entry.get('target')
            if target == 'base_image':
                self.assertTrue(entry.get('verify'), f'{label}: base_image needs verify')
            if target in REASON_REQUIRED:
                self.assertTrue(entry.get('reason'), f'{label}: {target} needs reason')
            if section == 'rpm_packages' and target == 'flatpak':
                self.assertTrue(entry.get('app_id'), f'{label}: flatpak needs app_id')
            if target == 'devcontainer' and entry.get('profile'):
                self.assertIn(
                    entry['profile'],
                    profiles,
                    f'{label}: unknown generator profile {entry["profile"]!r}',
                )

    def test_role_delivers_the_classification(self):
        """platform_atomic must install exactly what the classification promises."""
        with open(ROLE_DEFAULTS, encoding='utf-8') as handle:
            role = yaml.safe_load(handle)
        rpms = self.inventory.classified['rpm_packages']

        def names(target, key=None):
            return {
                entry.get(key) or name if key else name
                for name, entry in rpms.items()
                if entry['target'] == target and not entry.get('go_tool')
            }

        # distrobox runs the box itself and is not declared for Workstation.
        self.assertEqual(
            set(role['platform_atomic_layered_packages']),
            names('rpm_ostree_layer') | {'distrobox'},
        )
        self.assertEqual(
            set(role['platform_atomic_flatpak_apps']), names('flatpak', 'app_id')
        )
        # Support packages the box needs on top of the declared surface.
        support = {'git', 'hunspell', 'liberation-fonts', 'podman', 'tmux', 'wl-clipboard'}
        self.assertEqual(
            set(role['platform_atomic_box_packages']),
            names('distrobox', 'box_package') | support,
        )
        self.assertEqual(
            {tool['name'] for tool in role['platform_atomic_box_go_tools']},
            {name for name, entry in rpms.items() if entry.get('go_tool')},
        )

    def test_container_tooling_is_never_exported(self):
        """An exported podman wrapper would call itself through distrobox."""
        with open(ROLE_DEFAULTS, encoding='utf-8') as handle:
            role = yaml.safe_load(handle)
        exported = {Path(item).name for item in role['platform_atomic_exported_commands']}
        exported |= set(role['platform_atomic_copied_commands'])
        forbidden = {name for name in exported if re.match(r'podman|docker|distrobox', name)}
        self.assertFalse(forbidden)

    def test_report_is_internally_consistent(self):
        counts = self.inventory.counts()
        self.assertEqual(
            sum(counts.values()),
            self.inventory.total(),
            'the classification does not cover the declared surface exactly once',
        )
        # Printed for the operator running the test; the assertions above guard it.
        print('\n' + self.inventory.report())
        gaps = self.inventory.gaps()
        if gaps:
            print('devcontainer gaps without a generator profile: ' + ', '.join(gaps))
        self.assertIn('coverage on the total', self.inventory.report())


if __name__ == '__main__':
    unittest.main()
