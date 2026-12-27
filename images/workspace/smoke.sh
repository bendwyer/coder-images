#!/bin/bash
# Run by CI in the built image as `bash -l`, so PATH comes from profile.d as in a workspace terminal.
set -euxo pipefail

# Every tool answers.
kubectl version --client
helm version --short
yq --version
age --version
age-keygen --version
sops --version --disable-version-check
flux --version
flux-operator version --client
kubeconform -v
kubectl oidc-login --version
kustomize version
talosctl version --client --short
omnictl --version
jsonnet --version
jsonnetfmt --version
jb --version
specify --help
terraform version
cfn-lint --version
node --version
npm --version
corepack --version
uv --version
uvx --version
ansible --version
ansible-lint --version

# python3 is the general-purpose one, not a tool environment's own, and uv uses it without a download.
[[ "$(command -v python3)" == /opt/tools/python/bin/python3 ]]
python3 -c 'import json, sys; print(sys.version); assert sys.prefix.startswith("/opt/tools/python/")'
[[ "$(uv run --no-project --no-python-downloads python -c 'import sys; print(sys.base_prefix)')" == /opt/tools/python/* ]]

# Short functional runs: the Python tools import what they need, and the rest do real work.
cd "$(mktemp -d)"

cat > play.yml <<'EOF'
---
- name: Smoke
  hosts: localhost
  gather_facts: false
  tasks:
    - name: Say ok
      ansible.builtin.debug:
        msg: ok
EOF
ansible-playbook -i localhost, -c local play.yml
ansible-lint play.yml
/opt/tools/ansible/venv/bin/python -c 'import librouteros, netaddr, jmespath, pylibsshext'

cat > template.yaml <<'EOF'
AWSTemplateFormatVersion: "2010-09-09"
Resources:
  Bucket:
    Type: AWS::S3::Bucket
EOF
cfn-lint template.yaml

[[ "$(jsonnet -e '{ a: 1 + 1 }.a')" == 2 ]]
[[ "$(echo 'a: 1' | yq '.a')" == 1 ]]
age-keygen -o key.txt 2>/dev/null
[[ "$(echo hello | age -e -i key.txt | age -d -i key.txt)" == hello ]]
node -e 'process.exit(1 + 1 === 2 ? 0 : 1)'
kubectl create configmap smoke --from-literal=a=b --dry-run=client -o yaml \
  | kubeconform -strict -summary -

# Completions are found beside each tool's bin directory, as an interactive shell would.
# shellcheck source=/dev/null
source /usr/share/bash-completion/bash_completion
for cmd in kubectl helm yq sops flux flux-operator kustomize talosctl omnictl jb terraform npm uv uvx; do
  _comp_load "${cmd}"
  complete -p "${cmd}"
done
