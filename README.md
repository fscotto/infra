# Infra — Personal Infrastructure as Code

> **Italian version:** [README.it.md](README.it.md)

This is my Ansible repo for keeping my personal machines and dotfiles in sync. It is the source of truth for packages, services, and user configuration. The setup is meant to stay modular, reproducible, and idempotent without getting too clever.

## Layout

```text
infra/
├── ansible/
│   ├── site.yml
│   ├── inventory/
│   │   ├── hosts.yml
│   │   ├── group_vars/
│   │   └── host_vars/
│   ├── templates/
│   └── roles/
├── dotfiles/
│   ├── common/
│   ├── desktop/
│   ├── fedora/
│   ├── server/
│   ├── workstation/
│   ├── workstation_dev_wsl/
│   └── nymph/
├── scripts/
├── secrets/
├── README.md
└── README.it.md
```

- `ansible/` holds provisioning and host configuration.
- `dotfiles/` holds versioned user configuration.

## Managed machines

The repo currently covers Fedora/GNOME desktops, one Fedora WSL workstation, a Fedora IoT LAN
node, a Rocky Linux 9 server, and a Rocky Linux 9 NAS. Configuration is layered instead of being tied
to host names:

```text
common user environment
+ platform-specific setup
+ role-specific software
+ independently selected desktop
+ host overrides
```

| Host | Platform | Role | Desktop |
| --- | --- | --- | --- |
| `ikaros` | Fedora | Personal workstation | GNOME |
| `nymph` | Fedora | Desktop laptop | GNOME |
| `deadalus` | Fedora WSL | Development workstation | — |
| `aegis` | Fedora IoT | Always-on LAN node | — |
| `prometheus` | Rocky Linux | Server | — |
| `atlas` | Rocky Linux | NAS | — |

```text
ikaros must be boring
nymph is allowed to break
```

`ikaros` is the stable personal Fedora/GNOME desktop. `nymph` is the laptop and a clone of `ikaros`: both take their configuration from the `role_personal_workstation` and `desktop_gnome` group vars, and `host_vars` holds only real differences. Only `ikaros` is an SSH server; `nymph` is client only. The legacy `void` and `desktop` groups are compatibility parents; the main axes are `platform_*`, `role_*`, and `desktop_*`.

The ChatGPT desktop app is retired: `chatgpt_desktop_uninstall_enabled` is
selected in `ansible/inventory/group_vars/fedora.yml`, so the official RPM
package, OpenAI's managed repository, and its signing key converge away on
`ikaros` and `nymph`. GNOME favorites and user data are untouched; flip the
lifecycle flags to install it again.

## Deferred planned node: Cerberus

`cerberus` is a **postponed** management-plane node, pending the physical setup
of the office in the new house. It is not yet an inventory host and no role or
playbook targets it.

The planned hardware is a Lenovo ThinkCentre M700 Tiny (Intel Core i3-6100T,
8 GB RAM, and a 256 GB SSD) with native 1 Gbps Ethernet. It will share Ikaros'
monitor and peripherals through a multi-input KVM switch, using a passive
DisplayPort-to-HDMI cable for its video connection. Fedora Sericea, the
immutable Fedora variant with the Sway Wayland compositor, is the intended
operating system.

Cerberus will be an isolated management plane: Ansible will run from a
dedicated Toolbox environment to provision the future `uranus` cluster, rather
than from Ikaros or an unmanaged host. Its rootless Podman observability stack
will run Grafana, Prometheus, and Loki. The local SSD is the hot tier and
retains metrics and logs for 30 days; scheduled exports will place older
historical data on an NFS-mounted Atlas dataset as the cold tier. The detailed,
implementation-gated plan is maintained in `AGENTS.md`.

## Desktop profiles

- `ikaros`: stable Fedora Workstation + GNOME desktop.
- `nymph`: Fedora Workstation + GNOME laptop.
- Void desktops stay available as reusable future profiles through `platform_void + graphical_desktop`.

Void uses `desktop_environment: minimal`. Sway is the normal session; add a host to `desktop_niri` to select Niri. GNOME is only handled on Fedora through `desktop_gnome`.

The desktop setup includes shared desktop dotfiles, Sway/Niri support for future Void hosts, `emptty`, `turnstile` user services, a stable ssh-agent socket at `~/.local/state/ssh-agent/socket`, Emacs authoring config, tmux bootstrapped through TPM, Flatpak, GNOME Keyring, Udiskie, and `kanshi` for Sway multi-monitor setups.

Void package buckets stay separate on purpose:

- `void_packages_base`: system runtime and services.
- `desktop_common_packages`: shared GUI infrastructure.
- `desktop_minimal_packages`: GTK applications and `emptty`.
- `desktop_sway_packages`: Sway-only binaries.

## Workstation

`deadalus` is the only workstation target. It is Fedora running in WSL on the Windows machine with the same name. Flatpak and Snap are explicitly kept out of this profile.

The workstation receives two layers:

- Fedora development setup through `workstation_dev_fedora`.
- WSL setup with `systemd` through `workstation_dev_wsl`.

That gives it Fedora packages through DNF, Docker from the official repository, shared workstation dotfiles and templates, tmux helpers, and WSL systemd configuration. Windows applications are installed manually; the WSL profile does not manage Python remoting components for them.

### WSL workflow

1. Start Fedora WSL once and finish creating the Linux user.
2. Install Ansible inside Fedora WSL.
3. Run the playbook from that distribution with `--limit deadalus`.
4. Use Windows-side VS Code with Remote WSL, Remote SSH, and Dev Containers if wanted.

## Server

The public service domain transition to `fscotto.co`, Gitea canonical URL
management, and remaining DuckDNS retirement steps are documented in
[`docs/domain-fscotto-co.md`](docs/domain-fscotto-co.md).

`prometheus` is the Rocky Linux 9 server. It has no graphical environment and gets server-specific
dotfiles and templates. The profile does not transfer application data, update DNS, or perform an
implicit service cutover.

The server profile installs platform-specific packages, Podman and podman-compose, declared systemd
services, and firewalld. Nginx Proxy Manager runs as the rootful `prometheus-npm.service` Quadlet.
On 2026-10-03 the operator-approved opt-in cleanup removed old Gitea, Navidrome and PostgreSQL
data/images, empty legacy directories, the Gitea final-export helper and the Compose rollback files.
The migrated services stay on Atlas. `server_legacy_stack_retired: true` prevents normal runs from
recreating retired files. Data deletion requires `--tags server_legacy_cleanup` and
`-e server_legacy_cleanup=true`; image-only cleanup has its own `server_image_cleanup` tag and flag.
Active NPM resources and existing backup archives remain preserved.
The post-cleanup export/pull and isolated SQLite restore passed; the first unattended cycle remains
pending. Evidence and recovery boundaries:
[`docs/prometheus-npm-quadlet.md`](docs/prometheus-npm-quadlet.md).


Firewalld enables SSH, Cockpit (`9090/tcp`), HTTP and HTTPS. Nginx Proxy Manager publishes only
`80/tcp` and `443/tcp`; its administration interface is bound to `127.0.0.1:81` and can be reached
from Ikaros or Nymph with the `npm-tunnel` Bash alias. Nextcloud remains disabled and the profile
does not provision any `/srv/nextcloud` directories.

NPM remains managed only by `profile_server`. Its WireGuard peer is Aegis (`10.0.0.2`), which forwards
selected requests to LAN addresses and source-NATs them so no static route is required on the router.
Use an Atlas LAN address for any current NAS-backed upstream; when Uranus receives its VIP, add that VIP
to Prometheus' Aegis peer `AllowedIPs` and declare the corresponding proxy target separately.

Server identity comes from `server_username`, `server_user_group`, and `server_user_home` in `ansible/inventory/group_vars/server.yml`. `server_username` defaults to `username`, but it can be overridden, for example:

```bash
ansible-playbook ansible/site.yml --limit prometheus -e server_username=myuser
ansible-playbook ansible/site.yml --limit prometheus \
  -e server_username=myuser -e server_user_group=mygroup \
  -e server_user_home=/srv/myuser
```

The target must already provide `server_username` with local sudo access.
Prometheus authorizes its declared SSH public keys through separate files below
`~/.ssh/authorized_keys.d/`, while `sshd` is configured to read those files directly.

### DuckDNS retirement

DuckDNS support has been removed from the server profile: no tasks, templates,
variables or enablement flags remain. Prometheus uses its static IP and `fscotto.co`.
The local updater, log and cron job were already removed. The external DuckDNS
name/account and existing encrypted token remain untouched for possible future use.

## DNS Filter

`aegis` is a Raspberry Pi 4 running Fedora IoT. Generate Ignition from
`ansible/bootstrap/aegis.bu` with the included Podman/Butane helper, then write the SD card with
`arm-image-installer`, which the playbook does not install (`sudo dnf install arm-image-installer`):

```bash
ansible/bootstrap/generate-aegis-ign.sh --write IMAGE DEVICE
```

The controller manages it remotely as `pi@aegis`; unlike local desktop profiles, Aegis is
intentionally an SSH inventory target. `profile_aegis` manages a rootful Podman Quadlet for AdGuard
Home, its persistent data under `/var/lib`, the Podman auto-update timer, LAN-restricted
firewalld rules, SSH key-only access for `pi`, the `nfs-utils` and `wireguard-tools` rpm-ostree layers,
and `wake-ikaros`. `wireguard_overlay` makes Aegis the internal endpoint and LAN gateway for Prometheus:
it enables persistent IPv4 forwarding, installs a scoped WireGuard-to-LAN firewalld policy, and source-NATs
forwarded tunnel traffic so the router needs no static route. A new layered package deployment requires a manual reboot; the
role reports this condition but never reboots Aegis automatically. Set the host-local
`aegis_lan_subnet`, `aegis_adguard_web_port`, and `aegis_network_connection_uuid` values before
applying it. The playbook permits
AdGuard Home HTTP on port `80`; the initial wizard port `3000` is intentionally unmanaged and must be
opened and closed manually during initial setup. The profile disables the local systemd-resolved DNS
stub and points `/etc/resolv.conf` to its full resolver data, freeing port 53 for AdGuard. LAN clients
may use AdGuard on Aegis, while Aegis itself uses the independent upstream DNS declared by
`aegis_host_dns_servers`; this prevents Greenboot from depending on the AdGuard container during
startup. Reboot Aegis after changing its NetworkManager DNS profile. iCloudPD was retired from Aegis;
the Aegis role no longer contains iCloudPD tasks. Atlas iCloudPD config is Vault-backed; MFA is manual.

New Aegis images create the `admin` account in Butane. Before configuring a newly imaged node, run its
first playbook execution with `-e ansible_user=admin`; the SSH hardening role then permits that same
account. Keep the inventory on `pi` until the existing node has been replaced.

Validate the profile before deployment:

```bash
ANSIBLE_LOCAL_TEMP=/tmp/ansible-local \
ansible-playbook ansible/site.yml --limit aegis --check --diff --ask-become-pass
```

Apply only the independent host DNS configuration, then reboot Aegis manually:

```bash
ANSIBLE_LOCAL_TEMP=/tmp/ansible-local \
ansible-playbook ansible/site.yml --limit aegis --tags dns --ask-become-pass
```

Layer the Aegis NFS and WireGuard client tools independently, then reboot Aegis manually when the role reports
that the new deployment is ready:

```bash
ANSIBLE_LOCAL_TEMP=/tmp/ansible-local \
ansible-playbook ansible/site.yml --limit aegis --tags nfs --ask-become-pass
```

## NAS

`atlas` is a Rocky Linux 9 NAS reached through SSH. Normally its pool already exists and the profile
only manages child datasets. A one-time RAIDZ2 bootstrap is available only with explicit confirmation
(`atlas_create_pool=true`) and exactly four verified `/dev/disk/by-id/...` paths in `atlas_zpool_disks`.
It never partitions, forces, destroys, rolls back, or changes the vdev layout of an existing pool. Linux
clients use NFSv4 and Windows/WSL clients use SMB; both are restricted to the configured LAN.

For the first run, provide `vault_atlas_admin_password_hash`, `vault_atlas_samba_password`, and
`vault_atlas_immich_db_password`. Bootstrap the host through its
existing administrator. The explicit pool gate is safe to repeat: the role creates the RAIDZ2 pool only when
it is absent. Atlas no longer participates in the WireGuard overlay; its old interface is retired manually only after
Prometheus and Aegis have completed the replacement handshake.

`vault_atlas_admin_password_hash` must be an `/etc/shadow`-compatible hash, not a clear-text
Cockpit password. Subsequent runs use `atlas_admin_username`. Atlas declares storage, sharing, and its
LAN firewall rules enabled. Before the first apply, check the existing pool and mountpoints, LAN subnet,
and active firewalld zone. `atlas_manage_media_stack` remains disabled until `/dev/dri`, the container
paths, and the Immich database secret are validated. Atlas reads its declared SSH public keys from
separate files below `~/.ssh/authorized_keys.d/`.

With storage management enabled, Atlas creates the complete dataset hierarchy below the existing or
explicitly bootstrapped `zpool`: SMB-shared `archive`, private `services/data` with separate
`services/data/navidrome` and `services/data/syncthing` application datasets, `media`, `media/music`,
`media/photobook`, and `backup/hosts/prometheus`. Application/archive datasets use `zstd`, while media,
Syncthing, and host-backup datasets use `lz4`; `backup` has a `500G` reservation covering its descendants.
Atlas enforces targeted SELinux persistently and reports, without initiating, any reboot required to activate it. It assigns its primary LAN interface explicitly to the managed firewalld zone and applies persistent kernel network hardening: redirects and source routes are rejected, martians logged, reverse-path filtering remains loose for WireGuard, and IPv4 forwarding is disabled. SSH permits only the declared administrator using public-key authentication; root login, passwords,
agent and remote forwarding are disabled, while local forwarding remains available for private administrative tunnels. SMB3 exposes `Archive` only to the configured Vault-backed
Samba accounts on encrypted, signed SMB3 over TCP/445 only and admits the configured LAN without host-specific
exclusions. NFSv4 exports only `media/photobook` to the configured Aegis IP over TCP/2049, using
`all_squash` with anonymous UID/GID `1100`.

The `immich` system account is fixed to UID/GID `1100`, has no login shell or `wheel` membership, and
receives `video` and `render` access. The rootful Immich Server, ML, Redis-compatible cache, PostgreSQL,
and NPM Quadlets share one Podman network. Immich runs as `1100:1100`; Server and ML receive `/dev/dri`,
and Photobook is mounted read-only at `/external/photobook`. NPM publishes ports `80` and `443`; its
administration interface remains restricted to `127.0.0.1:81` for SSH-tunnel access.

Atlas temporarily hosts rootless Navidrome and Syncthing until Uranus replaces them. They bind only to
Atlas' LAN address (`192.168.178.55`); WireGuard remains exclusively between Prometheus (`10.0.0.1`)
and Aegis (`10.0.0.2`). Their state is initialized ex novo in `/zpool/services/data/navidrome` and
`/zpool/services/data/syncthing`; no source application state is migrated. The music library at
`/zpool/media/music` was populated separately from `/zpool/archive/Music` on 2026-09-30;
Navidrome completed its library scan. The rootless `atlas-music-sync.timer` copies new and changed
files daily at 00:45 Europe/Rome, without deleting destination-only files. Both ZFS datasets must
be mounted. Its first scheduled run succeeded on 2026-10-02. Some source playlists still contain
obsolete Windows paths.

The Gitea move from Prometheus to Atlas is tracked in
[`docs/atlas-gitea-migration.md`](docs/atlas-gitea-migration.md). The final consistent copy runs in
Atlas' dedicated dataset under `admin`'s rootless user Quadlet. Its pinned derived image uses an
internal Unix user named `gitea` (UID/GID 1000), while clone URLs keep `git@`. NPM remains on Prometheus and the primary
public HTTPS route serves Atlas. Public SSH/2222 authenticates the `ikaros` key and serves
`git ls-remote`; the operator also confirmed SSH pull and push. HTTPS login and Git writes were
confirmed on 2026-10-03. The old Gitea data remains on Prometheus, but its container
is absent from the desired stack.

The separate `wireguard_overlay` role manages `wg0` between Prometheus (`10.0.0.1`) and Aegis
(`10.0.0.2`), generating private keys once on their respective hosts and exchanging only public keys
through Ansible. Prometheus alone opens `51820/udp`. Aegis forwards only the declared overlay-to-LAN
traffic and source-NATs it, so Atlas and future Uranus nodes require neither a VPN interface nor a router
static route. Atlas permits Navidrome (`4533/tcp`) and the Syncthing GUI (`8384/tcp`) only from Aegis;
Syncthing native ports are limited to the LAN. Configure NPM manually with
`http://192.168.178.55:4533` and `http://192.168.178.55:8384` after the services are healthy.
Prometheus' peer includes the LAN subnet in `AllowedIPs`; add the Uranus VIP there when it exists.
When the WireGuard zone is created, Ansible reloads firewalld and immediately reloads Prometheus'
rootful Podman networks so the existing proxy stack retains container DNS and connectivity.

Validate the gateway with:

```bash
ANSIBLE_LOCAL_TEMP=/tmp/ansible-local \
ansible-playbook ansible/site.yml --limit prometheus,aegis --tags wireguard --check --diff
```

The first real WireGuard run must include both peers. If Fedora IoT has just layered `wireguard-tools`,
reboot Aegis manually and rerun the command without `--check`; the role then waits for a real peer
handshake.

Atlas declares recursive, systemd-timed ZFS snapshots for the complete pool hierarchy: 24 hourly
snapshots at minute 05, 30 daily snapshots at 00:15, 8 weekly snapshots on Sunday at 01:00, and 12
monthly snapshots on the first day at 02:00. The retention helper prunes only snapshots carrying its
managed `atlas-auto` prefix and never rolls back a dataset. The OpenZFS monthly scrub timer is scheduled
for the first Sunday at 03:00; the conflicting weekly scrub timer is disabled explicitly. The first recursive
hourly snapshot completed successfully on Atlas, and scheduled retention pruning was observed on
2026-09-30. The first monthly scrub still awaits runtime evidence. Validate this layer independently with:

```bash
ANSIBLE_LOCAL_TEMP=/tmp/ansible-local \
ansible-playbook ansible/site.yml --limit atlas --tags snapshots,scrub --check --diff
```

Atlas also declares an encrypted Borg backup to the dedicated Hetzner Storage Box sub-account
`u660064-sub1`. The repository is the sub-account-relative `./borg-data` path and uses the explicitly
selected remote Borg 1.4 binary over SSH port 23. The ED25519 server key is pinned; a dedicated client
key is generated for the locked, non-login `borg` system account, and its private half never leaves
`/etc/atlas-borg`. The account has no sudo or supplementary groups and owns only its SSH identity,
passphrase, cache, and Borg state. Borg receives its passphrase through a mode `0600` file rendered from
`vault_atlas_borg_passphrase`.

The daily backup starts at 04:30 with up to 30 minutes of randomized delay. It creates a temporary,
recursive ZFS snapshot and reconstructs every dataset below `/zpool` as a read-only bind-mounted tree,
so parent and child datasets enter one consistent Borg archive. The wrapper recursively unmounts its
private source tree; a narrowly scoped `ExecStopPost` helper removes any remaining host-namespace ZFS
snapshot mounts and the named temporary snapshot after the backup process exits. Only the root wrapper
performs snapshot and mount operations; it launches the Borg client as `borg` with temporary read-search
capability and no ZFS, sudo, or pool-management privileges. Borg retains 30 daily, 8 weekly, and 12
monthly archives, then compacts the standard
read-write repository. A full metadata and repository check runs as `borg` on the fifteenth day of each
month at 06:00. Both operations use a common lock, journal logging, and bounded systemd retries.
New backup runs also log the create phase and a compact progress line at most once per minute: an
**estimated** percentage, dataset, files processed, and original/compressed/deduplicated bytes. The
denominator is the summed ZFS `logicalreferenced` size of the backup's own recursive snapshot, not a
Borg-reported total: the estimate can exceed 100% and does not cover retention, compaction, or checks.
Progress lines omit individual filenames; warnings may still name affected files.
Follow the current run with
`sudo journalctl -fu atlas-borg-backup.service` on Atlas; changes to the helper do not alter a run
already in progress.

Initial activation remains explicit:

1. Add a strong unique `vault_atlas_borg_passphrase` with `ansible-vault edit secrets/vault.yml`.
2. Generate and display only the dedicated public key with
   `ansible-playbook ansible/site.yml --limit atlas --tags borg_key`.
3. Install that public key in the Hetzner sub-account, then apply with
   `ansible-playbook ansible/site.yml --limit atlas --tags packages,borg`.
4. Copy the ignored `secrets/recovery/atlas-borg-repokey.export` file to genuinely offline storage.
   The controller-side copy is not an offline backup by itself.

The role initializes only the missing `repokey` repository and never accepts an unpinned host key or
password authentication. It does not start the first backup manually. Validate the rendered state with:

```bash
ANSIBLE_LOCAL_TEMP=/tmp/ansible-local \
ansible-playbook ansible/site.yml --limit atlas --tags packages,borg --check --diff
```

Atlas runtime activation is complete: the initial backup and repository check succeeded, a full restore
to a temporary directory was validated against the live `Archive` tree, the recovery-key export was copied
to offline storage, and the temporary snapshot and bind mounts were cleaned up.
The populated-pool archive on 2026-09-29 took 1 h 32 min for 2.18 TB original / 2.04 TB compressed
data, with a 13.49 GB deduplicated archive size. Retention and compaction succeeded, but a
`RuntimeDirectory` permission error prevented post-exit snapshot cleanup. After correction, the
2026-09-30 incremental archive completed in about 22 seconds, removed the stale and current temporary
snapshots, and ended with service status 0. The monitor reported 37% Storage Box quota used. These
observations do not predict the duration or compression ratio of future runs.
On 2026-09-25 a separate ZFS restore smoke test copied a small file from an automatic daily
`zpool/archive` snapshot to `/var/tmp`, then confirmed matching contents, ownership, mode, mtime and
POSIX ACL. The temporary copy and on-demand snapshot mount were removed; Borg kept running. This
does not validate a full dataset recovery.

The offline USB backup is deployed as a manual-only service (`atlas_manage_usb_backup: true`):
Ansible never formats, unlocks, mounts, backs up to, or schedules the disk. Atlas' existing USB disk was verified
read-only on 2026-09-23 as LUKS UUID `577b3c43-ea37-4611-81a9-39d555cdfbd4`, containing ext4 UUID
`758e2d2e-a427-4797-aad9-39c3a9f17c7e` through mapper `zpool-backup`. It was mounted at
`/mnt/zpool-backup` at inspection time. The service deliberately requires the verified mapper to be
**not mounted** before starting. When necessary, `systemd-ask-password` requests the LUKS passphrase
through the `systemctl start` password agent; it is piped directly to `cryptsetup` without saving it,
passing it as a command argument, or caching it. The service then mounts the disk privately, takes a recursive ZFS snapshot,
copies every dataset to a versioned `atlas/snapshots/<timestamp>/` directory using `rsync --link-dest`,
verifies the result with a checksum-based dry run, atomically updates `atlas/latest`, unmounts and closes
LUKS. A failed run never replaces `latest` or removes an earlier complete version. Borg and the USB
backup may run concurrently from separate snapshots; both reading the same pool can reduce throughput.
The USB copy preserves ACLs but not generic extended attributes; `security.selinux` is also intentionally
excluded because the target SELinux policy must recreate labels during a restore. Do not restore data into
service paths without relabeling. After restoring an explicit dataset path, apply its destination policy with:

```bash
ansible-playbook ansible/site.yml --limit atlas --tags restorecon \
  -e '{"atlas_restorecon_paths":["/zpool/archive"]}'
```

The task accepts only paths below the Atlas pool mount root, runs `restorecon -RFv` only for the paths
provided at invocation, and is otherwise a no-op. It must not be used on the whole pool during routine runs.
Old USB versions are not pruned automatically, to avoid deleting the only offline
copy without an explicitly chosen retention policy; capacity checks include an estimated transfer size
and a 10 GiB free-space reserve. The disk must be physically disconnected after a successful backup
to make the copy offline.

To check the USB backup and reminder configuration without starting a backup, run:

```bash
ANSIBLE_LOCAL_TEMP=/tmp/ansible-local \
ansible-playbook ansible/site.yml --limit atlas --tags usb_backup,usb_reminder --check --diff
```

To validate a planned, explicit post-restore relabel operation without changing labels, run:

```bash
ansible-playbook ansible/site.yml --limit atlas --tags restorecon --check \
  -e '{"atlas_restorecon_paths":["/zpool/archive"]}'
```

Before the first **manual** service start, safely unmount the currently mounted
`/mnt/zpool-backup`; never run it on an arbitrary mounted disk. Future starts
can begin with the mapper closed: `sudo systemctl start atlas-usb-backup.service` prompts for the
passphrase interactively and then performs the backup. Neither the LUKS password nor a key file belongs
in Ansible. Inspect the run with
`sudo journalctl -fu atlas-usb-backup.service`. There is intentionally no timer. Independently test a
read-only mount and restore from `atlas/latest` into an empty temporary directory before marking the
USB recovery path complete. Only `atlas-usb-reminder.timer` is enabled, for the first Saturday of each
month at 10:00 Europe/Rome. Its warning notification uses the existing 45Drives Houston notifier.
A manual test confirmed a notification in 45Drives Alerts, **not** an email. The reminder service log
reports notification submission, not email delivery; the role does not depend on SMTP/OAuth settings.
The reminder never starts the backup. Check its schedule with
`systemctl list-timers atlas-usb-reminder.timer` and the result in 45Drives Alerts.
The timer was verified active with its first scheduled run at 2026-10-03 10:00 CEST. No email
delivery is claimed.
The first manual USB attempt on 2026-09-23 did not complete: rsync was denied while removing
`security.selinux` on the USB filesystem, then the interrupted service left its recursive
`atlas-usb-20260923T185748Z-2469168` snapshot and the `zpool-backup` LUKS mapper open. The
rsync xattr filter was deployed afterward. The incomplete USB directory was absent on inspection;
the exact failed snapshot was removed, the verified and unmounted mapper closed, and the service
failed state cleared. A final check found no remnant snapshot, mount, mapper, or staging directory.
The failed attempt was not a valid backup, and no USB restore had been tested at that point.
On 2026-09-24 a later run reported a checksum-verified, published USB version and closed the LUKS
mapper, but the service failed while destroying its temporary ZFS snapshot: OpenZFS still had
on-demand `.zfs/snapshot` mounts open in the host namespace. Those exact temporary snapshots were
unmounted normally and removed; no force or rollback was used. The backup service now records its
snapshot name and runs a narrowly scoped `ExecStopPost` cleanup after the private backup process
exits. The cleanup helper was tested with a disposable recursive snapshot and an active snapshot
mount. A complete run on 2026-09-24 later checksum-verified and published a new USB version; the
service ended successfully, the LUKS mapper closed, no temporary USB snapshot remained, and the pool
was healthy. On 2026-09-25 an independent restore test opened the configured USB disk read-only, mounted
ext4 with `ro,noload`, restored a 5,707,945-byte file from the published `atlas/latest` version to an
empty `/var/tmp` directory, and matched its content, owner, mode, size, mtime, and POSIX ACL against
the USB source. The test removed its temporary copy and mount, closed the LUKS mapper, and left the
pool healthy while Borg continued running. This is a file-level recovery smoke test, not a full dataset
or disaster-recovery exercise.

Atlas health monitoring runs every 30 minutes through `atlas-health-monitor.timer`. Its read-only probes
check pool/vdev state and errors, scrub/resilver status, four pool disks and the system NVMe via SMART,
disk and CPU temperatures, system/pool/snapshot space, local `zpool/backup` growth, and the Hetzner
Storage Box quota via `df -m` over the dedicated `borg` account's pinned-key SSH connection. The remote
query never opens the Borg repository or its lock. Growth alerts compare against a roughly 24-hour
baseline and therefore begin only after enough samples exist. The monitor also checks
maintenance/backup timer activation and freshness; systemd `OnFailure` hooks report snapshot,
scrub, Borg, USB, reminder, and monitoring services when they enter the failed state. An ongoing
Borg run is never restarted by the monitor; only a run exceeding 14 days raises a warning.
Thresholds and stable disk paths are declared in Atlas host variables. Alerts use the existing 45Drives
Houston notifier and repeated issues are deduplicated; **email delivery is not verified**. The
2026-09-25 live probe found no issues and a labelled test notification was submitted. On 2026-09-30
the monitor reported zero issues and 37% Storage Box quota used. The failed-job hook now passes the
literal systemd unit name; its expansion was verified without sending a false failure notification.

```bash
ansible-playbook ansible/site.yml --limit atlas --tags monitoring --check --diff
sudo /usr/local/libexec/atlas-health-monitor --dry-run
sudo journalctl -u atlas-health-monitor.service -n 100 --no-pager
systemctl list-timers atlas-health-monitor.timer
```

`--dry-run` sends no alerts and does not change monitor state. A real check is
`sudo systemctl start atlas-health-monitor.service`; do not start the backup services merely to test
monitoring. For a labelled 45Drives Alerts delivery test, use
`sudo /usr/local/libexec/atlas-health-monitor --test-notification`.

### Atlas systemd timers

All ten managed timers below are enabled. Times are local to Atlas (`Europe/Rome`); Borg and monitoring
add the indicated randomized delay. Every timer has `Persistent=true`, so a missed calendar run is
scheduled after the timer becomes active again.

| Timer | Schedule (`OnCalendar`) | Action |
| --- | --- | --- |
| `atlas-zfs-snapshot-hourly.timer` | `*-*-* *:05:00` — every hour at :05 | Recursive hourly snapshot and retention |
| `atlas-zfs-snapshot-daily.timer` | `*-*-* 00:15:00` — daily at 00:15 | Recursive daily snapshot and retention |
| `atlas-zfs-snapshot-weekly.timer` | `Sun *-*-* 01:00:00` — Sunday at 01:00 | Recursive weekly snapshot and retention |
| `atlas-zfs-snapshot-monthly.timer` | `*-*-01 02:00:00` — first day of the month at 02:00 | Recursive monthly snapshot and retention |
| `zfs-scrub-monthly@zpool.timer` | `Sun *-*-01..07 03:00:00` — first Sunday at 03:00 | ZFS scrub |
| `atlas-borg-backup.timer` | `*-*-* 04:30:00` — daily at 04:30, plus 0–30 min random delay | Encrypted offsite backup |
| `atlas-borg-check.timer` | `*-*-15 06:00:00` — 15th of the month at 06:00, plus 0–30 min random delay | Borg repository check |
| `atlas-usb-reminder.timer` | `Sat *-*-01..07 10:00:00 Europe/Rome` — first Saturday at 10:00 | 45Drives Alerts reminder only |
| `atlas-health-monitor.timer` | `*:0/30` — every half-hour, plus 0–5 min random delay | Read-only health checks |
| `atlas-prometheus-pull.timer` | `*-*-* 03:00:00 Europe/Rome` — daily at 03:00 | Pull and verify the prepared Prometheus backup |

`atlas-usb-backup.service` has **no timer**: the encrypted USB backup must be started manually.
The vendor's `zfs-scrub-weekly@zpool.timer` is intentionally disabled in favor of the monthly scrub.
The Prometheus export timer runs at 02:00 Europe/Rome. Its first scheduled export and Atlas pull
passed on 2026-10-01; a manual post-NPM-Quadlet export, pull, and temporary restore passed on
2026-10-03. The first scheduled cycle after that cutover remains to be observed. While a
Borg backup is still running, `systemctl list-timers` may show `-` for its next trigger; this does not
mean the timer has been disabled. Inspect the current schedule on Atlas with
`systemctl list-timers --all`.

A temporary Nextcloud deployment on Atlas is also planned before Uranus: it requires separately
declared persistent application, database, and cache storage, Vault-backed credentials, NPM-only
publishing through Aegis, and defined backup, upgrade, and eventual migration procedures. Do not deploy
it before the data-protection checklist is complete.

Atlas is the declared iCloud photo-ingestion host. Ansible manages the rootless Quadlet, a private
Vault-backed `icloudpd.conf`, photos under `/zpool/archive/Pictures/iCloudPD`, and separate state in
`zpool/services/data/icloudpd`. The service was started manually; Ansible does not enable automatic
startup or manage the password and MFA keyring. The operator initialized MFA interactively; on
2026-10-03 the initial photo/video download completed. Aegis iCloudPD, including its service data,
has been removed and verified; the Aegis role no longer manages it. Backup/restore and SMB access
for the new data remain unverified. The Photobook NFS export remains untouched. See
[`docs/atlas-icloudpd-migration.md`](docs/atlas-icloudpd-migration.md).

The first scheduled Prometheus backup runs and production-size disaster-recovery tests remain follow-up work. The prioritized
operational backlog is kept in `AGENTS.md`.

Priority 2 procedures and decisions are recorded in
[`docs/atlas-recovery.md`](docs/atlas-recovery.md),
[`docs/atlas-updates.md`](docs/atlas-updates.md), and
[`docs/atlas-sharing-decision.md`](docs/atlas-sharing-decision.md).
The provisional Atlas recovery objectives are RPO 24 hours and RTO 72 hours;
an isolated small-VM OS rebuild, pool import, Ansible reapplication, and
snapshot restore passed, but full-size recovery time is unmeasured. `Archive` (SMB) and
`photobook` (NFS) remain deliberately separate.
The Prometheus pull architecture and manual export/pull/restore evidence are in
[`docs/prometheus-backup.md`](docs/prometheus-backup.md). Both daily timers are
enabled; their first scheduled runs remain to be verified.

## How layering works

A host can intentionally belong to more than one inventory group. The final configuration is the combination of the host and its groups, not a one-host/one-play mapping.

```text
common configuration
+ platform configuration
+ role configuration
+ desktop configuration
+ host overrides
```

Current examples:

```text
ikaros   -> common + platform_fedora + role_personal_workstation + graphical_desktop + desktop_gnome + ikaros
nymph    -> common + platform_fedora + role_personal_workstation + graphical_desktop + desktop_gnome + nymph
deadalus -> common + platform_fedora + workstation_dev_fedora + workstation_dev_wsl + deadalus
```

This keeps shared configuration reusable, lets host overrides stay small, and leaves the Void desktop profile ready for a future host using `platform_void + graphical_desktop + desktop_sway`.

Emacs is enabled on Fedora/GNOME and workstation profiles. `dotfiles_common` deploys the canonical authoring setup, including `~/Org/`, versioned templates, and PDF/HTML/Markdown/DOCX/ODT export support. It also has minimal Rust support: syntax highlighting, completion and diagnostics from `rust-analyzer`. The Rust toolchain is not installed on the host: it runs in the devcontainer of each project (`C-c d`, see `docs/project-devcontainers.md`). To turn it on temporarily elsewhere:

```bash
ansible-playbook ansible/site.yml --limit <host> --tags emacs -e emacs_enabled=true
```

## AI coding agents

The shared npm-managed agents are OpenCode, Claude Code, Codex, Gemini CLI, and
GitHub Copilot; IBM Bob is also managed on Fedora workstations. Codex Relay is installed
only on `ikaros`. On WSL (`deadalus`), Claude Code is the only installed coding agent. Each agent has its own lifecycle flags in
`ansible/inventory/group_vars/all.yml`, so one agent can be installed,
configured, or removed without affecting the others:

```yaml
ai_agents:
  opencode:
    npm_package: "@opencode/cli"
    install_enabled: true
    deploy_enabled: true
    uninstall_enabled: false
```

Installation uses the npm `latest` state; deployment copies/renders only the
configuration belonging to each enabled agent. Removal deletes only the selected
managed npm package or, for IBM Bob, `/usr/local/bin/bob`; it preserves dotfiles,
instructions, credentials, and user data. Installation and removal are mutually
exclusive per agent: the playbook fails before making changes when both flags are
true for the same agent. Servers set `ai_agents: {}` and therefore manage none.

On `ikaros` and `nymph`, Codex, Gemini CLI and Cline are selected for removal through `role_personal_workstation`;
`~/.codex`, `~/.gemini`, `~/.cline` and `~/.agents` are left in place.

On WSL (`deadalus`), Claude Code, Codex and the Cline CLI are installed through
`profile_workstation_dev_common`. Every other managed coding agent is disabled through
host overrides and its managed npm package or `bob` binary is selected for removal.
`cline_deploy_enabled: true` also keeps Cline's cross-tool AGENTS pointer, global rules,
and shared `~/.config/ai` context deployed on the WSL host for the ecaas/cdp devcontainers.
Existing configuration, credentials, and user data are left untouched.

The shared agent context is centralized in `dotfiles/common/.config/ai/` and
deployed to `~/.config/ai/` for every enabled agent: `bootstrap.md` (operating
context), `AGENTS.md` (task-specific file dispatcher), plus `knowledge/`,
`rules/`, and `patterns/`. Each agent is wired to it: OpenCode through the
`instructions` array in `opencode.json`, Codex through `model_instructions_file`
plus the global `~/.codex/AGENTS.md`, Gemini CLI through its settings context
files, Claude Code through the `@` imports in `~/.claude/CLAUDE.md`, and Cline
through both the cross-tool `~/.agents/AGENTS.md` pointer and the always-on
global rule `~/.cline/rules/ai-context.md`, which binds `bootstrap.md`, the
dispatcher, the safety directives, and the distilled ChatGPT knowledge under
`memory/chatgpt/` (both deployed with `cline_deploy_enabled: true`). Cline
shows the rule in its Rules panel as `global:ai-context`, where it can be
toggled per project.

ChatGPT conversation memory lives in
`dotfiles/common/.config/ai/memory/chatgpt/`: one Markdown transcript per
conversation, a generated `INDEX.md`, and topic-distilled knowledge files under
`memory/chatgpt/knowledge/` that agents load through the dispatcher. Regenerate
it incrementally from an official ChatGPT data export with:

```bash
python3 scripts/chatgpt_export_to_memory.py --export-dir ~/Downloads/<export>
```

Binary and personal assets (PDFs, images) are deliberately not imported;
textual ones are copied under `memory/chatgpt/assets/`. Non-technical personal
conversations are excluded from import by a privacy blocklist in the script,
which also prunes any previously imported copy.

The `opencode-mobile` npm package is no longer installed on managed hosts: its
agent entry sets `install_enabled: false` and `uninstall_enabled: true`, so the
playbook removes the managed package. The plugin declaration and `/mobile`
command are still deployed with the OpenCode dotfiles, and pairing and
connectivity remain manual; see the [upstream instructions](https://github.com/doza62/opencode-mobile#readme).
The plugin only supports OpenCode 1.x: OpenCode 2.x reports a load failure in its log and goes on without it.

On `ikaros` and `nymph` the agents and the Dev Container CLI use Homebrew's Node. Their global
packages go in `/home/linuxbrew/.linuxbrew`, which belongs to the user (`fedora_npm_*` in
`ansible/inventory/group_vars/desktop_gnome.yml`), so `npm install --global` needs no `sudo`.
Other hosts keep root's global packages.

Run a focused dry run with:

```bash
ansible-playbook ansible/site.yml --limit ikaros --tags ai_agents --check --diff
ansible-playbook ansible/site.yml --limit deadalus --tags ai_agents --check --diff
```

To preview removal, set `install_enabled: false` and `uninstall_enabled: true`
only in the entry for the agent being removed, then run:

```bash
ansible-playbook ansible/site.yml --limit deadalus --tags ai_agents --check --diff
```

### AI desktop applications

The same lifecycle-flag pattern manages the Fedora desktop applications
through `ai_desktop_apps` in `ansible/inventory/group_vars/fedora.yml`, applied by a
single looped task file (`packages_fedora/tasks/ai_desktop_app.yml`). Each entry
describes a signed `repo` or a checksum-verified `rpm` download; adding an app
means adding an entry, not a task file.
`chatgpt_desktop`, `opencode_desktop` and `cline_desktop` each expose
`install_enabled` and `uninstall_enabled`, and the common pre-task rejects
both being true for the same app. ChatGPT desktop and Cline Desktop are retired with removal
selected (Cline through `desktop_gnome` group vars), and OpenCode Desktop
keeps removal selected because Cline replaced it.

Removal deletes only what the playbook manages — the installed RPM package,
ChatGPT's managed repository and signing key, and every cached download — and
leaves GNOME favorites, user data, and the npm-managed CLI counterparts
untouched. To switch an app between installed and removed, flip exactly one
of its lifecycle flags, then preview with:

```bash
ansible-playbook ansible/site.yml --limit ikaros --tags chatgpt,opencode_desktop,cline_desktop --check --diff
```

### Cline Desktop on Fedora

The [official Cline Desktop RPM](https://cline.bot/desktop) is managed on the
Fedora/GNOME workstations `ikaros` and `nymph`. WSL, Fedora IoT, Void and servers
are excluded. The GNOME profile pins `Cline.desktop` in the position of an old
OpenCode favorite, or appends it if there was no OpenCode favorite. Other
favorites keep their order. Run the playbook from an active GNOME session.

The version and per-architecture SHA-256 digests are pinned in
`ansible/inventory/group_vars/fedora.yml`; update both together from the official
[Desktop release](https://github.com/cline/cline/releases/tag/desktop-v0.0.51).
Only the checksum-verified local RPM installation disables DNF signature
checking; no repository policy is changed. The Cline VS Code extension and
npm-managed CLIs are independent of this app.

```bash
ansible-playbook ansible/site.yml --limit ikaros --tags cline_desktop --check --diff
ansible-playbook ansible/site.yml --limit ikaros --tags cline_desktop -K
```

Run locally on each workstation (`ansible_connection: local`); use `--limit nymph`
on the laptop. With a cold RPM cache, check mode reports that dependency resolution
is not validated; the real run downloads, verifies, and installs the package.
Cline replaced OpenCode Desktop: its `ai_desktop_apps` entry keeps
`opencode_desktop_uninstall_enabled: true` by default, so a previously
installed `opencode` RPM converges away on graphical hosts. Flip the entry's
flags to reinstall the pinned release instead. Neither removal touches the
npm CLI or user data.

### Packages retired by Fedora

A package can disappear from a new Fedora release while upgraded hosts keep the
old build. `packages_fedora/tasks/package_lists.yml` handles it on every Fedora
workstation, with no list to maintain: it asks the enabled repositories which
requested packages they offer, installs those, and prints the missing ones.

A missing package that is still installed is removed, so an upgraded host matches a
clean installation. It is kept when it is not a Fedora build, or when another
installed package needs it. If a repository cannot be read, the run stops before
installing or removing anything.

A misspelled name is also skipped, so read the report after editing a list. To
keep a retired package on one host, add it to `fedora_excluded_packages` in its
`host_vars`: the playbook then neither installs nor removes it. A dry run shows
what would be removed:

```sh
ansible-playbook ansible/site.yml --limit ikaros --tags packages --check --diff
```

### NVIDIA 580 driver on nymph

`fedora_nvidia_packages` in `ansible/inventory/host_vars/nymph.yml` selects the
580 series from RPM Fusion Nonfree (`akmod-nvidia-580xx`). No other host sets it.

```bash
ansible-playbook ansible/site.yml --limit nymph --tags nvidia --check --diff
ansible-playbook ansible/site.yml --limit nymph --tags nvidia -K
```

With Secure Boot enabled, the first run only creates the module signing key and
prints how to enroll it. Run `sudo mokutil --import /etc/pki/akmods/certs/public_key.der`,
reboot, choose "Enroll MOK", then run the playbook again to install the driver.

After installation, wait until `modinfo -F version nvidia` prints a 580 version
before rebooting: akmods builds the module in the background.

Every kernel change rebuilds the module. With `dnf upgrade` the build starts right
after the kernel is installed; with GNOME Software updates it runs at the next boot
through `akmods.service`, so that boot takes longer. Build logs are in
`/var/cache/akmods/`.

### Moving the GNOME hosts towards Silverblue

The long-term goal is to install `ikaros` and `nymph` on Fedora Silverblue, so the RPM
lists shrink towards what its image ships. The playbook never removes the RPMs it no
longer declares. After a playbook run, remove them by hand:

```bash
scripts/remove-migrated-rpms.sh           # lists what is still installed
scripts/remove-migrated-rpms.sh --apply   # asks before removing
```

The AppIndicator and Status Icons extensions come from extensions.gnome.org. The script
keeps their RPMs until the copies are in the home. Log out and in again afterwards.

Command-line tools move to Homebrew, listed in `homebrew_formulae`
(`ansible/inventory/group_vars/desktop_gnome.yml`). `packages_homebrew` installs it in
`/home/linuxbrew/.linuxbrew`, owned by the user, with its analytics turned off. Its
directory comes last in `PATH`, so the programs of the system win: the old RPMs are used
until the script removes them. The script keeps an RPM while Homebrew does not provide
its command.

```bash
ansible-playbook ansible/site.yml --limit ikaros --tags homebrew --check --diff
brew upgrade   # by hand, when you want: neither dnf nor the playbook does it
```

Graphical applications see the new `PATH` after logging out and in again. tmux can
outlive a logout: after the script removes its RPM, run `tmux kill-server` to restart it.

- Root does not have Homebrew in its `PATH`: edit system files with `sudoedit`, or `sudo vi`.
- Vim plugins come from Git, not from RPMs (`vim_plugin_source_plugins`).
- Compose files run with `podman compose`, which calls Homebrew's `docker-compose` through
  the user's `podman.socket`. The `podman-compose` command goes away with its RPM.
- Virtual machines run in the GNOME Boxes Flatpak, which has its own libvirt and QEMU.
  Nothing migrates the machines of the system libvirt: their disks stay in
  `/var/lib/libvirt/images` until you delete them. `runvm` needs the system libvirt, so
  it is deployed only on Void.
- The Liberation fonts are downloaded to `/usr/local/share/fonts`, like the Nerd Fonts.

Emacs is compiled in a Fedora container and installed in `~/.local/opt/emacs`
(`emacs_authoring`). The first run takes about ten minutes. The playbook compiles it again
only after a change of Emacs version, Fedora release or build script, or when a system
update removed a library it needs: if Emacs stops starting after an update, run the
playbook. Close Emacs first, because the old build is replaced. The packages in
`~/.emacs.d/elpa` are compiled again too, for the new version.

- LaTeX lives in the Podman image `localhost/infra-latex`. `~/.local/bin/latexmk` and
  `~/.local/bin/lualatex` run it, so the PDF export of Org works as before. They see only
  the home, `/tmp` and the fonts of the host. The image changes with
  `Containerfile.latex`; to only update its packages, run
  `podman rmi localhost/infra-latex` and then the playbook.
- pandoc comes from Homebrew.
- The Italian dictionary is in `~/.local/share/hunspell`, for Emacs and, through a link in
  `~/.config/enchant`, for GNOME applications.
- `libgccjit` is an RPM: Emacs needs it to compile Lisp to native code.

```bash
ansible-playbook ansible/site.yml --limit ikaros --tags emacs --check --diff
```

### Installing a GNOME host on Silverblue

The same playbook and host entry work on Fedora Workstation, with `dnf`, and on Fedora
Silverblue, with `rpm-ostree`. `nymph` is moving to Silverblue; `ikaros` stays on
Workstation.

After the installation, with the same user name as in the inventory, update the system
and reboot:

```bash
rpm-ostree upgrade
systemctl reboot
```

`git` is already in the image. Ansible is not: install it in the home, from the
directory of this repository.

```bash
python3 -m venv ~/.local/share/ansible
~/.local/share/ansible/bin/pip install ansible
export PATH="$HOME/.local/share/ansible/bin:$PATH"
ansible-galaxy collection install -r ansible/collections/requirements.yml
ansible-playbook ansible/site.yml --limit nymph -K
```

- The playbook layers only what the image lacks: `libgccjit`, which brings `gcc` and
  `make`, and the NVIDIA driver on `nymph`. Every layered package makes updates slower.
- HEIC photos are not supported: `libheif-freeworld` must match the exact `libheif` of the
  image and would block its updates.
- The NVIDIA driver works after a reboot. With Secure Boot, the first run prints how to
  enroll the signing key, as on Workstation. A package made on the host, `akmods-keys`,
  hands the key to `rpm-ostree`, which builds and signs the module at every update.

### Bitwarden as SSH agent on Fedora

`ikaros` and `nymph` install the Bitwarden Flatpak and use it as the SSH agent.
`profile_desktop_gnome` sets `SSH_AUTH_SOCK` in
`~/.config/environment.d/60-bitwarden-ssh-agent.conf` and masks GNOME's own
`gcr-ssh-agent.socket`, which would otherwise replace that value.

```bash
ansible-playbook ansible/site.yml --limit ikaros --tags packages,bitwarden --check --diff
ansible-playbook ansible/site.yml --limit ikaros --tags packages,bitwarden -K
```

Bitwarden keeps its settings in its own data file, so these steps are manual, once
per machine:

1. In Bitwarden, open Settings and turn on "Enable SSH agent" and "Start
   automatically on login".
2. Import the SSH private keys into the vault as "SSH key" items.
3. Reboot, then check the keys with `ssh-add -l`. A quick logout and login is not
   enough: the user's systemd manager can survive it and keep the old
   `SSH_AUTH_SOCK`.

Do not add an autostart entry for Bitwarden to the playbook: at every start the
app recreates or removes its own according to that setting. While Bitwarden is
closed, SSH falls back to the key files in `~/.ssh`.

To go back to the GNOME agent, set `bitwarden_ssh_agent_enabled: false`, delete the
`environment.d` file, run `systemctl --user unmask gcr-ssh-agent.socket` and reboot.

### Thunderbird iCloud profile on Fedora

`profile_desktop_gnome` seeds a Thunderbird profile for `ikaros` and `nymph` so the
iCloud account is already declared: IMAP `imap.mail.me.com:993` over SSL/TLS, SMTP
`smtp.mail.me.com:587` over STARTTLS, the identity and folder mapping, one CalDAV
calendar (`caldav.icloud.com`) and one CardDAV address book (`contacts.icloud.com`).

Thunderbird is the `org.mozilla.thunderbird` Flatpak, which reads only
`~/.var/app/org.mozilla.thunderbird/.thunderbird`. If a profile there already has a
configured mail account, the role selects it without modifying its account
preferences, passwords, calendars or address books. The registry keeps its other
profiles and is backed up before changes, including installation defaults.

If the only configured account belongs to the old RPM (`~/.thunderbird` or
`~/.config/thunderbird`), the role changes nothing and asks for the migration. After
the playbook has installed the Flatpak, close Thunderbird and run this once on each
host, as your user:

```bash
python3 scripts/migrate_thunderbird_flatpak.py           # shows what it would do
python3 scripts/migrate_thunderbird_flatpak.py --apply
```

The script copies the profile and leaves the original untouched. Remove the original
and the RPM by hand once the Flatpak works. The sandbox sees only `~/Downloads`:
attachments from other folders go through the file chooser.

Only when no configured account exists anywhere does the role create the iCloud
profile and seed `user.js` without overwriting an existing file. Thunderbird must be
closed before applying this tag; the playbook never stops it automatically and never
deletes or copies mail data.

The address comes from `vault_icloud_email` and the display name from
`vault_personal_full_name`. The password is deliberately not stored: iCloud mail
requires an app-specific password, which Thunderbird requests on first use and
keeps in its own credential store. Set `thunderbird_icloud_enabled: false` to stop
managing the profile without deleting it.

```bash
ansible-playbook ansible/site.yml --limit ikaros --tags thunderbird --check --diff
ansible-playbook ansible/site.yml --limit ikaros --tags thunderbird -K
```

### Nextcloud client on Fedora

Nextcloud is the `com.nextcloud.desktopclient.nextcloud` Flatpak. The playbook installs
it and its autostart entry, but does not configure the account. To move from the RPM,
quit the old client from its tray icon, then copy its configuration once on each host:

```bash
mkdir -p ~/.var/app/com.nextcloud.desktopclient.nextcloud/config
cp -a ~/.config/Nextcloud ~/.var/app/com.nextcloud.desktopclient.nextcloud/config/
flatpak run com.nextcloud.desktopclient.nextcloud
```

The synchronized folders stay where they are. The client can ask to log in again,
because the sandbox can keep its credentials in a separate store. Never run the two
clients at the same time on the same folder. The "Launch on startup" setting has no
effect: `~/.config/autostart/Nextcloud.desktop` starts the client. Files (Nautilus)
shows no synchronization icons with the Flatpak.

### Syncthing on Fedora

On `ikaros` and `nymph` Syncthing is the rootless `syncthing-container.service` Quadlet
(tag `syncthing`). It uses the configuration directory of the native package, so the
device identity, the paired devices and the folders stay the same. It sees only that
directory and the folders in `syncthing_folders`, relative to the home directory. The
playbook stops if the configuration has a folder outside that list.

To switch from the RPM, stop the native service once on each host, then run the tag:

```bash
systemctl --user disable --now syncthing.service
ansible-playbook ansible/site.yml --limit ikaros --tags syncthing -K
systemctl --user status syncthing-container.service
```

While the native Syncthing runs, the playbook leaves it alone and installs nothing.
The GUI stays at `http://127.0.0.1:8384`. Remove the RPM by hand afterwards.

## Main roles

| Role | What it does |
| --- | --- |
| `packages_void` | Installs packages on Void. |
| `packages_fedora` | Installs packages on Fedora. |
| `packages_homebrew` | Installs Homebrew and its command-line tools on Fedora/GNOME. |
| `emacs_authoring` | Emacs, LaTeX and the Italian dictionary outside the system on Fedora/GNOME. |
| `packages_rocky` | Installs packages on Rocky Linux 9. |
| `services_runit` | Manages runit services. |
| `services_systemd` | Manages systemd services. |
| `profile_desktop_common` | Shared Void desktop bootstrap. |
| `profile_desktop_gnome` | Shared Fedora/GNOME desktop dotfiles. |
| `profile_desktop_sway` | Sway / SwayFX Wayland session. |
| `profile_desktop_niri` | Niri Wayland session on Void. |
| `profile_desktop_host` | Host-specific desktop overrides. |
| `profile_personal_workstation` | Stable personal-workstation layer. |
| `profile_workstation_dev_common` | Shared workstation development setup. |
| `profile_workstation_dev_wsl` | WSL development setup. |
| `profile_server` | Server setup. |
| `profile_atlas` | Rocky Linux 9 NAS setup. |
| `profile_backend_phase1` | Temporary rootless Atlas Navidrome and Syncthing services. |
| `wireguard_overlay` | Prometheus/Aegis WireGuard LAN gateway. |
| `profile_aegis` | Fedora IoT always-on LAN node. |
| `dotfiles_common` | Shared user dotfiles. |

## What `site.yml` runs

```text
all except platform_rocky -> dotfiles_common
platform_void -> packages_void + services_runit
platform_void & graphical_desktop -> profile_desktop_common + profile_desktop_sway + profile_desktop_niri + profile_desktop_host
platform_fedora & desktop_gnome -> packages_homebrew
platform_fedora -> packages_fedora + services_systemd
platform_fedora & desktop_gnome -> emacs_authoring
platform_rocky -> packages_rocky + services_systemd
role_aegis -> profile_aegis
wireguard_overlay -> wireguard_overlay (after Aegis profile and platform_rocky)
atlas -> profile_atlas
role_backend_phase1 -> profile_backend_phase1 (after atlas)
rocky_server -> dotfiles_common + profile_server (after platform_rocky)
platform_fedora & role_personal_workstation -> profile_personal_workstation
platform_fedora & desktop_gnome -> profile_desktop_gnome
workstation_dev_fedora -> profile_workstation_dev_common
workstation_dev_wsl -> profile_workstation_dev_wsl (after platform_fedora + workstation_dev_fedora)
```

So, in practice:

- `platform_fedora` configures `ikaros`, `nymph`, and `deadalus`.
- `deadalus` gets the Fedora development layer followed by the WSL layer.
- `rocky_server` configures the Rocky 9 server, `prometheus`.
- `atlas` receives the Rocky platform layer and the NAS profile through SSH.
- `aegis` receives only the immutable Fedora IoT profile through SSH; it does not receive
  mutable Fedora package or common dotfile roles.
- Empty `platform_void` groups do nothing until they get a host.
- The playbook never restarts the display manager during a run.
- `secrets/vault.yml` and then `secrets/vault.local.yml` are loaded only when present.

## Requirements

You will need Python 3, Ansible, `ansible-lint`, `yamllint`, `shellcheck`, and the collections in `ansible/collections/requirements.yml`.

```bash
python3 -m pip install ansible ansible-lint yamllint shellcheck-py
ansible-galaxy collection install -r ansible/collections/requirements.yml
```

Secrets are optional:

- `secrets/vault.yml` can hold shared local vault values.
- `secrets/vault.local.yml` can hold untracked local overrides.
- `secrets/vault.yml.example` is the example template.
- If no vault file exists, the playbook still runs without those optional values.
- `secrets/.vault_pass.gpg` is used when available; `secrets/.vault_pass` is a legacy local fallback. Without either one, Ansible asks for the password interactively.

## Running it

Run the whole playbook:

```bash
ansible-playbook ansible/site.yml
```

Useful checks before applying changes:

```bash
ansible-playbook ansible/site.yml --syntax-check
ansible-playbook ansible/site.yml --limit ikaros,nymph --check --diff
ansible-playbook ansible/site.yml --limit ikaros --check --diff
ansible-playbook ansible/site.yml --limit nymph --check --diff
ansible-playbook ansible/site.yml --limit deadalus --check --diff
ansible-playbook ansible/site.yml --limit prometheus --check --diff
ansible-playbook ansible/site.yml --limit atlas --check --diff
ansible-playbook ansible/site.yml --limit aegis --check --diff
ansible-lint ansible/site.yml
ansible-lint ansible/roles
yamllint ansible/
```

For focused checks:

```bash
ansible-playbook ansible/site.yml --limit <host> --tags <tag1>,<tag2> --check --diff
ansible-playbook ansible/site.yml --limit <host> --start-at-task "<task name>" --check --diff
ansible-lint ansible/roles/<role>
yamllint ansible/path/to/file.yml
ansible-playbook ansible/site.yml --limit prometheus --tags server_legacy_cleanup --check --diff -e server_legacy_cleanup=true
ansible-playbook ansible/site.yml --limit atlas --tags storage,sharing,containers --check --diff
ansible-playbook ansible/site.yml --limit atlas --tags music_sync --check --diff
```

## Tags

Use Ansible as the source of truth for the current tag list:

```bash
ansible-playbook ansible/site.yml --list-tags
```

| Tag | Main scope |
| --- | --- |
| `always` | Common pre-tasks, including optional vault loading. |
| `ai_agents` | AI coding-agent install, configuration deployment, and managed-binary removal. |
| `atlas` | Atlas NAS account, storage, sharing, and container configuration. |
| `backend_phase1` | Rootless Atlas Navidrome and Syncthing Quadlets. |
| `bitwarden` | Bitwarden Flatpak as the SSH agent on Fedora/GNOME. |
| `containers` | Rootful Atlas Quadlets. |
| `dotfiles` | User configuration across all profiles. |
| `dotfiles:common` | Shared dotfiles. |
| `dotfiles:desktop` | Void and Fedora/GNOME desktop dotfiles. |
| `dotfiles:host` | Host-specific Void desktop overrides. |
| `dotfiles:server` | Server dotfiles. |
| `dotfiles:workstation` | Personal workstation and WSL dotfiles. |
| `emacs` | Shared Emacs setup and authoring dependencies. |
| `gnome` | Fedora/GNOME desktop configuration. |
| `homebrew` | Homebrew and its command-line tools on Fedora/GNOME. |
| `immich` | Atlas Immich account and Quadlets. |
| `npm` | Global npm packages. |
| `packages` | Package installation and updates. |
| `podman` | Podman Compose and rootless Quadlet integration. |
| `services` | runit and systemd services. |
| `sharing` | Atlas NFSv4 and SMB3 configuration. |
| `storage` | Atlas child ZFS datasets. |
| `tmux` | tmux configuration and plugins. |
| `wireguard` | Prometheus/Aegis WireGuard LAN gateway. |
| `wsl` | WSL bootstrap and configuration. |

## Bootstrapping a new machine

```bash
git clone <repo>
cd <repo-dir>
ansible-galaxy collection install -r ansible/collections/requirements.yml
ansible-playbook ansible/site.yml
```

For a future Void desktop host:

1. Add it to `platform_void`.
2. Add it to `graphical_desktop`.
3. Use Sway, or add it to `desktop_niri` for Niri.
4. Put hardware-specific details in `host_vars/<host>.yml`.

The legacy `void` and `desktop` groups remain compatibility parents, so hosts in `platform_void` and `graphical_desktop` still receive the existing Void and desktop variables.

## Project devcontainer generator

Generate a reusable language environment for an existing project with
`devcontainer-gen ~/src/project --language python --agents codex,cline`.
Git and selected coding-agent configuration are shared from the development host.
See [profiles, host requirements and validation](docs/project-devcontainers.md).
The ecaas and cdp devcontainers on deadalus keep their Debian images; the
designed Fedora base migration is recorded in
[docs/ecaas-cdp-fedora-migration.md](docs/ecaas-cdp-fedora-migration.md).

Deploy the generator as `~/.local/bin/devcontainer-gen`, together with the
official Dev Container CLI and the `~/.local/bin/dc` wrapper, on a Fedora
desktop/workstation with
`ansible-playbook ansible/site.yml --limit ikaros --tags devcontainer_generator -K`.
The generator deliberately does not use the `devcontainer` name: that belongs to
the official CLI, and `~/.local/bin` precedes `/usr/local/bin` in `PATH`.
