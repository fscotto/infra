# Neovim with devcontainers

Neovim is provisioned on Fedora/GNOME desktops (`profile_desktop_gnome`) as a
LazyVim configuration in `dotfiles/desktop/.config/nvim/`. The configuration
supports two development-container workflows. Emacs remains the declared
authoring editor; this setup adds a container-oriented editing surface, it does
not replace the Emacs configuration.

| Workflow | Neovim runs | Toolchain, LSP, tests run | Requires `--nvim` |
| --- | --- | --- | --- |
| Host editor (default) | on the host | inside the container | no |
| Resident (opt-in) | inside the container | inside the container | yes |

## Prerequisites

Deployed by the playbook:

```sh
ansible-playbook ansible/site.yml --limit ikaros --tags nvim,devcontainer_generator -K
```

- `neovim` (0.12 on Fedora 45), `fd-find` and `lazygit` from
  `fedora_desktop_packages`; `ripgrep`, `gcc`, `make`, `git` and a Nerd Font are
  already part of the desktop profile.
- The official Dev Container CLI (`@devcontainers/cli`, pinned in
  `devcontainer_generator_cli_npm_version`), installed globally through npm.
- The `~/.local/bin/dc` wrapper, which injects `--docker-path` for `up`,
  `build`, `exec` and `set-up`. Override detection with `DEVCONTAINER_ENGINE`.
- On first run the playbook executes `nvim --headless "+Lazy! sync" +qa` once,
  guarded by `~/.local/share/nvim/lazy/LazyVim`, so the first interactive start
  does not need the plugin registry.

A project needs a `.devcontainer/devcontainer.json`. Generate one with
`devcontainer-gen` (see [project devcontainers](project-devcontainers.md)) or
reuse an existing configuration; JSONC files with comments are fine because the
Neovim integration never parses them.

## Default workflow: Neovim on the host

Open Neovim anywhere inside the project and drive the container from it.

| Key | Command | Action |
| --- | --- | --- |
| `<leader>du` | `:DCUp` | start (or reuse) the project container |
| `<leader>dr` | `:DCRebuild` | recreate it with `--remove-existing-container` |
| `<leader>de` | `:DCExec` | run a command inside it (prompts when empty) |
| `<leader>ds` | `:DCShell` | interactive login shell inside it |
| `<leader>di` | `:DCStatus` | show id, name, status and image |
| `<leader>dl` | `:DCLogs` | follow the container logs |
| `<leader>dd` | `:DCDown` | remove the project container |
| `<leader>dn` | `:DCNvim` | open Neovim inside it (resident workflow) |

Typical session:

```vim
:DCUp                    " build and start, or reuse the running container
:DCExec make test        " build and test with the container toolchain
:DCExec bundle install   " any one-off command
:DCShell                 " inspect the environment interactively
```

`:DCExec` accepts everything after the command name, so `:DCExec make -j4 test`
works as written. The command runs as
`devcontainer exec --workspace-folder <root> bash -lc '<command>'`, therefore
shell syntax, pipes and redirections are available. Output lands in a toggleterm
float (a split terminal when toggleterm is unavailable).

Because Neovim stays on the host, the host LSP servers and formatters are used.
That is the pragmatic choice for projects whose language server must match the
container JDK/Node interpreter: run those commands through `:DCExec`, or use the
resident workflow.

## Resident workflow: Neovim inside the container

Regenerate the project once with Neovim support:

```sh
devcontainer-gen ~/src/my-project --language java --nvim --force
```

Then start the container (`:DCUp` or `dc up --workspace-folder .`) and press
`<leader>dn`, or run it directly:

```sh
devcontainer exec --docker-path podman --workspace-folder ~/src/my-project nvim .
```

`:DCNvim` opens a separate terminal window (tmux pane, `gnome-terminal`, `foot`,
`kitty` or `alacritty`) because a Neovim UI cannot be nested inside another. The
tmux branch requires the `tmux` executable, not just an inherited `TMUX_PANE`:
the resident container inherits the host environment, so checking the variable
alone asks crun to exec a binary the image does not have. `--nvim` therefore
installs `tmux` inside the container, and every other branch already probes with
`executable()`. The
session uses the managed host configuration through a read-only mount, so
`lazy-lock.json` cannot be rewritten from the container: update plugins on the
host. Plugin checkouts, compiled treesitter parsers, Mason packages, undo
history and cache are written to the `*-container` host trees listed in
[project devcontainers](project-devcontainers.md#neovim-and-lazyvim) and are
therefore reused across container rebuilds without touching
`~/.local/share/nvim`.

`--nvim` also sets `DEVCONTAINER=1` in the container, which makes the managed
configuration switch to an OSC 52 clipboard (see below).

## Behaviour inside a container

`lua/config/options.lua` detects the runtime through `DEVCONTAINER=1`,
`REMOTE_CONTAINERS`, `CODESPACES`, `/.dockerenv` or `/run/.containerenv` and sets
`vim.g.in_devcontainer`. Inside a container it:

- sends `+`/`*` through OSC 52 instead of a missing X/Wayland clipboard provider;
- moves `undodir` under the container state directory.

Nothing else changes, so the same configuration works in both places.

## Configuration overrides

```lua
-- lua/config/devcontainer.lua is managed; keep local overrides in an unmanaged
-- file loaded after it.
vim.g.devcontainer_cli = "devcontainer"   -- absolute path or another binary
vim.g.devcontainer_engine = "docker"      -- default: podman, then docker
```

The module lives in `lua/devcontainer/`: `cli.lua` discovers the project root
(walking up to `.devcontainer/devcontainer.json`) and builds the CLI arguments,
`terminals.lua` handles terminal spawning, `init.lua` exposes the commands.

## Limitations

- `:DCNvim` needs an `--nvim` project; otherwise `nvim` is missing inside the
  container and the command fails visibly instead of silently degrading.
- The configuration mount is read-only by design. `:Lazy sync` from inside the
  container reports that it cannot write `lazy-lock.json`; sync on the host.
- `lazy-lock.json` is generated on the host by the first plugin sync and is not
  managed by Ansible. Commit it locally if a pinned plugin set is wanted.
- The shared `*-container` trees assume containers with a compatible glibc, like
  the generated Fedora 45 images. Use per-image state trees for other bases.
- `forwardPorts` does not publish ports for the CLI; use `appPort` when a port
  must be reachable from the host outside VS Code.
- SELinux labelling and rootless user namespaces are handled by the CLI on the
  Podman path. Do not install `podman-docker` and do not relabel the home.
- Ansible never starts, stops or rebuilds containers.

## Validation

Host-only checks:

```sh
ansible-playbook ansible/site.yml --limit ikaros --tags nvim --check --diff
ansible-playbook ansible/site.yml --limit ikaros --tags devcontainer_generator --check --diff
nvim --headless "+Lazy! sync" +qa
nvim --headless "+checkhealth" +qa
```

Runtime checks on a generated project (the default workflow needs no image
change):

```sh
devcontainer up --workspace-folder ~/src/my-project
devcontainer exec --workspace-folder ~/src/my-project bash -lc 'make test'
```

Then, from Neovim inside that project: `:DCUp`, `:DCExec make test`,
`:DCShell`, `:DCStatus`, `:DCLogs`, `:DCDown`. The resident workflow repeats the
same checks after regenerating with `--nvim` and running `:DCNvim`.
