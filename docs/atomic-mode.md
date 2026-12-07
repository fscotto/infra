# Atomic (Bluefin/DX) mode

Opt-in overlay that lets a Fedora desktop host run as a uBlue atomic image
(Bluefin or Bluefin DX) instead of Fedora Workstation, without giving up the
declared desktop surface.

It is **not the default**: `atomic_mode: false` in `group_vars/all.yml`, and each
host repeats it explicitly in `host_vars`. The Fedora Workstation path
(`packages_fedora`, `profile_desktop_gnome` package tasks, `devcontainer_generator`)
stays in charge wherever the flag is false.

## Enabling it on a host

```yaml
# ansible/inventory/host_vars/<host>.yml
atomic_mode: true
```

Then, after the host has been reinstalled with Bluefin:

```bash
ansible-playbook ansible/site.yml --limit <host> --tags atomic --check --diff
```

## What the role does

`ansible/roles/platform_atomic` runs only when `atomic_mode` is true and covers
what dnf used to provide:

| File | Purpose |
| --- | --- |
| `tasks/preflight.yml` | Requires `bootc`, reports the booted image, refuses a `/boot` that is not its own filesystem, and refuses settings that touch a dconf key the image locks |
| `tasks/flatpaks.yml` | Flathub remote, the declared application list, and removal of Flatpaks that duplicate an image package |
| `tasks/settings.yml` | Applies `files/dconf-settings.ini` to the user session (wallpaper, fonts, dock, grid layout, shortcuts, app folders) |
| `tasks/assets.yml` | Optional: copies Nerd Fonts and user shell extensions from a directory named by the operator |
| `tasks/homebrew.yml` | Homebrew formulas, the Dev Container CLI, the `dc` wrapper and `devcontainer-gen` built with the Homebrew Go toolchain |

`files/dconf-settings.ini` is the desktop settings exported from the reference
Fedora Workstation host. It carries the app-grid layout remapped to the Flatpak
desktop ids the atomic host actually uses (`net.thunderbird.Thunderbird` →
`org.mozilla.thunderbird`, `mpv` → `io.mpv.Mpv`, `org.gnome.Meld` →
`org.gnome.meld`, `org.gnome.Software` → `io.github.kolunmi.Bazaar`,
`org.gnome.SystemMonitor` → `io.missioncenter.MissionCenter`, …).

## What it deliberately leaves alone

- **Homebrew itself.** The role uses an existing install at
  `platform_atomic_brew_prefix` and reports when it is missing; installing
  Homebrew stays a manual first-boot step.
- **Fonts and shell extensions.** They are user data measured in gigabytes and
  are not vendored in git. Set `platform_atomic_fonts_source_dir` and
  `platform_atomic_gnome_extensions_source_dir` to copy them.
- **Browser and image defaults.** These are image concerns. On a Bluefin install
  they arrive through the first-run `ujust` recipe that runs `brew bundle` over
  `/usr/share/ublue-os/homebrew/system-flatpaks.Brewfile` (38 applications,
  Firefox included). A host installed with `bootc install to-disk` and no
  first-run gets none of them, which is why the role declares the same list.

## Measured findings behind the checks

These were observed on a real Bluefin DX VM, not assumed:

1. **`/boot` must be its own filesystem.** With `/boot` as a read-only bind
   subdirectory of the root filesystem (`bootc install to-disk` default layout),
   `ostree-finalize-staged` fails at shutdown with
   `error: Remounting /boot read-write: Invalid argument`. The staged deployment
   never reaches the bootloader and the next boot silently returns to the
   previous image. `findmnt -no FSROOT /boot` is the discriminator: a dedicated
   partition reports `/`, a bind subdirectory reports `/boot`.
2. **`dconf load` is transactional.** One locked key aborts the whole load
   without applying anything. Bluefin locks six keys
   (`org/gnome/software/{allow-updates,download-updates,download-updates-notify}`
   and `org/gnome/login-screen/{enable-fingerprint-authentication,enable-smartcard-authentication,enable-switchable-authentication}`),
   so those sections are absent from `files/dconf-settings.ini` by construction
   and preflight fails loudly if one ever comes back.
3. **`become` hides the desktop uid.** `ansible_facts.user_uid` describes root
   once the play escalates, so the role resolves the uid with `getent` before
   building the session bus address.
4. **`tldr` is not a Homebrew formula.** The Rust implementation ships as
   `tealdeer` and provides the `tldr` binary.
5. **App ids differ between RPM and Flatpak.** Replicating a grid layout or a
   dock requires remapping ids, and the layout must be written after the
   applications are installed: GNOME Shell recomputes it when the app set changes.
6. **A Ptyxis custom command of `tmux` breaks container shells.** Ptyxis runs the
   profile command for every terminal, including "open a shell in a container".
   With `use-custom-command=true` and `custom-command='tmux'`, a container that
   does not ship tmux fails before the shell starts:

   ```
   crun: executable file `tmux` not found in $PATH
   ```

   The exported settings therefore ship `use-custom-command=false`; the
   `custom-command` value is kept so re-enabling it is a single toggle. If tmux
   on the host matters more than container parity, use a command that degrades
   instead of failing:

   ```
   sh -c "command -v tmux >/dev/null 2>&1 && exec tmux || exec ${SHELL:-/bin/sh} -l"
   ```


## Validation

```bash
# Repository checks (no host touched)
ansible-playbook ansible/site.yml --syntax-check
ansible-lint ansible/roles/platform_atomic
yamllint ansible/roles/platform_atomic

# Host dry run, opt-in only
ansible-playbook ansible/site.yml --limit <host> --tags atomic --check --diff

# Single sections
ansible-playbook ansible/site.yml --limit <host> --tags atomic:preflight
ansible-playbook ansible/site.yml --limit <host> --tags atomic:flatpaks
ansible-playbook ansible/site.yml --limit <host> --tags atomic:settings
ansible-playbook ansible/site.yml --limit <host> --tags atomic:brew
```

Recorded run against the Bluefin DX measurement VM: `atomic:preflight` fails as
designed on the non-standard `/boot` layout, while `atomic:flatpaks`,
`atomic:settings`, `atomic:assets` and `atomic:brew` complete with **0 changes**
on a second run.

## Rollback

Set `atomic_mode: false` and re-run the play: the dnf path takes over and the
role stops touching the host. Flatpaks, Homebrew formulas and dconf keys are
left in place; nothing is uninstalled automatically.
