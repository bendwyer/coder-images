#!/bin/bash
# Run by CI in the built image as `bash -l`. Starts the real entrypoint and
# checks that it brings up an X server a client can use and Selkies' port.
set -euxo pipefail

[[ "$(id -u)" == 1000 ]]
selkies --version

XAUTHORITY="$(mktemp -d)/Xauthority"
export DISPLAY=:0 XAUTHORITY
# A stale lock and socket, as a restart leaves behind.
echo 999999 > /tmp/.X0-lock
: > /tmp/.X11-unix/X0

display-entrypoint --port=8080 --enable-basic-auth=false --wm=true &
pid=$!
for _ in $(seq 60); do
  (echo > /dev/tcp/127.0.0.1/8080) 2>/dev/null && break
  sleep 1
done
(echo > /dev/tcp/127.0.0.1/8080)

xrandr --current | head -n 1
selkies resize 1280x720
grep -q 'current 1280 x 720' <<< "$(xrandr --current)"
if XAUTHORITY=/dev/null xrandr --current; then exit 1; fi

kill "${pid}"
wait "${pid}" || true
