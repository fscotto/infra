# Fedora Silverblue mode

`atomic_mode` lets a Fedora desktop host run Fedora Silverblue instead of Fedora
Workstation with the same playbook. It is `false` in `group_vars/all.yml` and on
every host; the dnf path is unchanged there.

Status: the role has been checked offline and against simulated host commands. It
has not yet been run on a real Silverblue host. Use a virtual machine first.

## Installing a host

1. Back up the data and install Fedora Silverblue 45 with its default
   partitioning. Going back to Workstation is a reinstall.
2. Install Ansible on the host, outside any container. The image ships neither
   Ansible nor Git, and a toolbox would only configure itself:

   ```bash
   rpm-ostree install git ansible
   systemctl reboot
   ```

3. Clone this repository, install the collections from
   `ansible/collections/requirements.yml`, make the Vault password available and
   set `atomic_mode: true` in `ansible/inventory/host_vars/<host>.yml`.
4. Log in to GNOME and run the playbook twice:

   ```bash
   ansible-playbook ansible/site.yml --limit <host> -K   # layers packages, then stops
   systemctl reboot
   ansible-playbook ansible/site.yml --limit <host> -K   # configures everything
   ```

The stop after the first run is intentional: layered packages exist only after a
reboot, and the playbook never reboots a host.

## Where the packages come from

`platform_atomic` runs before every other role and replaces `packages_fedora`.

| Source | Content | Tag |
| --- | --- | --- |
| rpm-ostree layers | What the host itself runs: Git, tmux, libvirt and QEMU, podman-compose, distrobox, the console font | `atomic:layers` |
| Flathub | Graphical applications, VS Code, virt-manager and Thunderbird included | `atomic:flatpaks` |
| `dev` distrobox | Command-line tools, Emacs and TeX Live, Neovim, Go, Node, the coding agents and the Dev Container CLI, exported to `~/.local/bin` | `atomic:box` |
| Existing tasks | Fedora dotfiles, Nerd Fonts and the Ollama Quadlet, shared with `packages_fedora` | `dotfiles`, `atomic:fonts`, `ollama` |

`fzf` and `zoxide` are copied to the host rather than exported, because the shell
runs them at startup or on every prompt.

`tests/data/atomic_targets.yml` classifies everything the playbook declares for
nymph. `tests/test_atomic_coverage.py` fails when a package has no classification
or when the role lists do not match it:

```bash
python3 -m unittest tests.test_atomic_coverage -v
```

If the layers grow past ten packages, build a derived image instead.

## What the shared roles do differently

- VS Code runs from Flathub. Its settings live in
  `~/.var/app/com.visualstudio.code/config/Code/User`, and small wrappers let it run
  the host `podman` and `podman-compose`, so the settings are the same everywhere.
- Thunderbird keeps its profile in `~/.var/app/org.mozilla.thunderbird/.thunderbird`.
  A profile from `~/.thunderbird` is not migrated: copy it there before the
  playbook runs.
- Launcher ids in the declared dock and app grid are translated through
  `desktop_gnome_atomic_launchers`.
- GNOME settings of applications that are Flatpaks on Silverblue are skipped,
  because their schemas are not visible to the host.

## Known differences from Workstation

- HEIC thumbnails are missing in Files: the RPM Fusion decoder must match the exact
  `libheif` build and would block system upgrades.
- GSConnect and the other GNOME Shell extensions are installed by hand.
- The box is not upgraded by the playbook. Use `distrobox upgrade dev`. After a
  Fedora release upgrade remove it with `distrobox rm dev` and run `atomic:box`
  again.
- Unlike on Workstation, the coding agents are installed once instead of being
  updated on every run.

## Findings from the virtual machine

Measured on Fedora Silverblue 45.1.4 on 2026-12-05:

- `/usr` is read-only, while `/etc`, `/var`, `/home` and `/usr/local` are writable.
- The image provides 20 of the RPMs declared for nymph. Git, tmux, Flathub and
  distrobox are not among what it ships.
- `/boot` must be its own filesystem. With the `bootc install to-disk` layout it
  is a bind mount, `ostree-finalize-staged` fails at shutdown and the next boot
  silently returns to the old system. The preflight refuses that layout.
- SELinux denies containers access to files in the home directory unless they run
  with `label=disable`, which the box uses.
- Exporting `podman` from the box makes the wrapper call itself and starts
  thousands of processes. The coverage test forbids it.

## To verify on the first real host

- The Dev Containers extension opens a project from the Flatpak VS Code.
- virt-manager connects to `qemu:///system`.
- Thunderbird opens the seeded profile.
- Emacs starts from the menu and finds its dictionaries and TeX Live.

## Leaving the mode

Setting `atomic_mode: false` on a Silverblue host does not work: dnf cannot write
to the image. `rpm-ostree rollback` undoes the last deployment; returning to
Workstation requires a reinstall.
