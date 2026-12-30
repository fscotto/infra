#!/usr/bin/env sh
# Remove programming-language tools from a Fedora host, one group at a time.
# The toolchains belong in the devcontainer of each project. The playbook never
# removes them: this script is run by hand and dnf asks before each removal.
#
# gcc, make and Node.js are left out on purpose: Emacs depends on gcc, gcc on
# make, akmods builds the NVIDIA driver with both, and the Dev Container CLI
# runs on Node.js.

set -eu

GROUPS_AVAILABLE="rust go c-cpp python shell"

usage() {
  cat <<EOF
Usage: ${0##*/} [--apply] GROUP...

Groups: $GROUPS_AVAILABLE, or all.
Without --apply the script only lists what is installed.
EOF
}

packages_of() {
  case "$1" in
    rust) echo "rustup rust cargo clippy rustfmt rust-analyzer rust-src" ;;
    go) echo "golang gopls delve golangci-lint" ;;
    c-cpp) echo "gcc-c++ clang-tools-extra cmake cscope ctags valgrind libasan libubsan fontconfig-devel freetype-devel libX11-devel libXft-devel" ;;
    python) echo "uv ruff ty" ;;
    shell) echo "shfmt nodejs-bash-language-server" ;;
  esac
}

apply=false
selected=""
for argument in "$@"; do
  case "$argument" in
    --apply) apply=true ;;
    -h | --help)
      usage
      exit 0
      ;;
    all) selected=$GROUPS_AVAILABLE ;;
    rust | go | c-cpp | python | shell) selected="$selected $argument" ;;
    *)
      printf 'Error: unknown argument: %s\n' "$argument" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ -z "$selected" ]; then
  usage >&2
  exit 2
fi
if [ "$(id -u)" -eq 0 ]; then
  echo "Error: run it as your user; it calls sudo for dnf" >&2
  exit 1
fi
if ! command -v dnf >/dev/null 2>&1; then
  echo "Error: this script supports only hosts with dnf" >&2
  exit 1
fi

for group in $selected; do
  printf '\n== %s ==\n' "$group"

  installed=""
  for package in $(packages_of "$group"); do
    # A name can be virtual, so ask for the package that provides it.
    if name=$(rpm -q --whatprovides --queryformat '%{NAME}\n' "$package"); then
      installed="$installed $(printf '%s\n' "$name" | sort -u | tr '\n' ' ')"
    fi
  done
  if [ -z "$installed" ]; then
    echo "Packages: none installed"
  else
    # shellcheck disable=SC2086 # Collapse the spaces.
    echo Packages: $installed
    if $apply; then
      # shellcheck disable=SC2086 # One argument per package.
      sudo dnf remove $installed || echo "Packages of $group kept"
    fi
  fi

  # rustup keeps the toolchains in the home, outside the package manager.
  if [ "$group" = rust ] && [ -x "$HOME/.cargo/bin/rustup" ]; then
    echo "Toolchain: ~/.rustup and ~/.cargo, with every program installed by cargo:"
    ls "$HOME/.cargo/bin"
    if $apply; then
      "$HOME/.cargo/bin/rustup" self uninstall || echo "Toolchain kept"
    fi
  fi
done

if ! $apply; then
  printf '\nNothing was removed: add --apply to remove.\n'
fi
