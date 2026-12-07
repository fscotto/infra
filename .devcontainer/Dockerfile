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
USER vscode
RUN git config --global include.path /run/host-gitconfig
