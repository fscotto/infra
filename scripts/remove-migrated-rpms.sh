#!/usr/bin/env sh
# Remove the RPMs, and root's global npm packages, that the playbook no longer
# installs on the GNOME hosts, on the way to Fedora Silverblue. The playbook never
# removes them: run this script by hand after the playbook. dnf asks for
# confirmation, npm does not.

set -eu

# Not used any more.
UNUSED="arm-image-installer bridge-utils gnome-shell-extension-gsconnect playerctl plocate terminus-fonts"
# Replaced by Homebrew: PACKAGE:COMMAND.
HOMEBREW="bat:bat croc:croc entr:entr fastfetch:fastfetch fzf:fzf gh:gh git-delta:delta
  htop:htop nodejs22:node pandoc-cli:pandoc podman-compose:docker-compose rclone:rclone ripgrep:rg tealdeer:tldr
  tmux:tmux vim-enhanced:vim wget1-wget:wget wget2-wget:wget yt-dlp:yt-dlp zoxide:zoxide"
# Global npm packages of root, replaced by those of Homebrew's Node: PACKAGE:COMMAND.
# cline has no replacement: it is no longer used.
NPM="opencode-ai:opencode @anthropic-ai/claude-code:claude cline: @devcontainers/cli:devcontainer"
NPM_ROOT=/usr/local/lib/node_modules
# Replaced by the GNOME Boxes Flatpak, which has its own libvirt and QEMU.
VIRTUALIZATION="gnome-boxes libvirt qemu qemu-img qemu-tools virt-install virt-manager"
# Replaced by files in the home or downloaded: PACKAGE:PATH.
FILES="liberation-fonts-all:/usr/local/share/fonts/liberation-fonts/LiberationMono-Regular.ttf
  vim-fugitive:$HOME/.vim/pack/plugins/opt/vim-fugitive/plugin/fugitive.vim
  emacs-pgtk:$HOME/.local/opt/emacs/bin/emacs
  latexmk:$HOME/.local/bin/latexmk
  texlive-latex:$HOME/.local/bin/lualatex
  texlive-luatex:$HOME/.local/bin/lualatex
  texlive-collection-latexrecommended:$HOME/.local/bin/lualatex
  texlive-ulem:$HOME/.local/bin/lualatex"
# Replaced by a dictionary in the home, unless LibreOffice needs the RPM.
DICTIONARY="$HOME/.local/share/hunspell/it_IT.dic"
# Used by the playbook, but some may have come only as dependencies of the packages
# above: without a mark dnf would remove them too.
STILL_NEEDED="gcc git hunspell libgccjit make openssl poppler-utils"
HOMEBREW_BIN=/home/linuxbrew/.linuxbrew/bin
EXTENSIONS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions"

usage() {
  cat <<EOF
Usage: ${0##*/} [--apply]

Without --apply the script only lists what is installed.
EOF
}

apply=false
for argument in "$@"; do
  case "$argument" in
    --apply) apply=true ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      printf 'Error: unknown argument: %s\n' "$argument" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ "$(id -u)" -eq 0 ]; then
  echo "Error: run it as your user; it calls sudo for dnf" >&2
  exit 1
fi
if ! command -v dnf >/dev/null 2>&1; then
  echo "Error: this script supports only hosts with dnf" >&2
  exit 1
fi

installed=""
add_if_installed() {
  if rpm -q "$1" >/dev/null 2>&1; then
    installed="$installed $1"
  fi
}

# Replaced by a copy in the home: PACKAGE UUID.
add_extension() {
  if [ -f "$EXTENSIONS_DIR/$2/metadata.json" ]; then
    add_if_installed "$1"
  elif rpm -q "$1" >/dev/null 2>&1; then
    echo "Kept: $1, because $2 is not in the home yet. Run the playbook first."
  fi
}

for package in $UNUSED; do
  add_if_installed "$package"
done
for entry in $HOMEBREW; do
  if [ -x "$HOMEBREW_BIN/${entry#*:}" ]; then
    add_if_installed "${entry%:*}"
  elif rpm -q "${entry%:*}" >/dev/null 2>&1; then
    echo "Kept: ${entry%:*}, because Homebrew does not provide it yet. Run the playbook first."
  fi
done
for entry in $FILES; do
  if [ -f "${entry#*:}" ]; then
    add_if_installed "${entry%%:*}"
  elif rpm -q "${entry%%:*}" >/dev/null 2>&1; then
    echo "Kept: ${entry%%:*}, because its replacement is missing. Run the playbook first."
  fi
done
if rpm -q --whatrequires hunspell-it >/dev/null 2>&1; then
  echo "Kept: hunspell-it, because other packages need it."
elif [ -f "$DICTIONARY" ]; then
  add_if_installed hunspell-it
elif rpm -q hunspell-it >/dev/null 2>&1; then
  echo "Kept: hunspell-it, because its replacement is missing. Run the playbook first."
fi
if flatpak info org.gnome.Boxes >/dev/null 2>&1; then
  for package in $VIRTUALIZATION; do
    add_if_installed "$package"
  done
else
  echo "Kept: virtualization packages, because the GNOME Boxes Flatpak is missing. Run the playbook first."
fi
add_extension gnome-shell-extension-appindicator appindicatorsupport@rgcjonas.gmail.com
add_extension gnome-shell-extension-status-icons status-icons@gnome-shell-extensions.gcampax.github.com

npm_installed=""
for entry in $NPM; do
  [ -d "$NPM_ROOT/${entry%:*}" ] || continue
  if [ -z "${entry#*:}" ] || [ -x "$HOMEBREW_BIN/${entry#*:}" ]; then
    npm_installed="$npm_installed ${entry%:*}"
  else
    echo "Kept: npm ${entry%:*}, because Homebrew's Node does not provide it yet. Run the playbook first."
  fi
done

if [ -z "$installed$npm_installed" ]; then
  echo "Nothing to remove."
  exit 0
fi

[ -z "$npm_installed" ] || echo "Installed npm packages in $NPM_ROOT:$npm_installed"
[ -z "$installed" ] || echo "Installed:$installed"
if $apply; then
  # Before dnf, which removes the npm that owns them.
  if [ -n "$npm_installed" ]; then
    # shellcheck disable=SC2086 # One argument per package.
    sudo /usr/bin/npm uninstall --global --prefix "${NPM_ROOT%/lib/node_modules}" $npm_installed
  fi
  if [ -n "$installed" ]; then
    for package in $STILL_NEEDED; do
      if rpm -q "$package" >/dev/null 2>&1; then
        sudo dnf mark user "$package"
      fi
    done
    # shellcheck disable=SC2086 # One argument per package.
    sudo dnf remove $installed
  fi
else
  echo "Nothing was removed: add --apply to remove."
fi
