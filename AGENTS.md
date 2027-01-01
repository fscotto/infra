# AGENTS.md

Ansible-driven personal infrastructure repo for Fedora and Void desktops, Fedora IoT, WSL, a Rocky Linux 9 server, and an Atlas NAS.

## Source Of Truth
- Main orchestration: `ansible/site.yml`
- Inventory and layering inputs: `ansible/inventory/hosts.yml`, `ansible/inventory/group_vars/*.yml`, `ansible/inventory/host_vars/*.yml`
- Dotfiles live under `dotfiles/`
- AI agent instructions (bootstrap, dispatcher, knowledge, rules, patterns) are centralized in `dotfiles/common/.config/ai/` and shared between OpenCode, Codex, Gemini CLI, and Cline.
- OpenCode loads its entrypoint configuration from `dotfiles/common/.config/opencode/opencode.json`; Codex global instructions deploy from `dotfiles/common/.codex/AGENTS.md`; Cline deploys both the cross-tool `dotfiles/common/.agents/AGENTS.md` pointer (to `~/.agents/AGENTS.md`) and the always-on global rule `dotfiles/common/.cline/rules/ai-context.md` (to `~/.cline/rules/`), which auto-binds the deployed `bootstrap.md`, dispatcher, safety directives, and distilled ChatGPT knowledge.
- Codex config is rendered from `dotfiles/common/.codex/config.toml.j2` so `model_instructions_file` points to the deployed `~/.config/ai/bootstrap.md`.
- ChatGPT conversation memory is stored in `dotfiles/common/.config/ai/memory/chatgpt/` and regenerated incrementally by `scripts/chatgpt_export_to_memory.py` from an official ChatGPT data export.

## Topology
- Current personal desktop: `ikaros = platform_fedora + role_personal_workstation + graphical_desktop + desktop_gnome`
- Current laptop: `nymph = platform_fedora + role_personal_workstation + graphical_desktop + desktop_gnome`, a clone of `ikaros`. Shared values live in the `role_personal_workstation` and `desktop_gnome` group vars; `host_vars` holds only real differences. Only `ikaros` is an SSH server (`sshd`, firewall rule, authorized keys); `nymph` is client only. Only `nymph` sets `fedora_nvidia_packages` (580 series, tag `nvidia`).
- Void desktop profile is also the base for other future/reference hosts via `platform_void + graphical_desktop`
- Workstation: `deadalus` is Windows + Fedora WSL.
- Rocky server: `prometheus` belongs to `rocky_server`.
- NAS: `atlas` (Rocky Linux 9, reached through SSH)
- Always-on LAN node: `aegis` (Fedora IoT on Raspberry Pi 4, reached through SSH)
- Hosts intentionally belong to multiple groups; trust `ansible/site.yml` over hostname assumptions.
- Inventory axes are independent: `platform_*`, `role_*`, and `desktop_*`. Legacy `void` and `desktop` remain compatibility parents.

## Working Rules
- Preserve layering `all -> platform -> role -> desktop -> host`.
- Keep `ansible/site.yml` small; orchestration belongs there, implementation belongs in roles.
- Prefer minimal, targeted edits. Preserve idempotency and existing ordering.
- Keep completed one-time cleanup operations out of the playbook. Execute them directly
  with explicit authorization; retain only the ongoing desired-state configuration and
  historical documentation, not permanent cleanup flags or tasks.
- Use trunk-based development: `main` is the single long-lived branch. Land small,
  validated changes quickly, either as direct commits or via short-lived branches merged
  as soon as validation passes. Do not maintain `release/`, `support/`, or other
  long-lived branch lines: tag releases from the trunk and fix production issues on it.
- Desktop and WSL hosts use `ansible_connection: local`; remote infrastructure hosts use SSH.
- Treat `secrets/` as sensitive. Never print secret values.
- Tmux plugins are bootstrapped by TPM on the host; the repo only keeps tmux config and custom helper scripts.
- Read the relevant role tasks, templates, vars, and deployed dotfiles before editing.

## Validation
- Default minimum:
  - `ansible-playbook ansible/site.yml --syntax-check`
- Repo-wide checks:
  - `ansible-lint ansible/site.yml`
  - `ansible-lint ansible/roles`
  - `yamllint ansible/`
- Host-focused dry runs:
  - Fedora desktop work: `ansible-playbook ansible/site.yml --limit ikaros --check --diff`
  - Fedora laptop work: `ansible-playbook ansible/site.yml --limit nymph --check --diff`
  - Nymph NVIDIA driver: `ansible-playbook ansible/site.yml --limit nymph --tags nvidia --check --diff`
  - WSL workstation dev: `ansible-playbook ansible/site.yml --limit deadalus --check --diff`
  - Server: `ansible-playbook ansible/site.yml --limit prometheus --check --diff`
  - Rocky server after activation: `ansible-playbook ansible/site.yml --limit <host> --check --diff`
  - Atlas NAS: `ansible-playbook ansible/site.yml --limit atlas --check --diff`
  - Aegis IoT: `ansible-playbook ansible/site.yml --limit aegis --check --diff`
  - Aegis NFS client layer: `ansible-playbook ansible/site.yml --limit aegis --tags nfs --list-tasks`
  - Aegis host DNS: `ansible-playbook ansible/site.yml --limit aegis --tags dns --check --diff`
- Focused checks:
  - Emacs is disabled by default; temporary Emacs check: `ansible-playbook ansible/site.yml --limit <host> --tags emacs --check --diff -e emacs_enabled=true`
  - AI coding agents: `ansible-playbook ansible/site.yml --limit <host> --tags ai_agents --check --diff`
  - Ikaros local Ollama service and models: `ansible-playbook ansible/site.yml --limit ikaros --tags ollama --check --diff`
  - Homebrew tools on the Fedora desktops: `ansible-playbook ansible/site.yml --limit ikaros --tags homebrew --check --diff`
  - Syncthing container on the Fedora desktops: `ansible-playbook ansible/site.yml --limit ikaros --tags syncthing --check --diff`
  - AI desktop apps lifecycle: `ansible-playbook ansible/site.yml --limit ikaros --tags chatgpt,opencode_desktop,cline_desktop --check --diff`
  - Mail bootstrap: `sh -n scripts/bootstrap_mail.sh` and `shellcheck scripts/bootstrap_mail.sh`
  - Thunderbird iCloud profile: `ansible-playbook ansible/site.yml --limit ikaros --tags thunderbird --check --diff`
  - Bitwarden Flatpak and SSH agent: `ansible-playbook ansible/site.yml --limit ikaros --tags packages,bitwarden --check --diff`
  - Ptyxis terminal command (falls back to the login shell when tmux is absent): `ansible-playbook ansible/site.yml --limit ikaros --tags ptyxis --check --diff`
  - Server NPM Quadlet: `systemctl status prometheus-npm.service`; the Compose fallback is retired.
  - Explicit Prometheus legacy cleanup (destructive only without check mode):
    `ansible-playbook ansible/site.yml --limit prometheus --tags server_legacy_cleanup --check --diff -e server_legacy_cleanup=true`
  - Atlas media stack:
    `ansible-playbook ansible/site.yml --limit atlas --tags storage,sharing,containers --check --diff`
  - Atlas rootless Gitea staging (does not start Gitea):
    `ansible-playbook ansible/site.yml --limit atlas --tags gitea --check --diff`
  - Atlas canonical Gitea domain (restarts only Gitea on a real configuration change):
    `ansible-playbook ansible/site.yml --limit atlas --tags gitea_public_domain --check --diff`
  - Atlas Nextcloud/ONLYOFFICE steady state:
    `ansible-playbook ansible/site.yml --limit atlas --tags nextcloud --check --diff`
  - Atlas recurring consistent Nextcloud backup preparation:
    `ansible-playbook ansible/site.yml --limit atlas --tags nextcloud_backup,monitoring --check --diff`
  - Atlas iCloudPD storage and boot-started Quadlet:
    `ansible-playbook ansible/site.yml --limit atlas --tags icloudpd --check --diff`
  - Ongoing Gitea proxy configuration:
    `ansible-playbook ansible/site.yml --limit prometheus --tags gitea_cutover,prometheus_backup --check --diff -e server_gitea_on_atlas=true`
    and `ansible-playbook ansible/site.yml --limit atlas --tags gitea --check --diff`
  - Atlas daily Navidrome music copy:
    `ansible-playbook ansible/site.yml --limit atlas --tags music_sync --check --diff`
  - Atlas network/share hardening:
    `ansible-playbook ansible/site.yml --limit atlas --tags hardening,sharing --check --diff`
  - Atlas ZFS snapshot retention and scrub timers:
    `ansible-playbook ansible/site.yml --limit atlas --tags snapshots,scrub --check --diff`
  - Atlas encrypted Borg backup:
    `ansible-playbook ansible/site.yml --limit atlas --tags packages,borg --check --diff`
  - Atlas Borg progress logging only:
    `ansible-playbook ansible/site.yml --limit atlas --tags borg_logging --check --diff`
  - Atlas manual offline USB backup and 45Drives Alerts reminder:
    `ansible-playbook ansible/site.yml --limit atlas --tags usb_backup,usb_reminder --check --diff`
  - Atlas pool, disk, capacity, temperature, and job monitoring:
    `ansible-playbook ansible/site.yml --limit atlas --tags monitoring --check --diff`
  - Atlas explicit post-restore SELinux relabeling:
    `ansible-playbook ansible/site.yml --limit atlas --tags restorecon --check -e '{"atlas_restorecon_paths":["/zpool/archive"]}'`
  - Prometheus/Aegis WireGuard gateway:
    `ansible-playbook ansible/site.yml --limit prometheus,aegis --tags wireguard --check --diff`
  - Prometheus NPM Quadlet steady state (does not perform a cutover):
    `ansible-playbook ansible/site.yml --limit prometheus --tags npm_quadlet --check --diff`

## Conventions
- Use FQCN Ansible modules.
- Prefer declarative modules over `command`/`shell`; when `shell` is required, make idempotency and failure behavior explicit.
- Start YAML files with `---`, use 2-space indentation, and keep file modes quoted like `"0644"`.
- Keep booleans as booleans and structured vars as YAML lists/maps.
- Group similar tasks into list variables (typically in `group_vars`) and apply them
  with a single task looping over the list, rather than one near-identical task per item.
- Put host-specific overrides in `host_vars`, not shared `group_vars`.
- Use `no_log: true` for secret-bearing task inputs or outputs.

## Desktop Notes
- `desktop_profile` names independently selectable desktop groups such as `desktop_gnome`, `desktop_sway`, and `desktop_niri`. Keep platform-specific session bootstrap in platform-specific roles.
- `desktop_environment` is fixed to `minimal` for Void desktops. `profile_desktop_common` owns shared Void bootstrap; `profile_desktop_sway` and `profile_desktop_niri` manage the enabled sessions, while `profile_desktop_gnome` copies shared desktop dotfiles for Fedora/GNOME and applies the shared GNOME settings. `desktop_sessions_enabled` and `desktop_default_session` apply to the minimal mode.
- Emacs has one authoring-oriented `.emacs.d`, deployed by `dotfiles_common` when `emacs_enabled` is true. Fedora/GNOME desktops and workstation profiles enable it; keep platform dependencies in package group vars rather than branching in Emacs Lisp. Rust is the only programming language it supports (`lisp/lang/rust.el`: `rust-mode`, Eglot and Company), and its toolchain runs only in the devcontainer of the project, through `lisp/tools/devcontainer.el` and the `dc` wrapper. The long-term goal is hosts without programming-language toolchains: put compilers, language servers and linters in `devcontainer-gen` profiles, not in host package lists; `gcc` and `make` stay because Emacs and akmods need them. `devcontainer-gen` itself is compiled in a Go container (`devcontainer_generator_go_image`). The playbook must never remove development tools from a host: the operator does that with `scripts/remove-dev-tools.sh`.
- NTFS filesystem support is provided by `ntfs-3g` in `ansible/inventory/group_vars/void.yml`.
- Void user services are managed by `turnstile` and live under `dotfiles/desktop/.config/service/`.
- On Void, `ssh-agent` keeps the stable socket `~/.local/state/ssh-agent/socket`. On Fedora/GNOME the agent is the Bitwarden Flatpak (`bitwarden_ssh_agent_enabled`, tag `bitwarden`): `SSH_AUTH_SOCK` comes from `~/.config/environment.d/` and `gcr-ssh-agent.socket` is masked. Enabling the agent and autostart stays in the Bitwarden settings.
- Critical session entrypoints:
  - `dotfiles/desktop/.config/sway/config` plus `host.conf` and `session-env` deployed via `host_sway_dotfiles` (sway / Wayland)
  - `dotfiles/desktop/.config/niri/config.kdl` and `session-env` deployed via `desktop_niri_dotfiles` (Niri / Wayland)
- Void Niri lives in `profile_desktop_niri`, gated on `'niri' in desktop_sessions_enabled`; it installs the `emptty` `niri.desktop` session, the `/usr/local/bin/start-niri` launcher, and the xdg-desktop-portal config, mirroring `profile_desktop_sway`.
- Fedora GNOME (`desktop_gnome`) assumes GNOME comes from the Fedora Workstation base install; Ansible deploys shared desktop dotfiles, git/GPG config, and GNOME settings for `ikaros` and `nymph`. The settings live in `gnome_gsettings_settings` (`group_vars/desktop_gnome.yml`, tag `gnome`), captured from `ikaros`, and need an active GNOME session. The GNOME Shell extensions enabled there (`gnome_shell_extensions`) are installed from extensions.gnome.org (`profile_desktop_gnome/tasks/extensions.yml`); they load at the next login.
- The long-term goal for `ikaros` and `nymph` is Fedora Silverblue: do not add RPMs that its image does not ship when Flatpak, a container or the home can hold the tool. The playbook never removes RPMs dropped from its lists: add them to `scripts/remove-migrated-rpms.sh`, which the operator runs.
- The Fedora/GNOME hosts can run Workstation or Silverblue, and every change must work on both. `packages_fedora` uses `tasks/dnf.yml` on the first and `tasks/ostree.yml` on the second, where `ansible_facts['pkg_mgr']` is `atomic_container`. On Silverblue `/usr` is read-only, `/home` and `/usr/local` are links into `/var`, and there is no `dnf` and the RPM database cannot be changed: put tasks that need either in `dnf.yml`.
- Command-line tools on Fedora/GNOME come from Homebrew: add them to `homebrew_formulae` (`group_vars/desktop_gnome.yml`, role `packages_homebrew`, tag `homebrew`). It runs as the user, never as root, and stays last in `PATH`. A tool that is also in a list shared with other hosts goes in `fedora_excluded_packages` there. The playbook never upgrades formulae. Root and `sudo` do not see them: a task that calls one must add `{{ homebrew_prefix }}/bin` to `PATH`.
- On Fedora/GNOME the role `emacs_authoring` (tag `emacs`) compiles Emacs in a Fedora container for `~/.local/opt/emacs`, builds the LaTeX image behind `~/.local/bin/latexmk` and `lualatex` (`files/latex`), and downloads the Italian dictionary. Its RPMs stay in `fedora_emacs_packages` for the other hosts and are in `fedora_excluded_packages` here. A LaTeX package that Org needs goes in both `fedora_emacs_packages` and `Containerfile.latex`. On a new Fedora release update the tag in `Containerfile.latex`; Emacs follows the release of the host. `libgccjit` must stay an RPM: Emacs loads it at run time.
- The Ptyxis profile terminal command is managed separately (`desktop_ptyxis_custom_command`, tag `ptyxis`). Ptyxis runs it for every terminal, including a shell opened inside a container, where a bare `tmux` aborts with `crun: executable file tmux not found in $PATH`; the declared command starts tmux when it exists and otherwise falls back to the login shell.
- Thunderbird on Fedora/GNOME is the `org.mozilla.thunderbird` Flatpak, whose profiles live in `~/.var/app/org.mozilla.thunderbird/.thunderbird`. `profile_desktop_gnome` selects an existing profile there without changing its account settings. If only the old native locations (`~/.thunderbird`, `~/.config/thunderbird`) have an account, it changes nothing and points to `scripts/migrate_thunderbird_flatpak.py`, which the operator runs once per host. Only if no account exists anywhere does it seed a new iCloud IMAP/SMTP profile with CalDAV and CardDAV through a non-overwriting `user.js`. Registry changes preserve other profiles and create backups; Thunderbird must be closed. The bootstrap address comes from `vault_icloud_email` and the app-specific password is never stored by Ansible.
- Nextcloud and Seahorse are Flatpaks on Fedora/GNOME. The Nextcloud client cannot manage its own autostart from the sandbox: `dotfiles/desktop/.config/autostart/Nextcloud.desktop` does it. The account configuration is copied by hand once per host (see `README.md`).
- Syncthing on Fedora/GNOME is the rootless `syncthing-container.service` Quadlet (`packages_fedora/tasks/syncthing.yml`, tag `syncthing`), which reuses the configuration of the native package. The name differs from the native `syncthing.service` because removing the RPM disables and stops units with that name. Mounted folders are listed in `syncthing_folders`; never relabel them for SELinux.
- VS Code is disabled on Fedora/GNOME (`vscode_enabled: false` in `group_vars/desktop_gnome.yml`, tag `vscode`): the playbook neither installs, configures nor removes it. Its settings stay in the group vars for when the flag is turned back on.
- Virtual machines on Fedora/GNOME run in the `org.gnome.Boxes` Flatpak, which has its own libvirt and QEMU: do not add libvirt, QEMU or virt-manager RPMs. `runvm` is only for Void.
- mpv and Meld are Flatpaks on Fedora/GNOME. `~/.local/bin/mpv` and `~/.local/bin/meld` keep the command names for Git and Emacs. Meld settings are in `meld_flatpak_settings`, not in `gnome_gsettings_settings`: the host has no `org.gnome.meld` schema.
- Do not switch or restart the display manager during a playbook run from an active graphical session.
- `nymph` is the Fedora/GNOME laptop target; it mirrors `ikaros`, including GNOME settings. A `gnome_gsettings_settings` list in `host_vars` replaces the shared one entirely.

## Void Package And Dotfile Bucket Rules
`platform_void` is the reusable Void platform selection. The legacy `void` group remains a compatibility parent so existing `group_vars/void.yml` and `when: "'void' in group_names"` checks keep working during the transition.
The Void desktop package lists in `ansible/inventory/group_vars/void.yml` are kept disjoint by role:
- `void_packages_base` — system runtime only (init/services, kernel, audio core, networking, filesystem, firewall, hardware daemons, runit logging).
- `desktop_common_packages` — GUI infrastructure shared by the minimal desktop mode.
- `desktop_minimal_packages` — applications, integration components, and the `emptty` display manager.
- `desktop_sway_packages` — binaries specific to the Sway session.
`profile_packages` remains the shared package bucket for Void and Fedora profiles. Rocky uses
`rocky_profile_packages` so RPM-specific names do not leak back into the other platforms; do not move
desktop-specific Void entries through either bucket.
The dotfile vars follow the same split: `desktop_common_dotfiles` carries mode-independent content and `desktop_minimal_dotfiles` carries Thunar, Udiskie, mpv, and MIME defaults. `desktop_void_dotfiles` remains reserved for files that need the Void runtime.

## Fedora Retired Packages
- `packages_fedora/tasks/package_lists.yml` installs only the requested packages that the enabled repositories offer, and removes installed Fedora builds that they no longer offer. Leave retired names in the shared lists: do not add per-host exclusions for them.
- `fedora_excluded_packages` means "not managed on this host": neither installed nor removed. `fedora_removed_packages` is always removed.
- Third-party builds and packages needed by other installed packages are never removed as retired. Misspelled names are skipped and reported, not fatal.

## Workstation Notes
- `deadalus` is modeled as Windows + Fedora WSL and is the sole workstation target.
- Fedora WSL belongs to `platform_fedora`, `workstation_dev_fedora`, and the shared WSL layer. It must not receive Flatpak or Snap runtimes.
- Windows applications are installed manually and are not managed from the WSL profile.

## Ecaas/cdp Fedora base migration (Designed, not deployed)

The generated per-project devcontainers run on Fedora 45, but the ecaas and cdp
devcontainers on deadalus still use the Debian bookworm images. The complete
final-stage-swap design — every pinned toolchain stage preserved, the
`devcontainer.json` templates unchanged, the docker-outside-of-docker feature
to verify — is recorded in `docs/ecaas-cdp-fedora-migration.md`. This section is
a design record, not authorization to deploy.

- [ ] Authorize the migration and decide the `glab` source: Fedora package or
  checksum-pinned release tarball.
- [ ] Implement both Dockerfiles and validate with
  `ansible-playbook ansible/site.yml --limit deadalus --tags ecaas_devcontainer,cdp_devcontainer --check --diff`,
  then rebuild and reopen both workspaces on deadalus.
- [ ] Verify the docker-outside-of-docker feature on the Fedora base; the
  fallback is copying the Docker CLI from an official `docker:*-cli` stage.

## Rocky Server Notes
- DuckDNS support is removed from the server profile, not feature-gated. No updater tasks,
  templates or enablement variables remain. Prometheus uses its static IP and `fscotto.co`;
  the local updater, log and cron job were already retired. External DuckDNS account/name
  and existing encrypted token are outside this removal and remain untouched.
- `rocky_server` is a child of both `platform_rocky` and `server`; `prometheus` is its active target.
- The target must already provide `server_username` with local sudo access before the profile runs.
- The Rocky profile installs Podman and podman-compose. Prometheus explicitly retires the legacy
  Compose unit, files and final-export helper with `server_legacy_stack_retired: true`.
  Its approved opt-in cleanup removed old application data on 2026-10-03; normal runs do not
  delete data or recreate the retired files. On Prometheus, Nginx Proxy Manager is now the rootful
  `prometheus-npm.service` Quadlet with a pinned image digest and the existing `/opt/npm/data` and
  `/opt/npm/letsencrypt` bind mounts. The rootful `server_web` bridge remains `10.89.0.0/24`.
  Gitea runs on Atlas; PostgreSQL and Navidrome are absent from the desired Prometheus stack.
  Normal runs do not delete legacy data, update DNS, or perform an implicit cutover;
  destructive cleanup requires its explicit tag and opt-in extra-var.
- Firewalld enables SSH, Cockpit (`9090/tcp`), HTTP and HTTPS. Nginx Proxy Manager publishes `80/tcp` and
  `443/tcp`; bind its administration interface only to `127.0.0.1:81` and use `npm-tunnel` from Ikaros or Nymph.
  Nextcloud remains disabled; do not provision `/srv/nextcloud` directories.
- The completed Ubuntu-to-Rocky data migration script and its operational instructions
  have been removed; current provisioning does not provide that one-time migration path.
- Completed Gitea owner-migration, migration-restore and final-export tasks, helpers and flags
  are removed. Current Gitea marker/ownership checks, recurring backups and proxy configuration
  remain intact. `server_gitea_proxy_enabled` controls ongoing proxy management only.
- Atlas-only OpenZFS, NFS, Samba, and Syncthing stay selected through Atlas host variables and must not
  leak into `rocky_server`. Cockpit plus its Navigator and Podman extensions are selected explicitly for
  Prometheus through its host variables.

## Atlas NAS Notes
- `atlas` is a remote Rocky Linux 9 NAS. Keep its connection, LAN, pool and mountpoint values in
  `host_vars/atlas.yml`. Bootstrap it once with `-e atlas_connection_username=<existing-admin>`;
  subsequent runs use the dedicated Atlas account.
- The pool is normally pre-existing. A one-time bootstrap may create it only when `atlas_create_pool=true`
  is explicitly supplied and `atlas_zpool_disks` contains exactly four real `/dev/disk/by-id/...` paths.
  Never partition, force, destroy, roll back, or modify the vdev layout of an existing pool.
- `atlas_manage_storage`, `atlas_manage_sharing`, and `atlas_manage_firewall` are enabled in Atlas host vars as
  the declared steady state; set one false only for a deliberate suspension. `atlas_manage_media_stack` remains false
  until the future rootful Immich stack has its required Vault inputs and target validation.
- Atlas requires `vault_atlas_admin_password_hash` for Cockpit and, while sharing is enabled,
  `vault_atlas_samba_password`. The future rootful media stack also requires
  `vault_atlas_immich_db_password`. Never print these values.
- Atlas creates the complete declared hierarchy only under the verified existing or explicitly bootstrapped pool: `archive`,
  `services`, `services/data`, `services/data/navidrome`, `services/data/syncthing`, `media`, `media/music`,
  `media/photobook`, `backup`, `backup/hosts`, and `backup/hosts/prometheus`. `backup` has a `500G`
  reservation covering its descendants. `archive` is the SMB-shared raw-data namespace; container state is never beneath it.
- The `immich` system account is fixed to UID/GID `1100`, has no login shell or `wheel` membership, and receives only
  the `video` and `render` supplementary groups. Immich's rootful Quadlets run as `1100:1100`; Server and ML receive
  `/dev/dri`, while the Photobook external library is read-only at `/external/photobook`.
- Atlas applies persistent kernel network hardening: redirects and source routes are rejected, martians logged, reverse-path filtering remains loose for WireGuard, and IPv4 forwarding is disabled. SSH permits only the declared administrator using public-key authentication; root login, passwords, agent and remote forwarding
  are disabled, while local forwarding remains available for private administrative tunnels. Photobook is exported only to the configured Aegis IP with all access squashed to UID/GID
  `1100`. Targeted SELinux is enforced persistently; a required reboot is reported but never initiated automatically. The primary LAN interface is assigned explicitly to the managed firewalld zone, and firewall rules are applied before NFS or SMB are started; their service state and TCP listeners are then verified. SMB3 exposes `Archive` to Vault-backed authorized accounts on mandatory encrypted, signed SMB3 over TCP/445 only and admits the configured LAN without host-specific exclusions.
- Atlas NPM and Immich share a rootful Podman network. NPM publishes HTTP/HTTPS, but its administration port remains
  bound to `127.0.0.1:81`; do not expose it directly to the LAN or Internet.
- `profile_backend_phase1` temporarily runs rootless Navidrome and Syncthing on Atlas until Uranus replaces
  them. It binds only to Atlas' LAN IP, never `wg0`; Navidrome and the Syncthing GUI admit only Aegis as
  the source-NAT gateway, while native Syncthing ports admit the configured LAN. It initializes fresh
  state only and never migrates or deletes source application data. The enabled rootless
  `atlas-music-sync.timer` copies `/zpool/archive/Music` to `/zpool/media/music` daily at 00:45
  Europe/Rome without deleting destination files; it requires both datasets to be mounted.
- `wireguard_overlay` manages `wg0` between Prometheus (`10.0.0.1`) and Aegis (`10.0.0.2`). It persists private
  keys only on their respective hosts, exchanges only derived public keys through Ansible, and verifies a real peer
  handshake. Prometheus opens `51820/udp`; Aegis is the LAN gateway. Its persistent IPv4 forwarding, narrowly scoped
  WireGuard-to-LAN firewalld policy, and source masquerading permit Prometheus to reach LAN services without a static
  route on the router. Prometheus includes `192.168.178.0/24` in Aegis' peer `AllowedIPs`; add the Uranus VIP there
  when it is assigned. After a firewalld reload, restore Prometheus' rootful Podman networking with
  `podman network reload --all` so the existing proxy stack retains container DNS.

- Atlas qBittorrent is selected by `atlas_manage_qbittorrent` and managed with the
  `qbittorrent` tag as the admin-owned rootless `atlas-qbittorrent.service` Quadlet.
  Its Web UI is `http://192.168.178.55:8090` on the LAN and prepared for the manual
  NPM HTTPS domain `torrent.fscotto.co`, trusting only Aegis for forwarded client
  addresses. DNS and NPM configuration stay manual. Configuration lives in
  `services/data/qbittorrent`, and only `Archive/Downloads` is writable as payload
  storage. It uses the home Internet connection, not WireGuard or a VPN; no router
  forwarding or published torrent peer port is configured. See `docs/atlas-qbittorrent.md`.

- Atlas HTTP downloads use the admin-owned rootless `atlas-aria2.service` and
  `atlas-ariang.service` Quadlets, gated by `atlas_manage_aria2` and the `aria2` tag.
  AriaNg binds the LAN at `http://192.168.178.55:8091`; direct RPC is LAN-only on TCP/6800
  and requires a private target-generated token. State lives in `services/data/aria2`,
  with payloads in `Archive/Downloads`; do not expose RPC through the existing
  qBittorrent `torrent.fscotto.co` endpoint. Public `downloads.fscotto.co` uses
  a manual NPM Access List for both UI and `/jsonrpc`. The `aria2_gateway` tag
  manages an admin user service on TCP/8092, accessible only through Aegis,
  injecting the private token for JSON-RPC POST clients; keep this route
  authenticated and never expose the gateway directly. See `docs/atlas-aria2.md`.

- Atlas Nextcloud backup preparation (`atlas-nextcloud-backup.service`) is an ordered
  requirement of the nightly `atlas-borg-backup.service` and the operator-started
  `atlas-usb-backup.service`. A structurally complete bundle younger than
  `atlas_nextcloud_backup_reuse_max_seconds` (20 h, asserted below 24 h so the nightly
  Borg cycle always refreshes it) is reused without pausing the applications: a manual
  USB run therefore reaches its LUKS prompt within seconds, while preparation failure
  still blocks the dependent job. Force one fresh preparation with
  `systemctl set-environment ATLAS_NEXTCLOUD_BACKUP_FORCE=1` before the start and unset
  the variable afterwards. Deployed and validated on 2026-11-15: a dependency start reused
  a verified bundle 14 h old and skipped preparation in 14 ms, and an operator-started
  USB run reached its LUKS prompt in under a second; the FORCE path has not been exercised
  in production yet. See `docs/atlas-nextcloud.md`.

## Atlas NAS TODO
Completed validation: the existing RAIDZ2 pool and datasets, SELinux, LAN firewall, SSH, Cockpit with
the selected 45Drives plugins, encrypted SMB3 `Archive`, the Aegis-only NFSv4 `photobook` export, and the
Prometheus--Aegis WireGuard gateway are operational. The gateway handshake, forwarding, source masquerading,
and TCP reachability to Atlas were verified. Temporary Navidrome and Syncthing are available through their
manual NPM Proxy Hosts; Syncthing uses `/data/Org` backed by the SMB-shared Archive dataset. Aegis has also
validated NFSv4.2 read, write, delete, and `all_squash` mapping to UID/GID `1100` end-to-end. The ZFS
snapshot timers are active; a recursive hourly snapshot and scheduled retention prune completed
successfully. The first monthly scrub completed successfully on 2026-10-04;
the actual service result and pool scan were independently verified.

### Priority 1 - Data protection
- [x] Deploy Ansible-managed recursive ZFS snapshots with 24 hourly, 30 daily, 8 weekly, and 12 monthly
  generations, plus a monthly scrub on the first Sunday at 03:00. The timers and first hourly snapshot were
  verified on Atlas. Cockpit Scheduler is for visibility or manual operations only, and snapshot
  rollback is never automated.
- [x] Verify the first monthly ZFS scrub from its actual service result. On 2026-10-04
  it completed at 05:02 CEST after 2:02:04, repairing 0 B with zero errors;
  the service exited successfully and the pool reported no known data errors.
- [x] Activate and validate the encrypted offsite Borg backup to the Hetzner Storage Box. Atlas uses the
  dedicated SSH identity, pinned ED25519 host key, Vault-backed `repokey` encryption, and a locked
  non-login `borg` account with no sudo or supplementary groups. The initial snapshot-consistent backup,
  Borg repository check, and temporary-directory restore completed successfully; the restored `Archive`
  tree matched the live data, and temporary snapshots and mounts were removed. The exported recovery key
  was copied offline. Daily backup retries and logging, 30 daily, 8 weekly and 12 monthly archives,
  compaction, and monthly repository checks are enabled. Runs report a ZFS-based estimated percentage.
  On 2026-09-30 a successful incremental run also removed the stale 2026-09-29 snapshot and its own
  temporary snapshot after exit; the earlier `RuntimeDirectory` cleanup failure is resolved.
- [x] Populate `/zpool/archive` with the currently available data so offsite and offline backup tests run
  against a representative load.
- [x] Evaluate Borg against the populated pool. The 2026-09-29 archive took 1 h 32 min for 2.18 TB
  original / 2.04 TB compressed data, with 13.49 GB deduplicated size; retention and compaction
  succeeded. On 2026-09-30 a subsequent incremental archive completed in about 22 seconds with
  successful cleanup. The monitor reported 37% Storage Box quota used. These are observed runs, not
  a guarantee of future duration or compression ratio.
- [x] Add the UUID-bound offline USB backup with versioned rsync, locking, capacity checks, verification,
  safe unmounting and a tested restore procedure; never trigger it for an arbitrary USB disk. The
  LUKS/ext4 identities were read-only verified; the manual service and 45Drives Alerts reminder timer were
  deployed on Atlas. Interactive LUKS unlock is part of the manual service; only the reminder is
  scheduled for the first Saturday of each month at 10:00 Europe/Rome via the existing 45Drives
  notifier. A manual test produced an Alerts notification, not an email. The first USB attempt failed
  on a `security.selinux` xattr and was interrupted; the xattr filter is deployed and the temporary
  recursive snapshot and open LUKS mapper were cleaned up. A later run reported checksum verification
  and published the USB version, but failed while removing host-namespace ZFS snapshot mounts. Those
  exact mounts and snapshots were cleaned up. An `ExecStopPost` helper now removes only the named
  temporary snapshot after the backup process exits. A new full run checksum-verified and published a
  USB version; the service ended successfully, the mapper closed, no temporary USB snapshot remained,
  and the pool was healthy. On 2026-09-25 an independent, read-only USB restore test copied one file from
  the published `atlas/latest` version into `/var/tmp` and matched contents, owner, mode, size, mtime and
  POSIX ACL. The temporary copy and mount were removed, the mapper closed, and the pool remained healthy.
- [x] Test restores independently from a ZFS snapshot, Borg, and the offline USB backup before relying on
  any backup path. The earlier Borg temporary-directory restore passed. On 2026-09-25 a separate,
  read-only ZFS snapshot test restored one file to `/var/tmp`, confirmed matching contents, ownership,
  mode, mtime and ACL, then removed its temporary copy and on-demand mount. This is a file-level smoke
  test, not full dataset recovery. An independent USB file restore passed on 2026-09-25 with matching
  content and metadata; the later scaled OS-rebuild rehearsal is documented under Priority 2.
- [x] Add monitoring and alerting for pool health, scrub/resilver, SMART data, temperatures, free space,
  snapshot/local-backup growth, Hetzner Storage Box quota, and failed maintenance or backup timers.
  The half-hourly Atlas health monitor and systemd final-failure hooks are deployed. A live probe
  found no issues; the service and timer succeeded, and a labelled 45Drives Alerts test notification
  was submitted. Alerts are deduplicated; email delivery is not claimed. The Storage Box quota probe
  runs `df -m` over the dedicated pinned-key SSH identity and does not open the Borg repository.
  The failed-job hook was corrected to pass the literal systemd unit name; its expansion was verified
  on Atlas, but a new real failure notification has not been deliberately triggered.

### Priority 2 - NAS operability and recovery
- [x] Document and test disaster recovery in `docs/atlas-recovery.md`: the operator confirmed Vault
  and Borg recovery material is available offline; provisional targets are RPO 24h/RTO 72h. On
  2026-09-30 an isolated small Rocky VM was rebuilt with the Atlas Ansible roles, imported its
  preserved RAIDZ2 pool without force/rewind, and restored a file from the preserved snapshot;
  the second Ansible run was idempotent. Earlier independent production ZFS, USB, and Borg file
  restore tests remain separate evidence. A production-size full restore, unclean import, and
  measured 24h/72h compliance are not claimed.
- [x] Define a controlled Rocky kernel/OpenZFS update and reboot procedure in
  `docs/atlas-updates.md`. The first real change-window execution is not yet
  validated; the procedure never reboots automatically or upgrades pool features.
- [x] Add the Atlas-initiated least-privilege Prometheus backup pull: Prometheus exposes only prepared
  read-only dumps through a dedicated account and Atlas retains the private SSH key, pinned host key,
  atomic pull, verification, retention and systemd service/timer. The dedicated key/account and unit
  files are deployed; live read-only SSH, shell denial, and write denial were verified. On 2026-09-30
  a manual export, Atlas pull, checksum verification, and temporary restore passed; both SQLite
  databases passed integrity checks and a restored Git repository passed `git fsck`. Both daily
  timers are enabled for 02:00/03:00 Europe/Rome. On 2026-10-01 their first scheduled export and
  pull succeeded: Atlas verified the payload checksum and published `20261001T000001Z` as `latest`.
- [x] Decide whether a common SMB/NFS namespace is required: no. `Archive` (SMB) and `photobook` (NFS)
  remain intentionally distinct; `docs/atlas-sharing-decision.md` records the decision. No ACL or export
  change is authorized by this decision.

### Priority 3 - Service expansion
- [x] Populate `/zpool/media/music` and validate Navidrome. On 2026-09-30, 21,158 files
  (93,937,810,350 regular-file bytes) were copied from `/zpool/archive/Music` using a temporary
  ZFS snapshot; a checksum-based rsync dry run found no differences or extra files. Navidrome saw
  all files through its read-only mount, completed a scan, indexed 18,168 tracks, and responded
  over HTTP. Some imported playlists still reference obsolete Windows paths. The source was left
  intact and the temporary snapshot was removed.
- [x] Schedule a daily, non-deleting copy from `Archive/Music` to the separate Navidrome music
  dataset. The rootless `atlas-music-sync.timer` is enabled for 00:45 Europe/Rome; a manual
  idempotent service run succeeded on 2026-10-01. The first scheduled run triggered at
  00:45 CEST on 2026-10-02 and exited successfully (`Result=success`, status 0); the next
  run is scheduled for 2026-10-03 00:45 CEST.
- [x] Design the staged Prometheus-to-Atlas Gitea migration in `docs/atlas-gitea-migration.md`.
  The approved topology keeps NPM on Prometheus and moves HTTPS and public SSH (TCP/2222) together;
  Gitea runs as an `admin`-owned rootless user Quadlet on Atlas with an internal `gitea` user.
  The rootful-to-rootless data-layout
  conversion passed an isolated restore rehearsal. The later partial cutover is tracked below.
- [x] Prepare the dedicated Atlas Gitea dataset, non-login UID/GID 1101 with a separate rootless Podman
  sub-ID range, and disabled user Quadlet. On 2026-10-01 the targeted Ansible run and a second idempotent
  run passed; the generated unit was inactive, with no staging HTTP/SSH listener. POSIX ACLs on only the
  service-namespace parents grant this account traversal without access to sibling datasets.
- [x] Perform an isolated rootless restore rehearsal from the verified Prometheus backup. On 2026-10-01
  the SHA-256-checked selective extraction and path/SSH conversion succeeded; SQLite `quick_check`
  passed, all 33 repositories passed `git fsck`, and source/target public SSH host-key fingerprints
  matched. The pinned rootless image answered HTTP and listened on internal SSH/2222 with
  `--network none`; the temporary container was removed and the Quadlet stayed inactive. A second
  restore run made no changes. This is a rehearsal copy, not the final consistent cutover copy.
- [x] Verify ZFS and Borg coverage of the staged Gitea dataset. On 2026-10-01 the managed recursive
  hourly snapshot `atlas-auto-hourly-20261001T193401Z` included it, and the managed incremental
  Borg archive `atlas-20261001T193420Z` included its database. A private one-file restore from
  each independently matched the staged database and passed SQLite `quick_check`; temporary files
  and snapshot mounts were removed, the Borg service ended successfully, and the pool was healthy.
- [x] Include the new Gitea dataset in a UUID-bound offline USB version and test a file restore
  before accepting production writes. The operator's 2026-10-01 manual run published version
  `20261001T201220Z-254397` successfully on 2026-10-02. Its Gitea database was restored to a
  temporary directory from a read-only mount: contents, owner, group, mode, size, mtime and POSIX
  ACL matched, and SQLite `quick_check` passed. Temporary files and mounts were removed, LUKS
  was closed, and the pool remained healthy. A redundant run was stopped during verification;
  its temporary snapshot was cleaned up and the service's resulting failed state was reset.
- [x] Install a separate opt-in final Gitea export helper on Prometheus. Its 2026-10-01 targeted
  deployment and `bash -n` passed while Gitea and NPM stayed running. It refuses an active export
  timer, stops only Gitea, verifies SQLite, publishes a checksum-verified Gitea-only version for
  Atlas' existing pull, and leaves the source stopped on success. It was invoked on 2026-10-02
  after the export timer was stopped; version `20261002T071525Z` was pulled and verified on Atlas.
- [x] Prepare the Atlas final-restore gate without replacing the rehearsal: it accepts only a
  checksum-verified `gitea-cutover` export, refuses a running target, stages and validates the new
  layout before replacing the marked rehearsal, and rolls back a failed swap. Synthetic success
  and rollback tests passed on 2026-10-01. On 2026-10-02 the final gate replaced the rehearsal;
  SQLite `quick_check`, all 33 repository `git fsck` checks, checksum and SSH host-key comparison passed.
- [x] Start the rootless Atlas Gitea Quadlet and move the primary HTTPS route. On 2026-10-02 Atlas
  answered HTTP 200 through the Aegis gateway. NPM stayed on Prometheus; its variable upstream
  required a managed Nginx `server_proxy.conf` override because runtime DNS ignores Compose
  `extra_hosts`. The primary public HTTPS page and API returned 200, and `git ls-remote` succeeded
  for a representative repository after NPM restart; the Navidrome and Syncthing Proxy Hosts also
  responded. The source
  Gitea container was removed from the desired Compose stack without deleting its data; the
  Prometheus backup export timer resumed for NPM only. A post-cutover recursive ZFS snapshot and
  encrypted Borg archive `atlas-20261002T073044Z` completed successfully.
- [x] Move the live Gitea Quadlet and dataset from the legacy host `gitea` account to `admin`
  after a disposable snapshot-copy test of the pinned derived image. On 2026-10-02 the explicit
  outage run stopped only legacy Gitea, made safety snapshot
  `zpool/services/data/gitea@gitea-owner-migration-20261002T100104`, changed dataset ownership,
  and validated loopback staging (HTTP 200, internal `gitea` UID/GID 1000, SQLite `quick_check`)
  before promoting the `admin` Quadlet. Production LAN and public HTTPS returned 200; Navidrome
  and Syncthing remained active, the pool was healthy, and the normal Gitea run changed nothing.
  The old host account and data on Prometheus remain preserved; the old Atlas Quadlet and its
  parent-dataset traverse ACL were removed. A subsequent normal run changed nothing.
- [x] Validate public Gitea SSH/2222 and an authenticated read from Ikaros. After the VPS
  firewall was opened on 2026-10-02, TCP/2222 connected, the public ED25519 host-key
  fingerprint matched Atlas, Gitea authenticated `fscotto` using the `ikaros` key, and
  `git ls-remote` returned HEAD for `fscotto/infra.git` over public SSH.
- [x] Validate authenticated SSH pull and push. On 2026-10-02 the operator reported both
  operations working through the public SSH endpoint; the earlier agent-run `git ls-remote`
  remains the independent read-only check. The agent did not perform a test push.
- [x] Validate Gitea login and write via HTTPS. On 2026-10-03 the operator confirmed
  authenticated web login and Git clone/pull/push through the public HTTPS endpoint. Do not
  restart the stale source Gitea after Atlas has accepted writes.
- [x] Design and deploy the empty temporary Atlas Nextcloud/ONLYOFFICE stack on 2026-10-03.
  The operator explicitly authorized empty internal service startup before the first scrub;
  this does not close the scrub or protection checks. Four rootless Quadlets, separate
  component datasets, pinned images/apps, Vault secrets, standard fabio/chiara users, a
  separate application admin and the Famiglia folder are deployed. Cron and internal Office
  connection checks succeeded; repeat deployment changed nothing. See `docs/atlas-nextcloud.md`.
- [x] Complete the authorized empty-stack public cutover on 2026-10-03 after operator
  DNS/NPM configuration. Both hostnames passed TLS and HTTPS redirects; authenticated
  web login, WebDAV, private-file isolation, Famiglia cross-user create/read/update/delete and
  CalDAV/CardDAV discovery passed. The Office connector and public health/API asset passed.
  Temporary test files were removed; no iCloud data was imported.
- [x] Test a manual consistent Nextcloud backup and isolated restore on 2026-10-04.
  Paused application writers and cron, copied app/config/custom apps/themes and files,
  dumped PostgreSQL, restored database roles and verified authenticated DAV contents,
  account recovery and Famiglia permissions. Test containers had no external network,
  published ports or live data mounts; they and the temporary restore copy were removed.
  See `docs/atlas-nextcloud-recovery-test.md`; this is not recurring Borg/USB recovery evidence.
- [x] Integrate consistent Nextcloud bundles with recurring Borg and operator-started USB
  backups, two-version local retention, interruption recovery and failure monitoring.
  On 2026-10-04 Borg archive `atlas-20261004T095255Z` succeeded; its new bundle was
  extracted from Hetzner and restored in isolation with checksums, accounts, Famiglia
  permissions and authenticated DAV verified. No production database was replaced.
- [x] Validate a new USB version and restore its consistent Nextcloud bundle. On
  2026-10-04 USB version `20261004T101101Z-3420114` completed successfully; bundle
  `20261004T100959Z-3415600` was read-only extracted, checksum-verified and restored
  in isolation. Accounts, Famiglia permissions and authenticated DAV passed. The
  test copy/containers were removed, LUKS closed and the pool remained healthy.
- [ ] Complete Nextcloud desktop/mobile editing and synchronization acceptance before family import.
  iCloud migration and future Uranus transfer remain separate operations, not playbook flags.
- [x] Move Gitea canonical HTTPS and SSH hostname to `git.fscotto.co` on
  2026-10-03 through Ansible. Only Gitea restarted; second run changed nothing.
  HTTPS and authenticated SSH reads returned the same repository HEAD.
  The new NPM hostnames passed TLS/HTTP checks; old DuckDNS Proxy Hosts were
  observed disabled. Details are in `docs/domain-fscotto-co.md`.
- [x] Confirm login on the new Gitea hostname and update remaining client remotes/integrations.
  The operator confirmed completion on 2026-10-03; the agent did not perform a test push.
- [x] Remove obsolete DuckDNS NPM Proxy Hosts, unused certificates and the old upstream override.
  The operator confirmed completion on 2026-10-03; no new agent runtime check was performed.
- [x] Review and remove completed one-time procedures from the playbook.
  The operator confirmed completion on 2026-10-03.
- [x] Retire Prometheus' local DuckDNS updater on 2026-10-03 through Ansible:
  the five-minute cron entry and private updater/log directory were removed.
  Provisioning support was subsequently removed entirely; repeat cleanup changed nothing. HTTPS services, private NPM
  administration and the export timer stayed healthy. The external name and Vault token
  remain untouched for possible future use on a local host.
- [ ] Keep `atlas_manage_media_stack` disabled until the future Immich deployment has validated `/dev/dri`,
  container paths, and the required Vault database secret.

### Priority 4 - Optional workflows
- [x] Deploy the declared Atlas iCloudPD state dataset and inactive rootless `admin` Quadlet.
  Photos belong under `/zpool/archive/Pictures/iCloudPD`; private config/MFA state belongs in
  `zpool/services/data/icloudpd`. Photobook remains reserved for Immich. Ansible now renders
  `icloudpd.conf` with the Apple ID from the existing Vault key, but does not store the password
  or manage MFA. Automatic startup was approved on 2026-10-03; the Quadlet now
  uses `WantedBy=default.target` and Ansible keeps the service running.
  The isolated no-network layout test is documented in
  `docs/atlas-icloudpd-migration.md`. On 2026-10-02 Atlas deployment and a second idempotent run
  passed; no app config existed at deployment. A manual first start on 2026-10-02 generated
  `icloudpd.conf`; an Ansible run then replaced it with a private mode-0600 Vault-backed template
  and an idempotent second run. The image later expanded the config, so Ansible now seeds it
  only when absent and maintains the declared fields. Its launcher requires `traceroute`; the
  rootless Quadlet grants only `NET_RAW`, tested in isolation and after restart. The service
  was subsequently initialized interactively; initial ingestion is tracked below.
- [x] Retire Aegis iCloudPD completely. The operator authorized deleting its Quadlet,
  `/var/lib/icloudpd` data, and MFA state despite an unaudited container overlay. After two
  interactive-sudo runs on 2026-10-02, the unit is `not-found`/`inactive`, the Quadlet and state
  directory are absent, and AdGuard remains active. The temporary retirement tasks have since
  been removed from the Aegis role; it no longer manages iCloudPD.
- [x] Validate Atlas iCloudPD authentication and initial ingestion. On 2026-10-03 the active
  rootless service logged `All photos and videos have been downloaded` at 02:16 and reported
  completion for the user. The destination held 11,658 files (86,020,430,015 bytes); the preceding 24h
  logs showed download activity without authentication failures or errors. A later read-only check
  found the service still active. This confirms the initial download, not the next daily cycle.
- [x] Declare HEIC decoding for Fedora graphical desktops without converting the originals on Atlas.
  The Fedora role installs RPM Fusion Free with a pinned signing-key fingerprint and
  `libheif-freeworld` on Ikaros and Nymph. The package was confirmed installed on Ikaros on
  2026-10-03; Nymph deployment and an actual image-opening test were not observed.
- [ ] Validate Atlas iCloudPD filesystem/SELinux/SMB access, the next daily sync, ZFS/Borg/USB
  backup inclusion, and isolated restore of photos and private state. A recursive hourly snapshot
  of `zpool/archive` exists after ingestion, but no iCloudPD-specific backup version or restore
  has been verified. The first monthly scrub remains a separate open data-protection check.

## Prometheus NPM Quadlet cutover
- [x] Stage a rootful NPM Quadlet using the exact running image and the existing data/certificate
  mounts, bridge subnet, public HTTP/HTTPS ports, and loopback-only administration port.
  The generated service depends on `server-web-network.service` and is wanted by `multi-user.target`.
- [x] Take and verify the stopped-source export before switching owners. Version
  `20261003T091009Z` was pulled to Atlas and its NPM SQLite database checked in isolation.
- [x] Cut over NPM to `prometheus-npm.service` on 2026-10-03. The legacy Compose unit is inactive
  and disabled; the Quadlet is active with zero recorded restarts. Public Gitea and Syncthing
  HTTPS returned 200 with valid TLS, while public TCP/81 remained unreachable.
- [x] Validate the post-cutover backup path. The export and Atlas pull published
  `20261003T091633Z`; checksum, SQLite `quick_check`, ten proxy hosts, six certificate records,
  both Quadlet files were present, and the complete Let's Encrypt tree (70 regular files plus
  12 symlinks) matched the live data. A targeted normal Ansible run changed nothing. Details and rollback
  boundaries are in `docs/prometheus-npm-quadlet.md`.
- [x] Remove only unused Gitea, Navidrome and PostgreSQL images with opt-in
  Ansible tasks on 2026-10-03. Second run changed nothing; NPM stayed active
  with zero restarts, HTTP/HTTPS passed, backup timer and SSH proxy stayed active.
  This image-only step preserved data and fallback; the later approved deletion is tracked below. Validation:
  `ansible-playbook ansible/site.yml --limit prometheus --tags server_image_cleanup --check --diff -e server_legacy_image_cleanup=true`
- [x] Complete explicitly approved old-data and Compose fallback removal on 2026-10-03.
  Backup paths and mount dependencies were reconciled before deletion; repeat cleanup changed
  nothing. The normal Compose/template/helper check did not recreate retired files.
  A separately approved manual export/pull published `20261003T112906Z`; checksum and isolated
  SQLite restore passed with ten proxy hosts and both Quadlet definitions. NPM, primary HTTPS,
  WireGuard, SSH proxy and backup timer remained healthy; existing backup archives were preserved.
- [x] Retire the unused secondary Gitea hostname `git.ov-ad3410.infomaniak.ch`
  on 2026-10-03. Its NPM Proxy Host was already soft-deleted and had no
  associated certificate. Its Ansible domain and runtime override were removed;
  nginx -t and reload passed without restarting NPM. Primary HTTPS returned 200
  with valid TLS. At that step only `git.fscotto.duckdns.org` remained declared;
  the subsequent domain transition and operator-confirmed cleanup are tracked above.
- [ ] Observe the first scheduled export and Atlas pull after the cutover; the manual end-to-end
  cycle passed, but the next unattended cycle has not yet occurred.

## Cerberus Management Node (Deferred)
`cerberus` is postponed until the office in the new house is physically set up. It is not an inventory
host and this section is a design and implementation backlog, not authorization to provision it early.

The planned node is a Lenovo ThinkCentre M700 Tiny with an Intel Core i3-6100T, 8 GB RAM, a 256 GB SSD,
and native 1 Gbps Ethernet. It will connect to a multi-input KVM switch using a passive DisplayPort-to-HDMI
cable, sharing the monitor and peripherals with Ikaros. Fedora Sericea (immutable Fedora with the Sway
Wayland compositor) is the intended OS. Cerberus is an isolated management plane: a dedicated Toolbox
environment will run Ansible for future `uranus` cluster provisioning. Rootless Podman will host Grafana,
Prometheus, and Loki. The 256 GB local SSD is the hot tier retaining metrics and logs for 30 days; scheduled,
validated exports of older historical data will use a dedicated Atlas NFS dataset as cold storage.

### Implementation plan
- [ ] Confirm the office, KVM switch, passive DisplayPort-to-HDMI path, shared monitor/peripherals, and native
  1 Gbps Ethernet are physically operational before adding Cerberus to inventory.
- [ ] Install and update Fedora Sericea with Sway; document the immutable-host lifecycle and keep host changes
  declarative rather than treating the base OS as a mutable workstation.
- [ ] Model Cerberus as its own host with independent platform, role, desktop, network, and storage inputs;
  do not repurpose Ikaros variables or make it a Uranus cluster member.
- [ ] Provision an isolated Toolbox-based Ansible controller with the required collections and a reproducible
  project checkout; define its least-privilege SSH access, known-host handling, and Vault workflow without
  storing secrets in the image or repository.
- [ ] Define the explicit Uranus provisioning workflow from Cerberus, including inventory boundaries,
  validation-only runs, and separate approval for any destructive cluster operation.
- [ ] Design rootless Podman/Quadlet services for Grafana, Prometheus, and Loki, including persistent local
  state, service ownership, LAN exposure/authentication, resource limits, updates, and backups.
- [ ] Size and enforce a 30-day local hot-retention policy for metrics and logs on the 256 GB SSD; validate
  actual disk growth and alert before capacity exhaustion.
- [ ] Create and validate a dedicated Atlas NFS cold-storage dataset and least-privilege export for Cerberus;
  do not use a broad existing share or couple it to unrelated Atlas application state.
- [ ] Implement scheduled, idempotent exports of data older than 30 days to the Atlas NFS cold tier, with
  locking, capacity checks, integrity verification, retention rules, failure monitoring, and a tested restore.
- [ ] Validate management-plane recovery: rebuild Cerberus, restore observability history from Atlas, and
  confirm that Uranus provisioning can resume without depending on unreproducible local state.

## Coding Agent Notes
- Shared agent definitions and lifecycle flags live in `ai_agents` in `ansible/inventory/group_vars/all.yml`.
- Shared agent dotfiles live in `ai_agents_dotfiles`; rendered configs live in `ai_agents_templates`.
- Every `ai_agents.<agent>` entry has independent `install_enabled`, `deploy_enabled`, and `uninstall_enabled` flags. Installation and removal must not both be true for the same agent; the common pre-task fails before changes when they conflict.
- Fedora, Void desktop, and WSL workstation profiles consume the shared agent definitions; do not duplicate package entries in profile-specific vars. IBM Bob on the workstation follows its own flags.
- WSL (`deadalus`) installs Claude Code, Codex and the Cline CLI; every other managed agent (including IBM Bob) is disabled and selected for removal through host overrides. `cline_deploy_enabled: true` also keeps Cline's cross-tool AGENTS pointer, global rules, and shared `~/.config/ai` context deployed on the host for the ecaas/cdp devcontainer bind mounts. Existing user state remains untouched.
- `ikaros` and `nymph` remove Codex, Gemini CLI and Cline through the `role_personal_workstation` group vars; their directories stay, so the devcontainer generator's `--agents auto` still selects them there until those directories are gone.
- `dotfiles_common` deploys `ai_agents_dotfiles` and renders `ai_agents_templates` only when deployment is enabled.
- On `ikaros` and `nymph` npm packages are global in the Homebrew prefix and installed as the user (`fedora_npm_executable`, `fedora_npm_user`, `fedora_npm_environment`); elsewhere they are global for root.
- Removal is limited to the managed npm packages and `/usr/local/bin/bob`; never remove agent dotfiles, instructions, credentials, or user data.
- Hosts declaring `ollama_models` (currently `ikaros` and `nymph`, tag `ollama`) run Ollama as a rootless
  user Quadlet (`ollama.service`, digest-pinned `ollama_image`) published only on
  `127.0.0.1:11434`, with `/dev/dri` for Vulkan, `ollama_context_length`, and models under
  `~/.local/share/ollama`. Ansible also writes `~/.config/opencode/opencode.jsonc`, merged over
  the shared `opencode.json`, without changing OpenCode's default model. The Fedora `ollama`
  package is not used: its version cannot pull current models.
- Keep `.config/ai/` as the common instruction source; update agent-specific entrypoints to reference it rather than duplicating instruction text.
- Fedora desktop AI apps (`chatgpt_desktop`, `opencode_desktop`, `cline_desktop`) follow the same lifecycle pattern through `ai_desktop_apps` in `ansible/inventory/group_vars/fedora.yml`, applied by one looped task (`packages_fedora/tasks/ai_desktop_app.yml`) driven by each entry's `repo` or `rpm` definition; `install_enabled` and `uninstall_enabled` are independent per app and mutually exclusive (enforced by the common pre-task).
- ChatGPT desktop is retired with removal selected by default so leftovers converge away on graphical hosts; Cline Desktop is retired through `desktop_gnome` group vars (install off, removal on); OpenCode Desktop keeps removal selected by default because Cline replaced it.
- Desktop-app removal deletes only managed artifacts: the RPM package (`chatgpt`, `opencode`, `cline`), ChatGPT's managed repository and signing key, and every cached download; it never removes user data, GNOME favorites, or the npm-managed CLI counterparts.

## Tooling Notes
- Install local tooling with:
  - `python3 -m pip install ansible ansible-lint yamllint shellcheck-py`
  - `ansible-galaxy collection install -r ansible/collections/requirements.yml`
- Required collections currently include `ansible.posix`, `community.general` and `containers.podman`.
- `.yamllint` treats `line-length` as a warning at 120 chars and disables `document-start` and `comments-indentation`.

## When Updating Docs
- Keep `README.md` and `AGENTS.md` aligned when workflows materially change.
- If you add a new operational area, also add the narrowest validation command for it.
- Call out checks you could not run and any follow-up verification needed.

## Aegis Fedora IoT Notes
- `aegis` is a remote Fedora IoT Raspberry Pi 4 node. Bootstrap it once with
  `ansible/bootstrap/aegis.bu`; the remaining configuration is applied by `profile_aegis` over SSH.
- Fedora IoT is immutable. Do not add it to mutable Fedora package or shared dotfile roles.
- `profile_aegis` owns the `nfs-utils` and `wireguard-tools` rpm-ostree layers and reports the required reboot
  without initiating it. `wireguard_overlay` then configures Aegis as the WireGuard LAN gateway with persistent IPv4
  forwarding, a scoped inter-zone policy, and source masquerading. It also owns rootful Podman Quadlets, persistent container
  state under `/var/lib`, the Podman auto-update timer, LAN-restricted firewalld rules, and SSH hardening. Keep
  `aegis_lan_subnet`, `aegis_adguard_web_port`, and `aegis_network_connection_uuid` host-specific;
  SSH permits only the declared
  key-authenticated users, never root or password authentication. Keep Apple IDs and other
  credentials in Vault and use `no_log` for their rendering.
- `aegis_adguard_web_port` defaults to `80`. The initial AdGuard Home wizard port `3000` is intentionally unmanaged: open and close it manually only while
  completing initial setup. Disable the local systemd-resolved stub through `profile_aegis` before
  AdGuard binds port 53; keep
  `/etc/resolv.conf` linked to `/run/systemd/resolve/resolv.conf`. LAN clients may use AdGuard, but
  Aegis must use the independent upstream DNS declared by `aegis_host_dns_servers` so Greenboot does
  not depend on the AdGuard container during startup.
- Aegis iCloudPD has been retired and is no longer managed by this role. Its service, Quadlet,
  data, and MFA state were removed with the operator's explicit authorization.

## Project Devcontainer Generator
- `cmd/devcontainer/` generates standalone per-project language configurations;
  it does not replace existing deadalus ecaas/cdp provisioning or remove host tools.
- Keep shared Git/agent behavior documented in `docs/project-devcontainers.md`.
- Focused validation: `go -C cmd/devcontainer test ./...`.
- Real engine builds, host credential forwarding and Fedora SELinux/Podman checks
  require target-host validation; do not report generator tests as runtime evidence.

- `devcontainer_generator` builds the CLI natively on Fedora graphical desktops
  and development workstations and installs it in `~/.local/bin/devcontainer-gen`.
  The name is not `devcontainer`: that belongs to the official Dev Container CLI, and
  `~/.local/bin` precedes `/usr/local/bin` in `PATH`. The role also installs
  `@devcontainers/cli` (pinned in `devcontainer_generator_cli_npm_version`), removes a stale
  `~/.local/bin/devcontainer` generator binary, and deploys the `~/.local/bin/dc` wrapper that
  injects `--docker-path` for `up`, `build`, `exec` and `set-up`.
  Validate with `ansible-playbook ansible/site.yml --limit ikaros --tags devcontainer_generator --check --diff`;
  check mode skips compilation and binary installation explicitly.
