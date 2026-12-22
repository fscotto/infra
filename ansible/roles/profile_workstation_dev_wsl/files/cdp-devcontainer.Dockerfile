ARG MAVEN_VERSION=3.9.16
ARG NODE_VERSION=20.18.3
FROM docker.io/library/maven:${MAVEN_VERSION}-eclipse-temurin-25 AS maven
FROM docker.io/library/node:${NODE_VERSION}-bookworm-slim AS node
# Java 25 runs both the application and the language servers.
FROM mcr.microsoft.com/devcontainers/java:25-bookworm AS jdk25
# The docker-outside-of-docker feature is apt-only, so the CLI comes from this stage.
FROM docker.io/library/docker:28-cli AS docker
FROM registry.fedoraproject.org/fedora:45
USER root
RUN dnf -y --setopt=install_weak_deps=False install \
      bash-completion bat ca-certificates curl eza fd-find findutils fish fzf git git-delta git-lfs \
      glab gnupg2 less openssh-clients procps-ng ripgrep sudo tar unzip vim-enhanced which zoxide \
    && dnf clean all \
    && useradd --create-home --shell /usr/bin/fish vscode \
    && echo 'vscode ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/vscode \
    && chmod 0440 /etc/sudoers.d/vscode
COPY --from=jdk25 /usr/lib/jvm/msopenjdk-current/ /usr/lib/jvm/msopenjdk-current/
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
    && mvn -v \
    && node --version \
    && docker --version \
    && docker compose version \
    && docker buildx version \
    && npm install --global --no-audit --no-fund @anthropic-ai/claude-code@2.1.312 cline@3.0.74 \
    && npm cache clean --force \
    && glab --version \
    && delta --version
ARG KUBECTL_VERSION=1.37.1
ARG HELM_VERSION=4.2.2
RUN arch="$(uname -m | sed -e s/x86_64/amd64/ -e s/aarch64/arm64/)" \
    && case "$arch" in \
      amd64) kubectl_sha=65691ff77eb6fa44c908b77a1082c9f092c3b9733b5cefabec0d1104890e21a8; helm_sha=9adafecab4d406853bba163a70e9f104f47dbbf65ce24b7653bae7e36150bcb6 ;; \
      arm64) kubectl_sha=ff749f4b78d9c4f1ec87307df9b50119ed819e2094aa9810cb9acffc3286c8c7; helm_sha=78803142087a0069fa4b50d3f32a84d3ef25c14d1ee8a40fbccf86a6216d2f36 ;; \
      *) echo "Unsupported architecture for kubectl/helm: $arch" >&2; exit 1 ;; \
    esac \
    && curl -fsSL --retry 3 "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${arch}/kubectl" -o /tmp/kubectl \
    && echo "$kubectl_sha  /tmp/kubectl" | sha256sum -c - \
    && install -m 0755 /tmp/kubectl /usr/local/bin/kubectl \
    && curl -fsSL --retry 3 "https://get.helm.sh/helm-v${HELM_VERSION}-linux-${arch}.tar.gz" -o /tmp/helm.tgz \
    && echo "$helm_sha  /tmp/helm.tgz" | sha256sum -c - \
    && tar -xzf /tmp/helm.tgz -C /tmp "linux-${arch}/helm" \
    && install -m 0755 "/tmp/linux-${arch}/helm" /usr/local/bin/helm \
    && rm -rf /tmp/kubectl /tmp/helm.tgz "/tmp/linux-${arch}" \
    && kubectl version --client \
    && helm version --short
RUN install -d /usr/share/fish/vendor_completions.d \
    && kubectl completion fish > /usr/share/fish/vendor_completions.d/kubectl.fish \
    && helm completion fish > /usr/share/fish/vendor_completions.d/helm.fish
# Pinned release: Starship is not reliably available from the Fedora repositories.
ARG STARSHIP_VERSION=1.28.1
RUN arch="$(uname -m)" \
    && case "$arch" in \
      x86_64) starship_sha=e37c84a07c3ed34da273934c2474380ddac1f1c67a6593051e8a938b04e3e168 ;; \
      aarch64) starship_sha=d75976c3c9dc52da148657e7615ac04f7aa93ae0c87e5c67cd938e252812bdb4 ;; \
      *) echo "Unsupported architecture for starship: $arch" >&2; exit 1 ;; \
    esac \
    && curl -fsSL --retry 3 "https://github.com/starship/starship/releases/download/v${STARSHIP_VERSION}/starship-${arch}-unknown-linux-musl.tar.gz" -o /tmp/starship.tgz \
    && echo "$starship_sha  /tmp/starship.tgz" | sha256sum -c - \
    && tar -xzf /tmp/starship.tgz -C /usr/local/bin starship \
    && rm /tmp/starship.tgz \
    && starship --version
# Docker would create the parents of the ~/.config and ~/.local bind mounts as
# root and fish could not write its state there.
RUN install -d -o vscode -g vscode /home/vscode/.config /home/vscode/.config/fish \
      /home/vscode/.local /home/vscode/.local/share /home/vscode/.local/share/fish
COPY --chown=vscode:vscode fish/ /home/vscode/.config/fish/
COPY --chown=vscode:vscode starship.toml /home/vscode/.config/starship.toml
COPY --chown=vscode:vscode bashrc /home/vscode/.bashrc
COPY --chown=vscode:vscode bashrc.aliases /home/vscode/.bashrc.aliases
USER vscode
# Keep this file writable so VS Code can register its Git credential helper.
RUN git config --file /home/vscode/.gitconfig include.path /run/ecaas-git/gitconfig
