# syntax=docker/dockerfile:1

# display: Selkies streaming an X display to the browser. It starts its own
# Xvfb and shares the X socket (/tmp/.X11-unix) with the workspace container,
# whose apps draw on it. Runs as UID 1000, the workspace user, so both sides
# can use the socket. Ports, login and window manager come from the template.

ARG DEBIAN_IMAGE=debian:13-slim

FROM ${DEBIAN_IMAGE} AS fetch
RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates curl \
  && rm -rf /var/lib/apt/lists/*
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
WORKDIR /tmp/fetch
ARG TARGETARCH
# renovate: datasource=github-releases depName=selkies-project/selkies
ARG SELKIES_VERSION=2.3.0
RUN base="https://github.com/selkies-project/selkies/releases/download/${SELKIES_VERSION}"; \
  file="selkies-${SELKIES_VERSION}-${TARGETARCH}.deb"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/SHA256SUMS" | grep " ${file}\$" | sha256sum -c -; \
  mv "${file}" /tmp/selkies.deb

FROM ${DEBIAN_IMAGE}

ARG USERNAME=coder
ARG USER_UID=1000
ARG USER_GID=1000

ENV DEBIAN_FRONTEND=noninteractive

# xrdb (x11-xserver-utils) and xsettingsd are how Selkies applies the
# browser's DPI; without them HiDPI clients get a 1x session.
RUN --mount=type=bind,from=fetch,source=/tmp/selkies.deb,target=/tmp/selkies.deb \
  apt-get update \
  && apt-get install -y --no-install-recommends \
    /tmp/selkies.deb \
    dbus \
    x11-xserver-utils \
    xauth \
    xsettingsd \
  && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid ${USER_GID} ${USERNAME} \
  && useradd --uid ${USER_UID} --gid ${USER_GID} --create-home --shell /bin/bash ${USERNAME} \
  && install -d -m 1777 /tmp/.X11-unix

# Given arguments, selkies only attaches to a display, and `selkies session`
# would also start a desktop here, where no app runs. So this starts the
# bundle's Xvfb, which carries Selkies' resize patches, then the server, and
# exits when either does.
# - A restart leaves the last X server's lock and socket behind, and Xvfb
#   refuses to start over them.
# - With XAUTHORITY set, a fresh cookie is written there and Xvfb admits only
#   it; the template puts that file on the volume the workspace shares.
# - dbus-run-session gives the window manager the session bus it expects.
COPY --chmod=0755 <<'EOF' /usr/local/bin/display-entrypoint
#!/bin/bash
set -euo pipefail
n="${DISPLAY#*:}"
n="${n%%.*}"
rm -f "/tmp/.X${n}-lock" "/tmp/.X11-unix/X${n}"

auth=()
if [[ -n "${XAUTHORITY:-}" ]]; then
  # Family ffff matches any hostname, so the cookie works from any container.
  local_auth="$(mktemp)"
  xauth -f "${local_auth}" add ":${n}" . "$(mcookie)"
  : > "${XAUTHORITY}"
  xauth -f "${local_auth}" nlist ":${n}" | sed 's/^..../ffff/' | xauth -f "${XAUTHORITY}" nmerge -
  rm -f "${local_auth}"
  auth=(-auth "${XAUTHORITY}")
fi

/opt/selkies/libexec/selkies/Xvfb ":${n}" -nolisten tcp "${auth[@]}" \
  -screen 0 "${DISPLAY_SIZEW:-1920}x${DISPLAY_SIZEH:-1080}x24" &
until [[ -S "/tmp/.X11-unix/X${n}" ]]; do
  kill -0 "$!" 2>/dev/null || { echo "Xvfb exited before its socket appeared" >&2; exit 1; }
  sleep 0.2
done

dbus-run-session -- selkies "$@" &
trap 'kill $(jobs -p) 2>/dev/null' TERM INT
set +e
wait -n
status=$?
kill $(jobs -p) 2>/dev/null
wait
exit "${status}"
EOF

ENV DISPLAY=:0
USER ${USERNAME}
WORKDIR /home/${USERNAME}
ENTRYPOINT ["/usr/local/bin/display-entrypoint"]
