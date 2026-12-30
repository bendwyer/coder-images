#!/bin/bash
# Run by CI in the built image as `bash -l`, so PATH comes from profile.d as in a login shell.
set -euxo pipefail

kubectl version --client
kubectl oidc-login --version
talosctl version --client --short
omnictl --version
flux --version
sops --version --disable-version-check
claude --version
jq --version
[[ "$(echo 'a: 1' | yq '.a')" == 1 ]]
[[ "$(command -v python3)" == /opt/tools/python/bin/python3 ]]
python3 -c 'import json, ssl, sqlite3'

# Completions are found beside each tool's bin directory, as an interactive shell would.
# shellcheck source=/dev/null
source /usr/share/bash-completion/bash_completion
for cmd in kubectl talosctl omnictl flux sops yq; do
  _comp_load "${cmd}"
  complete -p "${cmd}"
done
