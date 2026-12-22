ARG MAVEN_VERSION=3.9.16
FROM docker.io/library/maven:${MAVEN_VERSION}-eclipse-temurin-11 AS maven
FROM docker.io/library/node:22.23.4-bookworm-slim AS node
# Java 21 runs the language servers only. The final image keeps Java 11 on PATH.
FROM mcr.microsoft.com/devcontainers/java:21-bookworm AS ide
FROM mcr.microsoft.com/devcontainers/java:11-bookworm AS jdk11
# Java 25 runs the Spring Boot language server, which enables CDS only on 25+.
FROM mcr.microsoft.com/devcontainers/java:25-bookworm AS jdk25
# The docker-outside-of-docker feature is apt-only, so the CLI comes from this stage.
FROM docker.io/library/docker:28-cli AS docker
FROM registry.fedoraproject.org/fedora:45
USER root
RUN dnf -y --setopt=install_weak_deps=False install \
      bash-completion ca-certificates curl findutils fish fzf git git-delta git-lfs glab gnupg2 less \
      openssh-clients procps-ng ripgrep sudo tar unzip vim-enhanced which zoxide \
    && dnf clean all \
    && useradd --create-home --shell /usr/bin/fish vscode \
    && echo 'vscode ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/vscode \
    && chmod 0440 /etc/sudoers.d/vscode
COPY --from=jdk11 /usr/lib/jvm/msopenjdk-current/ /usr/lib/jvm/msopenjdk-current/
COPY --from=ide /usr/lib/jvm/msopenjdk-current/ /opt/jdk-21/
COPY --from=jdk25 /usr/lib/jvm/msopenjdk-current/ /opt/jdk-25/
COPY --from=docker /usr/local/bin/docker /usr/local/bin/docker
COPY --from=docker /usr/local/libexec/docker/cli-plugins/ /usr/local/libexec/docker/cli-plugins/
COPY --from=maven /usr/share/maven/ /usr/share/maven/
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm/ /usr/local/lib/node_modules/npm/
ENV JAVA_HOME=/usr/lib/jvm/msopenjdk-current
ENV PATH=${JAVA_HOME}/bin:${PATH}
RUN ln -s /usr/share/maven/bin/mvn /usr/local/bin/mvn \
    && ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
    && java -version \
    && /opt/jdk-21/bin/java -version \
    && /opt/jdk-25/bin/java -version \
    && mvn -v \
    && docker --version \
    && docker compose version \
    && docker buildx version \
    && npm install --global --no-audit --no-fund @anthropic-ai/claude-code@2.1.312 cline@3.0.74 \
    && npm cache clean --force \
    && glab --version \
    && delta --version
# Docker would create the parents of the ~/.config and ~/.local bind mounts as
# root and fish could not write its state there.
RUN install -d -o vscode -g vscode /home/vscode/.config /home/vscode/.config/fish \
      /home/vscode/.local /home/vscode/.local/share /home/vscode/.local/share/fish
COPY --chown=vscode:vscode config.fish /home/vscode/.config/fish/config.fish
COPY --chown=vscode:vscode bashrc /home/vscode/.bashrc
COPY --chown=vscode:vscode bashrc.aliases /home/vscode/.bashrc.aliases
# Docker would create the parent of the contexts bind mount as root and VS Code
# could not write ~/.docker/config.json (credential helper setup).
RUN install -d -o vscode -g vscode /home/vscode/.docker /home/vscode/.docker/contexts
USER vscode
# Keep this file writable so VS Code can register its Git credential helper.
RUN git config --file /home/vscode/.gitconfig include.path /run/ecaas-git/gitconfig
