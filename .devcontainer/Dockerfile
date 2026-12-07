FROM docker.io/library/node:22-bookworm-slim AS node
FROM registry.fedoraproject.org/fedora:45
USER root
RUN dnf -y --setopt=install_weak_deps=False install \
    bash-completion ca-certificates curl fzf git git-delta git-lfs gnupg2 less openssh-clients procps-ng ripgrep sudo zoxide ansible-core ansible-lint yamllint shellcheck \
    && dnf clean all
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm/ /usr/local/lib/node_modules/npm/
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
    && node --version && npm --version
RUN useradd --create-home --shell /bin/bash vscode \
    && echo 'vscode ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/vscode \
    && chmod 0440 /etc/sudoers.d/vscode
RUN usermod --home '/home/fscotto' --move-home vscode
ENV HOME="/home/fscotto"
RUN case "$(uname -m)" in \
      x86_64) shfmt_arch=amd64; shfmt_sha256=f2492d84c0608cccadabf7b1f94f0b669352f17c5d19ecac5f1418b6835f5e41 ;; \
      aarch64) shfmt_arch=arm64; shfmt_sha256=80d76b688845a088c186a33842ab92678de473535e8c4a52a8777d0c69bd435a ;; \
      *) echo "unsupported architecture for shfmt: $(uname -m)" >&2; exit 1 ;; \
    esac \
    && curl --fail --location --silent --show-error --output /usr/local/bin/shfmt \
      https://github.com/mvdan/sh/releases/download/v3.15.0/shfmt_v3.15.0_linux_${shfmt_arch} \
    && echo "${shfmt_sha256}  /usr/local/bin/shfmt" | sha256sum --check - \
    && chmod 0755 /usr/local/bin/shfmt \
    && shfmt --version
USER vscode
RUN git config --global include.path /run/host-gitconfig
