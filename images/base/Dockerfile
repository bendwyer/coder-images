# syntax=docker/dockerfile:1

# base: what every Coder Kubernetes workspace needs, whatever it works on:
# a non-root `coder` user, git, Claude Code, Claude Desktop and its runtime,
# gh, op and the Docker CLI. Project tooling belongs in workspace, not here.

ARG DEBIAN_IMAGE=debian:13-slim

# Shared toolbox for the per-tool stages; none of it reaches the final image.
FROM ${DEBIAN_IMAGE} AS fetch
RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates curl gnupg unzip \
  && rm -rf /var/lib/apt/lists/*
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
WORKDIR /tmp/fetch

FROM fetch AS gh
ARG TARGETARCH
# renovate: datasource=github-releases depName=cli/cli
ARG GH_VERSION=2.108.0
RUN base="https://github.com/cli/cli/releases/download/v${GH_VERSION}"; \
  file="gh_${GH_VERSION}_linux_${TARGETARCH}.tar.gz"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/gh_${GH_VERSION}_checksums.txt" | grep " ${file}\$" | sha256sum -c -; \
  install -d /opt/tools/gh/bin; \
  tar -xzf "${file}" --strip-components=2 -C /opt/tools/gh/bin "gh_${GH_VERSION}_linux_${TARGETARCH}/bin/gh"; \
  /opt/tools/gh/bin/gh --version; \
  install -d /opt/tools/gh/share/bash-completion/completions; \
  /opt/tools/gh/bin/gh completion -s bash > /opt/tools/gh/share/bash-completion/completions/gh

FROM fetch AS op
ARG TARGETARCH
# renovate: datasource=custom.onepassword-cli depName=op
ARG OP_VERSION=2.43.0
# 1Password publishes no checksums; each zip carries a detached signature by
# this key instead. The fingerprint is from their install docs.
ARG OP_SIGNER_FINGERPRINT=3FEF9748469ADBE15DA7CA80AC2D62742012EA22
RUN export GNUPGHOME="$(mktemp -d)"; \
  curl -fsSL https://downloads.1password.com/linux/keys/1password.asc | gpg --batch --import; \
  gpg --batch --list-keys --with-colons | grep -qx "fpr:::::::::${OP_SIGNER_FINGERPRINT}:"; \
  curl -fsSLO "https://cache.agilebits.com/dist/1P/op2/pkg/v${OP_VERSION}/op_linux_${TARGETARCH}_v${OP_VERSION}.zip"; \
  unzip -q "op_linux_${TARGETARCH}_v${OP_VERSION}.zip" op op.sig; \
  gpg --batch --verify op.sig op; \
  install -D -m 0755 op /opt/tools/op/bin/op; \
  /opt/tools/op/bin/op --version; \
  install -d /opt/tools/op/share/bash-completion/completions; \
  /opt/tools/op/bin/op completion bash > /opt/tools/op/share/bash-completion/completions/op

FROM ${DEBIAN_IMAGE}

ARG USERNAME=coder
ARG USER_UID=1000
ARG USER_GID=1000

ENV DEBIAN_FRONTEND=noninteractive
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]

# tmux lets a Claude Code Remote Control session outlive the terminal that
# started it. The second group is Claude Desktop's recommends, minus the QEMU
# ones that serve only Cowork's VM, plus the X client tools and fonts it needs
# to draw on the display container's X server.
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    bash \
    bash-completion \
    bind9-dnsutils \
    ca-certificates \
    curl \
    git \
    gnupg \
    iputils-ping \
    jq \
    less \
    locales \
    openssh-client \
    sudo \
    tmux \
    unzip \
    vim \
    wget \
    \
    bubblewrap \
    dbus \
    fonts-noto-color-emoji \
    fonts-noto-core \
    gnome-keyring \
    libasound2t64 \
    libayatana-appindicator3-1 \
    socat \
    x11-utils \
    xauth \
  && sed -i 's/^# *\(en_US.UTF-8\)/\1/' /etc/locale.gen \
  && locale-gen \
  && rm -rf /var/lib/apt/lists/*

ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8
ENV EDITOR=vim

# Non-root `coder` user with passwordless sudo; UID/GID 1000 matches the template
# and the display image, which share the X socket.
RUN groupadd --gid ${USER_GID} ${USERNAME} \
  && useradd --uid ${USER_UID} --gid ${USER_GID} --create-home --shell /bin/bash ${USERNAME} \
  && echo "${USERNAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USERNAME} \
  && chmod 0440 /etc/sudoers.d/${USERNAME}

# Coder terminals are login shells with a fresh environment, so ENV never
# reaches them; profile.d is the hook they honour. Every /opt/tools/<name>/bin
# is picked up here, so an image built on this one adds tools without touching PATH.
# bash-completion looks beside each bin directory on PATH, so a tool's
# completions ship in its own layer, in /opt/tools/<name>/share/bash-completion/completions.
COPY --chmod=0644 <<'EOF' /etc/profile.d/opt-tools.sh
for d in /opt/tools/*/bin; do
  [ -d "$d" ] || continue
  case ":$PATH:" in *":$d:"*) ;; *) PATH="$PATH:$d" ;; esac
done
unset d
export PATH
EOF

RUN install -d -m 0755 /etc/apt/keyrings

# renovate: datasource=deb depName=docker-ce-cli registryUrl=https://download.docker.com/linux/debian?suite=trixie&components=stable&binaryArch=amd64
ARG DOCKER_CLI_VERSION=5:29.10.2-1~debian.13~trixie
# renovate: datasource=deb depName=docker-buildx-plugin registryUrl=https://download.docker.com/linux/debian?suite=trixie&components=stable&binaryArch=amd64
ARG DOCKER_BUILDX_VERSION=0.39.1-1~debian.13~trixie
# renovate: datasource=deb depName=docker-compose-plugin registryUrl=https://download.docker.com/linux/debian?suite=trixie&components=stable&binaryArch=amd64
ARG DOCKER_COMPOSE_VERSION=5.8.1-1~debian.13~trixie
# The CLI only: the daemon is a docker:dind sidecar.
RUN curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
  && echo "deb [signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian trixie stable" \
       > /etc/apt/sources.list.d/docker.list \
  && apt-get update \
  && apt-get install -y --no-install-recommends \
    "docker-ce-cli=${DOCKER_CLI_VERSION}" \
    "docker-buildx-plugin=${DOCKER_BUILDX_VERSION}" \
    "docker-compose-plugin=${DOCKER_COMPOSE_VERSION}" \
  && rm -rf /var/lib/apt/lists/*

# renovate: datasource=deb depName=claude-desktop registryUrl=https://downloads.claude.ai/claude-desktop/apt/stable?suite=stable&components=main&binaryArch=amd64
ARG CLAUDE_DESKTOP_VERSION=19.28495.1
ARG CLAUDE_DESKTOP_SIGNER_FINGERPRINT=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE
# The repo is registered here, so the package must not register a second one.
RUN echo 'CLAUDE_DESKTOP_ADD_REPO="false"' > /etc/default/claude-desktop \
  && curl -fsSL https://downloads.claude.ai/claude-desktop/key.asc -o /etc/apt/keyrings/claude-desktop.asc \
  && gpg --show-keys --with-colons /etc/apt/keyrings/claude-desktop.asc \
       | grep -qx "fpr:::::::::${CLAUDE_DESKTOP_SIGNER_FINGERPRINT}:" \
  && echo "deb [signed-by=/etc/apt/keyrings/claude-desktop.asc] https://downloads.claude.ai/claude-desktop/apt/stable stable main" \
       > /etc/apt/sources.list.d/claude-desktop.list \
  && apt-get update \
  && apt-get install -y --no-install-recommends "claude-desktop=${CLAUDE_DESKTOP_VERSION}" \
  && rm -rf /var/lib/apt/lists/*

# Claude Code, latest apt channel (stable lags too far for current models).
# Last of the apt layers because it moves most often. A system path, so the
# home-volume mount cannot shadow it.
# renovate: datasource=deb depName=claude-code registryUrl=https://downloads.claude.ai/claude-code/apt/latest?suite=latest&components=main&binaryArch=amd64
ARG CLAUDE_CODE_VERSION=2.1.350-1
RUN curl -fsSL https://downloads.claude.ai/keys/claude-code.asc -o /etc/apt/keyrings/claude-code.asc \
  && echo "deb [signed-by=/etc/apt/keyrings/claude-code.asc] https://downloads.claude.ai/claude-code/apt/latest latest main" \
       > /etc/apt/sources.list.d/claude-code.list \
  && apt-get update \
  && apt-get install -y --no-install-recommends "claude-code=${CLAUDE_CODE_VERSION}" \
  && rm -rf /var/lib/apt/lists/*

# One layer per tool, independent of every layer before it, so a bump pulls only its own.
COPY --link --from=gh /opt/tools/gh /opt/tools/gh
COPY --link --from=op /opt/tools/op /opt/tools/op

# Starts Claude Desktop on an X server another container runs, then returns,
# leaving Desktop running. Shared by every way the image is run, so the
# start-up order lives in one place.
# - The login keyring is unlocked from a password file. Without one,
#   gnome-keyring opens a creation prompt that renders blank and hangs
#   Desktop behind it.
# - Desktop reads Xft.dpi only at launch, so it is set before Desktop starts.
# - Closing Desktop's window quits it, so a loop brings it back.
COPY --chmod=0755 <<'EOF' /usr/local/bin/claude-desktop-session
#!/bin/bash
set -euo pipefail
: "${DISPLAY:?}" "${XAUTHORITY:?}" "${XDG_RUNTIME_DIR:?}" "${DBUS_SESSION_BUS_ADDRESS:?}"
password_file="${KEYRING_PASSWORD_FILE:-/etc/gnome-keyring/password}"
log="${XDG_STATE_HOME:-${HOME}/.local/state}/claude-desktop/session.log"
mkdir -p "$(dirname "${log}")"

sudo install -d -m 0700 -o "$(id -u)" -g "$(id -g)" "${XDG_RUNTIME_DIR}"
[[ -S "${XDG_RUNTIME_DIR}/bus" ]] \
  || dbus-daemon --session --address="${DBUS_SESSION_BUS_ADDRESS}" --fork

gnome-keyring-daemon --daemonize --login < "${password_file}" > /dev/null
gnome-keyring-daemon --start --components=secrets > /dev/null

n="${DISPLAY#*:}"
n="${n%%.*}"
for _ in $(seq 120); do
  [[ -S "/tmp/.X11-unix/X${n}" && -s "${XAUTHORITY}" ]] && break
  sleep 1
done
[[ -S "/tmp/.X11-unix/X${n}" ]] || { echo "no X server on ${DISPLAY}" >&2; exit 1; }
xprop -root -f RESOURCE_MANAGER 8s -set RESOURCE_MANAGER "$(printf 'Xft.dpi:\t%s\n' "${DESKTOP_DPI:-192}")"

pgrep -u "$(id -u)" -x claude-desktop > /dev/null && exit 0
nohup setsid bash -c 'while :; do claude-desktop; sleep 2; done' >> "${log}" 2>&1 < /dev/null &
EOF

USER ${USERNAME}
WORKDIR /home/${USERNAME}
