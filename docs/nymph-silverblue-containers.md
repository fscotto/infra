# Nymph on Fedora Silverblue with everything in containers (design)

Status: design only. Nothing here is deployed and this document does not
authorize a migration. `nymph` still runs Fedora Workstation with GNOME through
`platform_fedora + graphical_desktop + desktop_gnome`. This record exists so the
experiment can be executed deliberately, and so the question "how close to 100%
of the packages can live in containers" is answered by a measurement instead of
an opinion.

The measurement is executable:

```sh
python3 -m unittest tests.test_atomic_coverage -v
```

`tests/data/atomic_targets.yml` classifies every item the playbook installs on
nymph; `tests/test_atomic_coverage.py` reads the real inventory variables,
compares them with that classification and fails when a declared package has no
target or a classification has no evidence. It runs offline and touches nothing.

## The question, and the honest answer

"100% of the packages in containers" cannot be reached as stated, because the
largest package set on the machine *is* the OS: kernel, firmware, GNOME Shell,
PipeWire, NetworkManager, firewalld, Podman. Those are the image. What can be
measured is everything the playbook adds on top of it.

Current classification of nymph, on the total (operator decision 5):

| Bucket | Items |
| --- | --- |
| Declared surface | 106 (97 RPM, 5 Flatpak, 2 npm agents, 1 npm tooling, 1 RPM app) |
| Provided by the stock Silverblue image | 20 |
| Containerized (Flatpak, distrobox, devcontainer, Quadlet) | 76 |
| Host, outside a container (layered, user scope, shell extension) | 10 |
| Coverage on the total | 71.7% |
| Coverage excluding what the base image already provides | 88.4% |
| Layered residual | 7 against a threshold of 10 |

So the realistic ceiling of this exercise is "everything the host does not
strictly need", and today that is **88.4%** of the added surface with 7 packages
left in the image. Because the residual is now below the threshold, the derived
image of phase 3 is **not required** (operator decision 3).

## Operator decisions recorded

1. **Proof of concept in a VM first.** No partition, no bootloader and no
   deployment is touched on `nymph` before the same configuration has been
   exercised on a virtual machine.
2. **distrobox is the runtime for CLI tooling.** `toolbox` is built in and
   officially supported but cannot export binaries to the host; `distrobox`
   can, which is what the `dc` wrapper, Neovim and the agent CLIs need. The
   distrobox container image is chosen by the plan, not inherited from Fedora.
3. **Derived image only above a threshold.** If the residual stays at or below
   10 layered packages, the plan keeps the stock image and accepts the layering.
   Above it, phase 3 builds the image. The threshold lives in
   `tests/data/atomic_targets.yml`.
4. **VS Code through Flatpak.** No RPM (`code` is not installable on an atomic
   host anyway). The Dev Containers extension has to work from the sandbox; if
   it does not, the fallback is the official tarball in `~/.local`
   (`user_scope`), never an RPM.
5. **Coverage on the total**, not on the delta, so the number cannot be
   flattered by excluding what the base image already ships.

## Platform facts this plan relies on

Verified against upstream sources while writing this document, not assumed:

- Fedora 45 Atomic Desktops (Silverblue 45, GNOME 51) are **still classic
  ostree/rpm-ostree**. The migration to bootable containers is roadmap work, and
  the F45 announcement describes the bootable container images as still being
  prepared for general consumption.
- On Fedora 45 Silverblue `/` is already a read-only **composefs** overlay
  (`lowerdir=/run/ostree/.private/cfsroot-lower`), confirmed on the
  proof-of-concept VM even though the deployment origin is the classic ostree
  variant, not a bootc image. `/etc`, `/var`, `/home` and `/usr/local` (through
  `/var/usrlocal`) stay writable; `/usr` and the root directory layout do not,
  so root-level directories cannot be created.
- Fedora 45 Atomic ships Podman 6.0/6.1, with slirp4netns and the BoltDB backend
  removed. Rootless networking therefore runs on pasta/netavark; every
  container check below has to confirm that, since this is newer than the Podman
  generation the current hosts were validated against.
- The Atomic installer ISO is now the Anaconda Web UI one.
- BlueBuild publishes `ghcr.io/blue-build/base-images/fedora-silverblue` with
  tags `45`/`latest`, `44`/`gts` and NVIDIA variants. Those base images are
  bootc images and are consumed with a two-step `bootc switch` (unsigned first,
  then `--enforce-container-sigpolicy`), not with a single `rpm-ostree rebase`.
- This repository is already podman-first for development containers: the `dc`
  wrapper injects `--docker-path`, `lua/devcontainer/cli.lua` prefers `podman`,
  and `desktop_gnome` deploys `dev.containers.dockerPath: podman`.

## What breaks in this repository on an atomic host

These are the reasons a plain `--limit nymph` run cannot be reused unchanged.
All were read from the current tasks, none are hypothetical.

1. `packages_fedora/tasks/main.yml` drives everything through
   `ansible.builtin.dnf`; on an atomic host `/usr` is managed by `rpm-ostree`.
2. `dotfiles_common/tasks/main.yml` installs `bat` through
   `ansible.builtin.package`, so it breaks every play, not only the Fedora one.
3. RPM Fusion plus `libheif-freeworld` require a repository, a signing key and
   layering, which is exactly the case a derived image removes.
4. `devcontainer_generator` installs `golang` with dnf and compiles on the host.
5. `ai_agents` and `@devcontainers/cli` are installed with `npm -g`, which
   presupposes `nodejs22` on the host. Note that `npm -g` itself is fine on
   ostree, because `/usr/local` is a link to `/var/usrlocal`; the problem is
   layering a whole Node runtime just to run the agents.
6. The native VS Code RPM and the Cline Desktop RPM cannot be installed.
7. The Thunderbird role writes `~/.thunderbird`; the Flatpak keeps its profile
   in `~/.var/app/net.thunderbird.Thunderbird/.thunderbird`, so the role and its
   tests must learn the new path before the migration.

The residual model is not theoretical either: `profile_aegis` already manages an
immutable host with `community.general.rpm_ostree_pkg` and reports the required
reboot without ever initiating it. That is the pattern to reuse, not a new one.

## What the measurement reports today

Measured against **Bluefin DX**, the profile this plan targets: DX ships the
developer surface inside the image, so most of what the Silverblue run
classified as Flatpak or layered RPM is `base_image`.

```
nymph declared surface: 106 items (97 RPM, 5 Flatpak, 2 npm agent, 1 npm tooling, 1 RPM app)
by target: base_image=38, devcontainer=12, distrobox=38, drop=1, flatpak=13,
           quadlet=1, rpm_ostree_layer=1, user_scope=2
in the base image: 38
containerized: 64
host outside the image: 3 (1 layered, 2 user scope)
dropped: 1
coverage on the total: 60.4%
coverage excluding base image and dropped: 95.5%
layered residual 1 vs threshold 10: derived image not required (phase 3)
devcontainer gaps without a generator profile: clang-tools-extra, delve,
  golangci-lint, gopls, libX11-devel, libXft-devel, libasan, libubsan
```

The residual is a single package, `terminus-fonts`; `liberation-fonts` stays
`user_scope` as font data under `/usr/local/share/fonts`. `libheif-freeworld`
became `drop`: Bluefin and DX already ship `libheif` with HEIC support, and DX
even disables the RPM Fusion repositories at build time. The generator profile
gaps are unchanged and still listed on every run.

### Why the numbers moved

The first measurement was taken on a stock **Silverblue** VM and reported
`base_image=20` with a residual of 7. Two corrections followed, both measured:

| Measurement | base packages | declared RPM in base | residual |
| --- | --- | --- | --- |
| Silverblue 45.1.4 | 1503 | 20/97 | 7 |
| Bluefin | 1829 | 29/97 | 7 |
| **Bluefin DX 45.20261201** | **2239** | **38/97** | **1** |

DX is not Bluefin plus a handful of tools: it adds roughly 410 packages,
including the whole virtualisation stack (`libvirt`, `qemu`, `qemu-img`,
`qemu-tools`, `virt-install`, `virt-manager`), VS Code as an RPM, Docker CE with
`docker.socket`, `podman-compose`, `podman-machine`, `podman-tui`, the complete
Cockpit set, `incus`/`lxc`, `flatpak-builder`, `android-tools`, `git-subtree` and
the packaged Gsconnect extension. Its build script (`ublue-os/bluefin`,
`build_files/dx/00-dx.sh`) is the source of that list; the package counts come
from `rpm -qa` on the real images, not from documentation.

Consequence for Phase 4: `code` and `virt-manager` are **not** Flatpaks on this
profile. Installing the Flathub copies next to the image RPMs leaves two
applications with the same purpose; they were removed from the measurement VM.


## Proof-of-concept VM: measured environment

Fedora 45.1.4 Silverblue, GNOME 51 on Wayland, SELinux enforcing, measured on
2026-12-05 before any configuration. Observations, not requirements.

| Check | Observed | Consequence |
| --- | --- | --- |
| `/` | composefs overlay, `ro` | root-level directories impossible; `/etc`, `/var`, `/home`, `/usr/local` writable |
| `/usr/local` | symlink to `/var/usrlocal`, writable by root | Nerd Fonts and user-scope binaries fit there |
| Podman | 6.1.3, netavark, subuid `1000:524288:65536` | rootless containers work out of the box |
| Rootless run | `podman run --rm quay.io/fedora/fedora:45` succeeds | gate G1b passes |
| SELinux bind mount | `$HOME` file **denied** by default, allowed with `--security-opt label=disable` | generated devcontainers need that runArg |
| toolbox | present | usable, but it cannot export binaries to the host |
| distrobox | **absent**; installed user-scope (1.8.2.5) into `~/.local` | no layering added, residual unchanged |
| Flatpak | only the `fedora` remote, no Flathub | phase 4 needs `flatpak remote-add flathub` first |
| Linger | `no`; enabled with `loginctl enable-linger` | rootless Quadlet services depend on it |
| bootc | present on a classic ostree host | phase 3 would have a native path |

## Switching to Bluefin DX, measured on 2026-12-06

`bootc switch ghcr.io/ublue-os/bluefin-dx:stable` pulled 5.4 GB in 69 layers.
The switch itself succeeded and `bootc status` reported the DX image as staged,
but the next boot came back on the previous image. `ostree-finalize-staged.service`
had failed at shutdown:

```
error: Remounting /boot read-write: Invalid argument
ostree-finalize-staged.service: Failed with result 'exit-code'
```

**Cause.** This VM was installed with `bootc install to-disk`, which produced a
single ext4 partition holding `/sysroot` with `/boot` as a **read-only bind
subdirectory** (`/dev/vda3[/boot] ro`) instead of a separate `/boot` partition.
ostree remounts `/boot` before writing the bootloader entry; on a bind mount,
`MS_REMOUNT` without `MS_BIND` returns `EINVAL`, so the entry is never written,
`/boot/loader/entries/` keeps only the old deployment, and the bootloader
restarts it. Nothing is corrupted: the staged deployment stays on disk and
`bootc status` keeps listing it as staged.

**Working sequence for that layout:**

```
sudo mount -o remount,bind,rw /boot
sudo ostree admin finalize-staged     # writes the BLS entry, swaps bootconfig
sudo systemctl reboot
```

A drop-in for `ostree-finalize-staged.service` with
`ExecStartPre=/usr/bin/mount -o remount,bind,rw /boot` was **not** sufficient at
shutdown on this VM, so later `bootc upgrade` runs would still need the manual
step. This is a property of the non-standard install layout, not of Bluefin: an
install with a separate `/boot` partition does not hit it.

**Consequence for the plan, recorded and not implemented.** A `platform_atomic`
role must check the storage layout (`/boot` on its own filesystem,
`ostree admin status` healthy) before trusting unattended upgrades, and must
never treat a successful `bootc switch` as a successful deployment: the verdict
is `bootc status` showing the new image as *booted* after a reboot.

After the switch the VM booted `bluefin-dx:stable`
(`sha256:5fa443de…`, version 45.20261201) with 2239 packages and 15 Flatpak
applications: the ten from the GUI matrix plus five DX preinstalls
(`org.podman_desktop.PodmanDesktop`, `org.gnome.Builder`, `me.iepure.devtoolbox`,
`de.leopoldluley.Clapgrep`, `io.github.getnf.embellish`). The two redundant
Flatpaks (`com.visualstudio.code`, `org.virt_manager.virt-manager`) were removed
with `sudo flatpak uninstall`, because Flatpak system operations are not allowed
for the unprivileged user.

## Phases

Each phase ends with a gate. A gate is a check, not an opinion: if it does not
pass, the next phase does not start.

### Phase 0 - Measurement (executable, no host touched)

- [x] Classify every item the playbook installs on nymph in
  `tests/data/atomic_targets.yml`.
- [x] Add `tests/test_atomic_coverage.py` so an unclassified package fails the
  suite instead of silently drifting.
- [x] Record the platform facts and the residual verdict in this document.
- [x] Confirm the `base_image` hypotheses against a real stock image with the RPM
  named in each `verify` field. Measured on Fedora 45.1.4 with 1503 packages: the
  true base membership is **20** packages, 4 of the 14 original guesses were
  wrong, and 10 packages believed to need a container or a layer were already
  provided by the image.

Gate: `python3 -m unittest tests.test_atomic_coverage -v` passes and the report
prints the numbers above.

### Phase 1 - Proof of concept in a virtual machine

- [ ] Build a Silverblue 45 VM (Anaconda Web UI installer) with the same
  Btrfs + LUKS layout the laptop would get.
- [ ] Prove the two assumptions the rest depends on:
  `/usr/local` is writable through `/var/usrlocal` (fonts), and rootless Podman 6
  runs containers with pasta networking.
- [ ] Introduce `atomic_host: true` for the VM host entry only, and guard the
  dnf/package/npm tasks. Nothing changes for ikaros or deadalus.
- [ ] Run only the user-level part of the playbook: dotfiles, GNOME settings,
  Neovim trees, Thunderbird, `devcontainer_generator`.

Gate: `ansible-playbook ansible/site.yml --limit <vm> --check --diff` completes
without a single dnf or package task being reached, and the user-level state
converges on a second run.

### Phase 2 - The toolchain moves into containers

- [x] Define one distrobox container, call it `dev`, with the tooling bucket:
  compilers, Go, Rust, Node, Python tooling, `gh`, `ripgrep`, `lazygit`,
  TeX Live, pandoc and Emacs.
  Done on the VM: 803 packages, base `registry.fedoraproject.org/fedora:45`.
  Toolchain measured inside the box: Go 1.27.4, Node 22.23.1, npm 10.9.8,
  Git 2.56.1, Neovim 0.12.6, tmux 3.8, gh 2.104.0, ripgrep 15.2.0,
  pandoc 3.7.0.2. Emacs and TeX Live were deferred: together they add about
  a gigabyte of download for tools used occasionally.
- [x] Export the interactive entry points with `distrobox-export` so `~/.local/bin`
  keeps resolving `nvim`, the agent CLIs and `@devcontainers/cli`.
  24 binaries exported; `git` and `nvim` verified from a host shell.
- [ ] Build `devcontainer-gen` inside the container instead of on the host, and
  install the binary into `~/.local/bin`. The role currently needs `golang` from
  dnf, which an atomic host cannot provide.
- [ ] Move the AI agent CLIs into the same container; keep `~/.config/ai` and the
  agent state directories bind-mounted so configuration stays authoritative on
  the host, exactly as the generated devcontainers already do.
  `opencode` is installed and its binary is exported; `cline` and the shared
  configuration mounts are still to be verified.
- [ ] Run Syncthing as a rootless Quadlet user service instead of a package.
- [ ] Add the eight missing packages to the `go` and `c-cpp` generator profiles,
  so the `devcontainer` classifications stop being aspirational.

### Phase 2 layout discovered on the VM

The Dev Container CLI must reach the rootless Podman socket, and the host has no
Node runtime, so the CLI lives in the dev container and the socket is mounted
into it:

- `systemctl --user enable --now podman.socket` exposes
  `/run/user/1000/podman/podman.sock`; it is not active by default.
- `loginctl enable-linger fscotto` keeps the user manager, and therefore the
  socket, alive without a login session.
- `distrobox create --name dev --image registry.fedoraproject.org/fedora:45
  --additional-flags "--security-opt label=disable --volume
  /run/user/1000/podman/podman.sock:/run/user/1000/podman/podman.sock"`
- `CONTAINER_HOST=unix:///run/user/1000/podman/podman.sock` inside the box makes
  `podman`, and therefore `devcontainer --docker-path podman`, drive the host
  engine.
- distrobox itself is installed user-scope (1.8.2.5, `--prefix ~/.local`), so the
  host stays layered-free.
- `dc` becomes an atomic-aware variant of the repository wrapper: it enters the
  box and calls an inner helper that keeps the subcommand first
  (`devcontainer <action> --docker-path podman ...`). Passing `--docker-path`
  before the subcommand works for `up` but fails for `exec`, where the CLI
  forwards the token to the runtime as a command.

`label=disable` is not laziness: it is the only way found so far to let an
enforcing host hand both the home directory and the Podman socket to the dev
container without relabelling personal files.

**Never export the container tooling itself.** `distrobox-export --bin
/usr/bin/podman` creates `~/.local/bin/podman`, and `distrobox-enter` calls
`podman` from `PATH`: the exported wrapper re-enters the container, which calls
the wrapper again, which snowballs into thousands of processes. The same applies
to `podman-compose`, `docker` and the `distrobox*` scripts. Export only the
user-facing tools (Git, editors, language runtimes, linters, CLI utilities); on
the VM 24 binaries out of the 45-package set were exported, and `podman` plus
`podman-compose` had to be deleted by hand. Killing the runaway process tree also
corrupted Podman's pause process, which needed a reboot to recover.

Gate: on the VM, `command -v nvim go rustc node gh dc` all resolve, each one
executes, and `rpm-ostree status --json | jq '.deployments[0]["requested-packages"]'`
still shows only the Phase 1 residual.

#### Phase 2 gate: measured on the VM

`dc up` on a minimal project built and started a Fedora 45 container on the host
Podman and ran its `postCreateCommand`:

```
{"outcome":"success","containerId":"95fbb570c740...","remoteUser":"root",
 "remoteWorkspaceFolder":"/workspaces/dc-test"}
[postCreateCommand] go version go1.27.4
[postCreateCommand] git version 2.56.1
```

`dc exec --workspace-folder ~/dc-test go version` returns the same toolchain from
inside the container, and the exported `git` and `nvim` answer from a host shell.
The host `podman ps` lists both the `dev` box and the project container, which is
the proof that the CLI inside the box drives the host engine instead of starting
a nested one.

Still open in this phase: `devcontainer-gen` built inside the box, `cline`, the
shared agent configuration mounts, the Syncthing Quadlet and the generator
profile gaps.

### Phase 3 - Derived image (not triggered)

The test triggers this phase only when the layered residual exceeds the
threshold. After measuring the real base image the residual is **7**, so the
phase stays on the shelf and is not a prerequisite of anything that follows. It
becomes relevant again if the residual grows, or if a future Fedora release
stops shipping one of the seven.

- [ ] Decide the base: `ghcr.io/blue-build/base-images/fedora-silverblue:45`
  (bootc, two-step `bootc switch`) versus a classic ostree consumption path.
  The choice has to be confirmed with `bootc status` and the deployment origin,
  not from documentation alone.
- [ ] Write the recipe with only what the residual needs: the RPM Fusion
  repository and `libheif-freeworld`, the libvirt stack, `pinentry-gnome3`,
  `wl-clipboard` and `terminus-fonts`. The gsconnect extension is not an RPM
  concern: it is installed user-scope in phase 4.
- [ ] Build locally with `podman` first. Signing with a local cosign key and a
  Sigstore policy is required before `--enforce-container-sigpolicy` can be used;
  an unsigned switch is acceptable only inside the VM experiment.
- [ ] Confirm the Secure Boot consequence before touching real hardware: the
  BlueBuild base images sign kernel and modules with their own akmods key, which
  has to be enrolled with `mokutil`.

Gate: `rpm-ostree status --json` (or `bootc status`) reports a single image
origin, no requested packages, and a successful rollback to the previous
deployment.

### Phase 4 - The GUI matrix

Measured on Bluefin DX: `code`, `virt-manager` and
`gnome-shell-extension-gsconnect` come from the image, so they stopped being
Flatpak candidates. What remains is the Flathub traffic and the browser.

- [ ] **Browser: an explicit item, not a base-image assumption.** Fedora
  Workstation ships Firefox in the base install; no atomic image does. Bluefin
  DX has **no browser at all** until the `ujust` "install system flatpaks" recipe
  runs `brew bundle` over `/usr/share/ublue-os/homebrew/system-flatpaks.Brewfile`
  (38 apps, `org.mozilla.firefox` among them). That recipe belongs to the
  first-run experience, so a host installed with `bootc install to-disk` and no
  first-run has no browser. On the measurement VM Firefox was installed as
  `flathub org.mozilla.firefox` (system scope) and reported 161.0.1.
- [ ] Audit the other 37 apps in that Brewfile: each one nymph relies on must be
  either accepted as an image-provided default or declared, never assumed.
- [ ] Replace the remaining Flatpak candidates one at a time, verifying each on
  the VM.
- [ ] Thunderbird: move the profile handling in `profile_desktop_gnome` and its
  tests to `~/.var/app/net.thunderbird.Thunderbird/.thunderbird`, then re-check
  the seeded iCloud IMAP/SMTP, CalDAV and CardDAV configuration.
- [ ] Confirm the Dev Containers extension works from the DX VS Code RPM against
  rootless Podman, including `--security-opt label=disable` for `$HOME` mounts.
- [ ] Confirm the DX `virt-manager` GUI reaches `qemu:///system`; the daemons
  (`virtqemud.socket`, `virtnetworkd.socket`) and `/dev/kvm` were verified, the
  desktop connection was not.

Gate: every GUI item is either a working Flatpak or listed in the residual with
a reason in `atomic_targets.yml`.

### Phase 5 - Measure on the real host, then decide

- [ ] Re-run the coverage report and the host audit below.
- [ ] Update this document and the numbers in it with observed values.
- [ ] Decide: keep Silverblue, return to Workstation, or promote nymph to a real
  `platform_atomic` axis in `hosts.yml` and `site.yml`.

Gate: the measured coverage and the residual are recorded, with the date.

## Verification matrix

| Area | Check | Command | Passes when |
| --- | --- | --- | --- |
| Classification | Every declared item has one target | `python3 -m unittest tests.test_atomic_coverage -v` | Suite green, report printed |
| Base-image claims | Each `base_image` RPM really is in the image | `rpm -q <verify>` | Every `verify` RPM resolves |
| Immutability | Nothing was layered silently | `rpm-ostree status --json` | No `requested-packages` outside the allowlist |
| Rootless containers | Podman 6 works unprivileged with pasta | `podman info --format '{{.Host.NetworkBackend}}'`, `podman run --rm quay.io/fedora/fedora:45 true` | netavark/pasta, container runs |
| Devcontainers on SELinux | Bind mounts of `$HOME` are allowed | `podman run --rm -v ~/f:/mnt/p:ro <image> cat /mnt/p` | Measured on Fedora 45: **denied** by default, works with `--security-opt label=disable`. The generated devcontainers need that runArg. |
| Devcontainer content | Toolchain runs inside, not on the host | `dc exec --workspace-folder <project> go version` | Version reported from inside the container |
| Git and identity | Host config reaches the container | `dc exec ... git config --show-origin --get user.email`, `git ls-remote origin HEAD` | Same identity, remote answers |
| Editor | Neovim resident workflow works | `dc exec ... nvim --headless "+Lazy! sync" +qa` | No plugin or parser failure |
| Fonts | Nerd Fonts land in a writable path | `fc-list \| grep -i nerd` | Families listed after install |
| Flatpak apps | Each migration keeps working | `flatpak run <app_id>` | App starts and keeps its data |
| Thunderbird profile | Seeded account survives the move | `python3 -m unittest tests.test_thunderbird_profile -v` | Suite green against the new profile root |
| Services | Syncthing runs as a user Quadlet | `systemctl --user status syncthing.service` | Active, restarts bounded |
| Layer quality | Only the justified residual is present | `rpm-ostree status --json \| jq '.deployments[0]'` | Matches the `rpm_ostree_layer` list |
| Derived image (if built) | Signature and origin are real | `bootc status`, `cosign verify` | Single signed image origin, rollback works |

## Repository changes, by phase

| File | Change | Phase |
| --- | --- | --- |
| `tests/data/atomic_targets.yml`, `tests/test_atomic_coverage.py` | The measurement itself | 0, done |
| `docs/nymph-silverblue-containers.md` | This record | 0, done |
| `ansible/inventory/host_vars/<vm>.yml` | `atomic_host: true` for the VM only | 1 |
| `ansible/roles/packages_fedora/tasks/main.yml` | Guard dnf, RPM Fusion, npm and VS Code on `atomic_host` | 1 |
| `ansible/roles/dotfiles_common/tasks/main.yml` | Guard the `bat` package task | 1 |
| `ansible/roles/devcontainer_generator/*` | Build in a container when `atomic_host` | 2 |
| `cmd/devcontainer/profiles.go` | Fill the `go` and `c-cpp` gaps | 2 |
| `ansible/roles/profile_desktop_gnome/tasks/thunderbird.yml` | Flatpak profile root | 4 |
| new `ansible/roles/packages_atomic/` | `community.general.rpm_ostree_pkg` plus reboot reporting, modelled on `profile_aegis` | 3, only if the residual stays |
| `silverblue/recipe.yml` | BlueBuild recipe, kept outside `ansible/` | 3, conditional |
| `AGENTS.md`, `README.md` | Section and validation command, once a phase actually lands | 5 |

During the proof of concept the switch is a host flag (`atomic_host: true`), not a
new inventory axis: one experimental host, fully reversible, zero impact on the
plays that configure ikaros, deadalus, prometheus, atlas and aegis. Promoting
nymph to a real `platform_atomic` group is a phase 5 decision, not a prerequisite.

## Rollback

- `rpm-ostree rollback` reverts a deployment on the atomic host, and
  `bootc switch` back to the previous image reverts a derived one.
- Neither covers the Workstation-to-Silverblue move itself: going back is a
  reinstall. That is precisely why the proof of concept runs in a VM and why
  `/home` must live on its own subvolume or be restorable from backup before any
  real attempt.
- `nymph` is a laptop with real data. A verified backup and a rehearsed restore
  are prerequisites of phase 1, not of phase 5.

## Explicitly out of scope

- Building a full ostree remix with `rpm-ostree compose tree` from the
  workstation-ostree configs. It is possible, it is also a permanent maintenance
  commitment for one laptop, and the derived-image path covers the same need.
- Moving Aegis, Atlas, Prometheus or deadalus to an atomic model. This record is
  about nymph only.
- Changing the shared devcontainer generator behaviour for the other hosts. Any
  change there has to stay valid for Fedora Workstation and WSL.
- Importing or migrating any user data as part of the experiment.

## Validation

```sh
# Measurement (offline, no host touched)
python3 -m unittest tests.test_atomic_coverage -v

# Repository checks, unchanged by this record
ansible-playbook ansible/site.yml --syntax-check
ansible-lint ansible/site.yml
ansible-lint ansible/roles
yamllint ansible/
go -C cmd/devcontainer test ./...

# Phase 1 and later, on the VM
ansible-playbook ansible/site.yml --limit <vm> --check --diff
ansible-playbook ansible/site.yml --limit <vm> --tags dotfiles,gnome,nvim,thunderbird,devcontainer_generator --check --diff

# Host audit, read-only
rpm-ostree status --json
flatpak list --app --columns=application,version
distrobox list
podman ps -a --format '{{.Names}} {{.Image}} {{.Status}}'
```
