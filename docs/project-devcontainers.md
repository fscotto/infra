# Reusable project devcontainers

`cmd/devcontainer/` is a Go CLI using only the standard library. The playbook
builds it in a container (see [Ansible deployment](#ansible-deployment)). To build
it by hand where Go 1.22 or newer is available, from an `infra` checkout:

```sh
go -C cmd/devcontainer build -o "$HOME/.local/bin/devcontainer-gen" .
```

Create `~/.local/bin` first if needed and keep it on `PATH`. The resulting binary
has no Python dependency. The name is `devcontainer-gen` on purpose: the official
Dev Container CLI owns `devcontainer`, and `~/.local/bin` precedes `/usr/local/bin`
in `PATH`, so a generator installed under that name would shadow the CLI. Run the
generator on **the development host**, against an existing project:

```sh
devcontainer-gen ~/src/my-project --language go
devcontainer-gen ~/src/my-project --language python --agents codex,cline
devcontainer-gen ~/src/my-project --language c-cpp --agents none
```

## Ansible deployment

On ikaros, nymph or deadalus, from the local `infra` checkout:

```sh
ansible-playbook ansible/site.yml --limit ikaros --tags devcontainer_generator -K
```

Replace the limit with `nymph` or `deadalus` as appropriate. The role
copies the sources into the user's build cache, compiles them in a container of
the pinned official Go image (`devcontainer_generator_go_image`), without network
access or Go modules, and installs
`~/.local/bin/devcontainer-gen` with mode `0755`. Subsequent runs update the
executable only when its contents change. Rebuilds use the Go cache. The same
run also installs the official Dev Container CLI
(`@devcontainers/cli`, version pinned in the role defaults) globally through
npm, removes a stale `~/.local/bin/devcontainer` left by the old generator name,
and deploys the `~/.local/bin/dc` wrapper, which always passes
`--docker-path <engine>` because the CLI has no configuration file or
environment variable for the engine. The role targets Fedora graphical desktops
and Fedora development workstations; it does not start any containers.

Check mode validates packages and source deployment but skips compilation and
binary installation, and reports that limitation explicitly:

```sh
ansible-playbook ansible/site.yml --limit ikaros --tags devcontainer_generator --check --diff
```

Profiles: `c-cpp`, `go`, `rust`, `python`, `node`, `java`, `infra`, `hugo`. They generate
`.devcontainer/devcontainer.json` and `Dockerfile`. The generated
`customizations.vscode.extensions` list combines the profile extensions, the VS
Code extension of each selected agent (`cline` → `saoudrizwan.claude-dev`,
`claude` → `anthropic.claude-code`, `codex` → `openai.chatgpt`, `gemini` →
`Google.geminicodeassist`, `opencode` → `sst-dev.opencode`) and every extension
installed in the local VS Code, captured through `code --list-extensions` at
generation time; regenerate after installing or removing extensions on the
host. GitHub Copilot extensions are never copied, and every generated container
sets `chat.disableAIFeatures` to hide the built-in Copilot Chat; agent extensions
keep their own views. Without a local VS Code on PATH only the profile and agent extensions are
included. Open the project in local VS
Code (in Fedora WSL on deadalus) and choose **Reopen in Container**. The generator
never builds or starts a container, selects a Docker context, modifies application
sources, or removes host packages. Existing `.devcontainer` directories are refused;
`--force` replaces only the two generated files, so commit or back up edits first.
Never keep a stale unsaved editor tab for either generated file: saving it
silently reverts the regenerated content, which has already reinstated the
broken Fedora `dnf` line and has dropped the pinned `shfmt` install once.
After regenerating, close or revert such tabs before rebuilding containers.

The definitions live centrally in the generator; generated files are standalone.
Regenerate explicitly to take updates. Every profile builds on the Fedora 45
base image (`registry.fedoraproject.org/fedora:45`) and installs packages with
dnf, so the container package set matches the Fedora hosts. Language toolchains
come from the Fedora repositories and therefore follow that release: `golang`,
`gopls`, `delve` and `golangci-lint`;
`rust`, `cargo`, `clippy`, `rustfmt`, `rust-analyzer` and `rust-src`; `python3`; `nodejs npm`; `hugo` with
`golang` for Hugo Modules and `nodejs npm` for theme asset pipelines;
`java-21-openjdk-devel` with `maven`; and the C/C++ toolchain (`gcc`, `gcc-c++`,
`clang`, `clangd`, `cmake`, `gdb`, `valgrind`, `ctags` — Universal Ctags —,
`cscope`, `clang-tools-extra` and the address and undefined-behaviour sanitizers).
Regenerating after a base-release bump changes those toolchain versions. The
base image ships no `vscode` user, so the Dockerfile creates it with
passwordless sudo, which keeps the `sudo npm install` postCreateCommand working
in every profile. `git-delta` comes from the Fedora repositories instead of the
checksum-pinned Debian package. Because Fedora's system Python is externally
managed (PEP 668), the Python profile installs `uv`, `ruff` and `ty` into a
dedicated `/opt/python-tools` virtual environment exposed on `PATH`; the `infra`
profile takes `ansible-core`, `ansible-lint`, `yamllint` and `shellcheck` from
the repositories, and that project's collection requirements are installed inside it
separately. Fedora carries no `shfmt` package, so the infra profile installs the
checksum-pinned upstream `mvdan/sh` release binary for `x86_64` and `aarch64`
instead; update the pinned version and digests in the generator to upgrade it.
The `hugo` profile also installs the Dart Sass CLI globally through
npm, because current Hugo transpiles SCSS with an external `sass` executable
that no Hugo package bundles. Agent containers still copy Node from the official
`docker.io/library/node` image into `/usr/local` instead of using the nvm-based
node feature. npm agents other than Claude currently resolve the latest release
at container creation, matching the host lifecycle. Rebuilds are therefore not
bit-for-bit reproducible. Pin image digests and agent versions in generated
project files when a project requires that guarantee. Project-specific
dependencies, ports, services and build commands belong in the project
configuration. Projects generated before the Fedora switch still target Debian:
regenerate them with `--force` and rebuild.

Opening a generated `infra` container shows a redhat.ansible warning until
dismissed: "Python environment discovery is degraded (PET binary missing)".
The Ansible extension probes for `python-env-tools/bin/pet` inside the
`ms-python.vscode-python-envs` install directory, which the universal VSIX
installed inside dev containers does not carry; the working PET binary lives
in the `ms-python.python` package instead. Discovery is not actually broken:
the delegated environments run completes and finds `/usr/bin/python3`, the
only Python the infra profile installs. Keep the Environments extension
delegation enabled, dismiss the warning with "Don't show again" (the flag
persists for the container's lifetime and reappears once after a full
rebuild), and do not click "Disable Environments Extension", which would push
the Ansible extension onto the discovery path it just reported as degraded.

## Rust from Emacs

Emacs runs on the host and the Rust toolchain in the container, so files, Magit
and Projectile keep working on the local project. Commands from any file of it:

| Key | Action |
| --- | --- |
| `C-c d n` | Write `.devcontainer/` with `devcontainer-gen` (asks for the language) |
| `C-c d u` | Build and start the container, then connect `rust-analyzer` |
| `C-c d c` | Run a command in it, such as `cargo build`, with clickable errors |
| `C-c d t` | Open the desktop terminal in it |
| `C-c d s` / `C-c d r` | Stop it / replace it after a configuration change |
| `C-c d i` | Show what is installed, running or missing |

While `rust-analyzer` is not connected, the mode line shows the reason next to
`Rust`: `[no container]`, `[container off]`, `[old container]` (generated before the
project was mounted at its host path) or `[no container tools]`. Once connected it
shows `[eglot:PROJECT]`, and completion starts when indexing ends.

Opening a Rust file never starts a container by itself. The host has no Rust
toolchain, so a project without `.devcontainer/` only gets syntax highlighting.

The `rust` profile mounts the project at its host path instead of
`/workspaces/<name>`, because a language server exchanges absolute file names with
the editor. Rust projects generated earlier need `--force` and `C-c d r`. As the
path is written in `devcontainer.json`, regenerate after moving the project.

Once `rust-analyzer` is connected, with the cursor on a name:

| Key | Action |
| --- | --- |
| `M-.` | Go to its definition |
| `M-?` | List the places that use it |
| `C-c i` | List the implementations of a trait or of a trait method |
| `M-,` | Go back |

The sources that only the container has, such as the standard library, open
read-only through TRAMP, and the same keys work in them.

## Removing toolchains from a host

The playbook does not remove development tools. `scripts/remove-dev-tools.sh` does,
by group (`rust`, `go`, `c-cpp`, `python`, `shell` or `all`):

```sh
scripts/remove-dev-tools.sh rust           # list what is installed
scripts/remove-dev-tools.sh --apply rust   # remove it, with confirmation
```

The playbook no longer installs any of these packages, so they do not come back.
`gcc` and `make` stay on the hosts: Emacs and the NVIDIA module build need them.

## Shared Git and agents

Like the ecaas/cdp model, executables run inside the container and personal
configuration stays on the host. The generator detects existing configuration
paths without reading credentials. With `--agents auto` (the default), it selects
agents whose configuration directories already exist. Explicit agent selection
fails if required directories are missing. Supported agents: `codex`, `cline`,
`opencode`, `claude`, `gemini`. IBM Bob and desktop applications are not included.

Host `~/.gitconfig` is mounted read-only at `/run/host-gitconfig` and included from
a writable container Git config, allowing VS Code to register its credential
helper. Existing `~/.config/git` and `~/.gitignore_global` are mounted read-only.
Git, Git LFS, delta, OpenSSH and GnuPG are installed. VS Code Dev Containers handles
SSH-agent and HTTPS credential-helper forwarding; start VS Code from the host
session with its working agent. No SSH/GPG private-key directories are mounted.
GPG signing needs a functioning agent-forwarding setup and a test with your key;
the generator does not provision it. Host-specific helpers, `pinentry`, external
Git includes, conditional includes and CA paths still need container-compatible
configuration or additional narrowly scoped mounts. Recreate the container after
replacing a bind-mounted configuration file atomically on the host.

The full Bash configuration is mounted read-only when present: `~/.bashrc`,
`~/.bashrc.aliases` and the `~/.bashrc.d` fragment directory land at their host
paths, so interactive shells in the container use the entire host Bash setup.
The portable configuration guards every integration (`zoxide`, `fzf`,
completion, fragment sourcing), so the generated packages cover everything it
references; shell history stays in the container layer and is not shared with
the host.

`~/.config/ai` is mounted read-only when present. Selected agents mount their host
configuration/state directories read-write, including credentials, sessions and
rules; changes inside the container affect the host. OpenCode also shares its
XDG data/state directories. The container user remains `vscode`, with its home set
to the **same absolute path as the generating host**, so Codex's absolute
`model_instructions_file` keeps working. This does not mount the full home.
For a different host home path, regenerate there. Host-only programs referenced
by agent settings are not made available automatically.

Claude also mounts `~/.claude.json` when present and forwards
`ANTHROPIC_AUTH_TOKEN` using `${localEnv:ANTHROPIC_AUTH_TOKEN}` as on deadalus.
Start VS Code from a shell that exports it; no token value is generated. Host
keyring-backed logins require separate integration; sharing a directory does not
forward the desktop keyring. VS Code extension storage is not shared.

Only existing paths are mounted. Regenerate after configuring an additional
agent. Generated files use `${localEnv:HOME}` for mount sources and contain no
credential contents, but do contain the host's absolute home path.

## Runtime and validation

Use a local development container engine. Docker CE is currently provisioned on
deadalus; ikaros explicitly has Podman, while nymph's runtime needs verification.
Podman (5+) works through VS Code's `dev.containers.dockerPath: podman` per the
official Dev Containers documentation: the extension drives the container CLI
and needs neither the `podman-docker` shim nor a daemon socket or `DOCKER_HOST`.
The CLI reaches the same engine through `--docker-path`, either passed
explicitly or injected by the deployed `dc` wrapper
(`dc up --workspace-folder .`, `dc exec --workspace-folder . bash`). Never
install `podman-docker` where docker-ce provides the real Docker CLI
(deadalus). Generation alone does not configure the engine; the `desktop_gnome`
profile deploys `dev.containers.dockerPath: podman` with its managed VS Code
settings only when `vscode_enabled` is true (it is false: on `ikaros` and `nymph`
use `dc` and Emacs instead), while compatible
rootless/UID configuration and SELinux bind-mount access must be validated on the
Fedora target host. Do not recursively relabel the personal home.
No engine socket is mounted inside these containers by default; add access only
for projects that need to launch sibling containers.

Host-side regression checks:

```sh
go -C cmd/devcontainer test ./...
go -C cmd/devcontainer vet ./...
```

On the target host, build/open a generated project, check the language toolchain,
`git config --show-origin --get user.email`, `git ls-remote origin HEAD` against
the expected development remote, and each selected agent's version/login.
Run project tests and verify signing if enabled. These runtime checks require the
real host and are separate from generator tests. Existing ecaas/cdp Ansible
provisioning is unchanged.
