#!/bin/bash
# Run by CI in the built image as `bash -l`, so PATH comes from profile.d as in a workspace terminal.
set -euxo pipefail

[[ "$(id -u)" == 1000 ]]

git --version
gh --version
op --version
claude --version
docker --version
docker buildx version
docker compose version
tmux -V
vim --version | head -n 1
dig -v
ping -V
free --version
ps --version
echo '2+2' | bc

# gh signs in with Coder's token, also when another program runs it, and keeps
# a token that is already set.
stub="$(mktemp -d)"
printf '#!/bin/sh\necho stub-token\n' > "${stub}/coder"
chmod +x "${stub}/coder"
[[ "$(PATH="${stub}:${PATH}" timeout 10 gh auth token)" == stub-token ]]
[[ "$(PATH="${stub}:${PATH}" GH_TOKEN=preset gh auth token)" == preset ]]

# Completions are found beside each tool's bin directory, as an interactive shell would.
# shellcheck source=/dev/null
source /usr/share/bash-completion/bash_completion
for cmd in gh op docker git; do
  _comp_load "${cmd}"
  complete -p "${cmd}"
done
