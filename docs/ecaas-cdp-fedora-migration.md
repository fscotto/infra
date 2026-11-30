# Ecaas/cdp devcontainer Fedora base migration (design)

Status: design only. The migration is neither authorized nor implemented; ecaas
and cdp on deadalus still build on the Debian bookworm images documented in
`docs/deadalus-ecaas-devcontainer.md` and `docs/deadalus-cdp-devcontainer.md`.
The per-project generator, by contrast, already runs on Fedora 45 (see
`docs/project-devcontainers.md`). This document records the completed analysis
so the migration can be executed deliberately when the operator authorizes it.

## Why the migration is a final-stage swap

Both Dockerfiles already source every language toolchain as binaries from
pinned stages, so only the Debian final layer changes. The toolchain stages
stay untouched, which keeps the exact versions the workspaces rely on:

- `maven:${workstation_maven_version}-eclipse-temurin-{11,25}` (Maven 3.9.16)
- `node:22.23.4-bookworm-slim` (ecaas) and
  `node:${workstation_cdp_node_version}-bookworm-slim` (cdp, 20.18.3)
- `mcr.microsoft.com/devcontainers/java:21-bookworm` copied to `/opt/jdk-21`
  (ecaas language servers; already a stage copy today)
- `mcr.microsoft.com/devcontainers/java:{11,25}-bookworm` for the default JDK
- kubectl 1.37.1 and Helm 4.2.2 as checksum-pinned static binaries, already
  distro-agnostic
- `claude-code@2.1.312` and `cline@3.0.74` installed with npm at build time

Binaries built on bookworm (glibc 2.36) run on Fedora 45 by glibc forward
compatibility, and the official Node.js binaries require glibc 2.28 or newer.

## Planned changes

1. The final stage becomes `registry.fedoraproject.org/fedora:45` with the dnf
   package list used by the generator (`bash-completion ca-certificates curl
   fzf git git-delta git-lfs gnupg2 less openssh-clients procps-ng ripgrep
   sudo zoxide`). The base image ships no `vscode` user, so the Dockerfile
   creates it with passwordless sudo exactly like the generator does.
2. ecaas gains a `jdk11` stage (`mcr.microsoft.com/devcontainers/java:11-bookworm`)
   copied to the same `/usr/lib/jvm/msopenjdk-current` path with `JAVA_HOME`
   and `PATH` set; cdp does the same with `java:25-bookworm`. The Microsoft
   OpenJDK vendor therefore does not change.
3. The `devcontainer.json` templates need no change: `java.jdt.ls.java.home`
   (`/opt/jdk-21`), `java.configuration.runtimes`
   (`/usr/lib/jvm/msopenjdk-current`), the mounts, `remoteUser` and the
   docker-outside-of-docker feature all keep working through the preserved
   paths.
4. Architecture detection moves from `dpkg --print-architecture` to `uname -m`
   (x86_64 to amd64, aarch64 to arm64) in the kubectl, Helm and glab blocks;
   the pinned SHA-256 checksums stay.
5. `git-delta` comes from the Fedora repositories, replacing the
   checksum-pinned `.deb`.
6. Decision point, `glab`: either the Fedora package (1.131.0 on Fedora 45,
   newer than the pinned 1.114.0 but repository-managed like `git-delta`) or
   the pinned release tarball with a SHA-256 checksum for strict pinning.
7. The `bashrc` and `bashrc.aliases` copies and the
   `git config --file /home/vscode/.gitconfig include.path` step are unchanged.

## Required runtime verification on deadalus

- Build both images with Docker CE and reopen both workspaces.
- The docker-outside-of-docker feature on the Fedora base: the feature installs
  the static Docker CLI and is expected to be distribution-agnostic, but it
  must be verified; the fallback is copying the Docker CLI from an official
  `docker:*-cli` stage the way Node is copied.
- Inside both containers: `java -version` (Java 11 on PATH for ecaas),
  `/opt/jdk-21/bin/java -version`, `mvn -v`, `node -v`,
  `kubectl version --client`, `helm version --short`, `glab --version`,
  `delta --version`, `docker info`, and the Git credential include.
- The ecaas/cdp GitLab CA mounts, `~/.m2`, `~/.config/glab-cli`, `~/.kube` and
  the shared rendered Git configuration must behave as today.
- The first real Fedora build of the generator surfaced one Debian-only
  package name (`universal-ctags`); expect the same class of check here and fix
  names against the Fedora repositories.

Validation before a real build:

```sh
ansible-playbook ansible/site.yml --limit deadalus --tags ecaas_devcontainer,cdp_devcontainer --check --diff
```

## Explicitly out of scope

- UBI9 or Rocky 9 bases were evaluated and rejected for these images: the UBI
  package set is too small for the tool list (EPEL for shellcheck, COPR or
  static binaries for the rest), and with every toolchain stage-pinned the base
  distribution choice is low-impact anyway. Fedora 45 keeps the containers
  consistent with the generator and the Fedora hosts.
- `ansible/roles/desktop_ai_media/templates/Containerfile.j2` remains Debian
  (python base, firefox-esr); it is a separate candidate, not part of this
  migration.
