#!/bin/sh
# Runs in a Fedora container: compiles /build/emacs.tar.xz for the prefix $PREFIX
# and leaves the result in /build/stage.
set -eu

dnf -y --setopt=install_weak_deps=False install \
  gcc make tar xz gzip autoconf texinfo \
  gtk3-devel gnutls-devel libxml2-devel ncurses-devel sqlite-devel librsvg2-devel \
  libwebp-devel libjpeg-turbo-devel libpng-devel libtiff-devel giflib-devel \
  harfbuzz-devel cairo-devel dbus-devel systemd-devel libacl-devel zlib-devel \
  alsa-lib-devel libgccjit-devel libselinux-devel

mkdir /tmp/emacs
tar -C /tmp/emacs --strip-components=1 -xf /build/emacs.tar.xz
cd /tmp/emacs
# The disabled features need libraries that neither GNOME nor Silverblue ships.
./configure --prefix="$PREFIX" --with-pgtk --with-modules --with-native-compilation=aot \
  --without-tree-sitter --without-libotf --without-m17n-flt --with-gpm=no
make -j"$(nproc)"

rm -rf /build/stage
make install DESTDIR=/build/stage
# The GNOME session may not have ~/.local/bin in PATH.
sed -i "s|Exec=emacs |Exec=$PREFIX/bin/emacs |" "/build/stage$PREFIX"/share/applications/*.desktop
