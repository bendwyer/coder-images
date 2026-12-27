# syntax=docker/dockerfile:1

# workspace: base plus every project's tools, so one workspace serves work
# that spans Kubernetes, Terraform, Ansible and container images. Each tool
# is built in its own stage and lands in its own /opt/tools/<name> layer, so a
# bump rebuilds and pulls only that layer. base's profile.d puts every
# /opt/tools/<name>/bin on PATH.

ARG DEBIAN_IMAGE=debian:13-slim
# renovate: datasource=docker depName=golang
ARG GO_VERSION=1.27.5
# renovate: datasource=docker depName=ghcr.io/astral-sh/uv
ARG UV_VERSION=0.13.17

FROM golang:${GO_VERSION}-trixie AS golang
FROM ghcr.io/astral-sh/uv:${UV_VERSION} AS uv

# Shared toolbox for the download stages; none of it reaches the final image.
FROM ${DEBIAN_IMAGE} AS fetch
RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates curl libatomic1 unzip xz-utils \
  && rm -rf /var/lib/apt/lists/*
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
WORKDIR /tmp/fetch

# Tools with no upstream checksum are built with go install, which checks
# every module against the Go checksum database instead.
FROM golang AS gobuild
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
ENV CGO_ENABLED=0 GOFLAGS=-trimpath

# Python tools: one uv environment per tool family, each with its own
# interpreter, built at the path it runs from. bin/ holds only wrappers for
# the entry points, which put the environment first on PATH as activating it
# would, so the environments' own python and activate stay off the login PATH.
FROM ${DEBIAN_IMAGE} AS pybuild
COPY --from=uv /uv /usr/local/bin/uv
RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates git \
  && rm -rf /var/lib/apt/lists/*
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
ENV PYTHON_VERSION=3.13
ENV UV_LINK_MODE=copy UV_PYTHON_PREFERENCE=only-managed UV_NO_CACHE=1
# pyenv <family> installs the interpreter and an empty environment.
COPY --chmod=0755 <<'EOF' /usr/local/bin/pyenv
#!/bin/bash
set -euo pipefail
dir="/opt/tools/$1"
UV_PYTHON_INSTALL_DIR="${dir}/python" uv python install --no-bin "${PYTHON_VERSION}"
UV_PYTHON_INSTALL_DIR="${dir}/python" uv venv --python "${PYTHON_VERSION}" "${dir}/venv"
EOF
# pyexpose <family> <command>... writes a wrapper in bin/ for each command.
COPY --chmod=0755 <<'EOF' /usr/local/bin/pyexpose
#!/bin/bash
set -euo pipefail
dir="/opt/tools/$1"
shift
install -d "${dir}/bin"
for cmd in "$@"; do
  test -x "${dir}/venv/bin/${cmd}"
  printf '#!/bin/sh\nPATH="%s:$PATH" exec "%s" "$@"\n' \
    "${dir}/venv/bin" "${dir}/venv/bin/${cmd}" > "${dir}/bin/${cmd}"
  chmod 0755 "${dir}/bin/${cmd}"
done
EOF

# --- Kubernetes ---------------------------------------------------------------

# Matches the cluster it manages, so Renovate leaves it alone; it moves with cluster upgrades.
FROM fetch AS kubectl
ARG TARGETARCH
ARG KUBECTL_VERSION=1.36.4
RUN base="https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${TARGETARCH}"; \
  curl -fsSLO "${base}/kubectl"; \
  echo "$(curl -fsSL "${base}/kubectl.sha256")  kubectl" | sha256sum -c -; \
  install -D -m 0755 kubectl /opt/tools/kubectl/bin/kubectl; \
  install -d /opt/tools/kubectl/share/bash-completion/completions; \
  /opt/tools/kubectl/bin/kubectl completion bash > /opt/tools/kubectl/share/bash-completion/completions/kubectl

FROM fetch AS helm
ARG TARGETARCH
# renovate: datasource=github-releases depName=helm/helm
ARG HELM_VERSION=4.3.3
RUN file="helm-v${HELM_VERSION}-linux-${TARGETARCH}.tar.gz"; \
  curl -fsSLO "https://get.helm.sh/${file}"; \
  curl -fsSL "https://get.helm.sh/${file}.sha256sum" | sha256sum -c -; \
  install -d /opt/tools/helm/bin; \
  tar -xzf "${file}" --strip-components=1 -C /opt/tools/helm/bin "linux-${TARGETARCH}/helm"; \
  install -d /opt/tools/helm/share/bash-completion/completions; \
  /opt/tools/helm/bin/helm completion bash > /opt/tools/helm/share/bash-completion/completions/helm

FROM fetch AS yq
ARG TARGETARCH
# renovate: datasource=github-releases depName=mikefarah/yq
ARG YQ_VERSION=4.55.1
# yq's checksums file holds one column per hash type; the order file names them.
RUN base="https://github.com/mikefarah/yq/releases/download/v${YQ_VERSION}"; \
  file="yq_linux_${TARGETARCH}"; \
  curl -fsSLO "${base}/${file}"; \
  col=$(( $(curl -fsSL "${base}/checksums_hashes_order" | grep -nx 'SHA-256' | cut -d: -f1) + 1 )); \
  echo "$(curl -fsSL "${base}/checksums" | awk -v f="${file}" -v c="${col}" '$1 == f { print $c }')  ${file}" | sha256sum -c -; \
  install -D -m 0755 "${file}" /opt/tools/yq/bin/yq; \
  install -d /opt/tools/yq/share/bash-completion/completions; \
  /opt/tools/yq/bin/yq shell-completion bash > /opt/tools/yq/share/bash-completion/completions/yq

FROM gobuild AS age
# renovate: datasource=github-releases depName=FiloSottile/age
ARG AGE_VERSION=1.4.0
RUN GOBIN=/opt/tools/age/bin go install "filippo.io/age/cmd/...@v${AGE_VERSION}"

FROM fetch AS sops
ARG TARGETARCH
# renovate: datasource=github-releases depName=getsops/sops
ARG SOPS_VERSION=3.13.3
RUN base="https://github.com/getsops/sops/releases/download/v${SOPS_VERSION}"; \
  file="sops-v${SOPS_VERSION}.linux.${TARGETARCH}"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/sops-v${SOPS_VERSION}.checksums.txt" | grep " ${file}\$" | sha256sum -c -; \
  install -D -m 0755 "${file}" /opt/tools/sops/bin/sops; \
  install -d /opt/tools/sops/share/bash-completion/completions; \
  /opt/tools/sops/bin/sops completion bash > /opt/tools/sops/share/bash-completion/completions/sops

FROM fetch AS flux
ARG TARGETARCH
# renovate: datasource=github-releases depName=fluxcd/flux2
ARG FLUX_VERSION=2.10.2
RUN base="https://github.com/fluxcd/flux2/releases/download/v${FLUX_VERSION}"; \
  file="flux_${FLUX_VERSION}_linux_${TARGETARCH}.tar.gz"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/flux_${FLUX_VERSION}_checksums.txt" | grep " ${file}\$" | sha256sum -c -; \
  install -d /opt/tools/flux/bin; \
  tar -xzf "${file}" -C /opt/tools/flux/bin flux; \
  install -d /opt/tools/flux/share/bash-completion/completions; \
  /opt/tools/flux/bin/flux completion bash > /opt/tools/flux/share/bash-completion/completions/flux

FROM fetch AS flux-operator
ARG TARGETARCH
# renovate: datasource=github-releases depName=controlplaneio-fluxcd/flux-operator
ARG FLUX_OPERATOR_VERSION=0.65.0
RUN base="https://github.com/controlplaneio-fluxcd/flux-operator/releases/download/v${FLUX_OPERATOR_VERSION}"; \
  file="flux-operator_${FLUX_OPERATOR_VERSION}_linux_${TARGETARCH}.tar.gz"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/flux-operator_${FLUX_OPERATOR_VERSION}_checksums.txt" | grep " ${file}\$" | sha256sum -c -; \
  install -d /opt/tools/flux-operator/bin; \
  tar -xzf "${file}" -C /opt/tools/flux-operator/bin flux-operator; \
  install -d /opt/tools/flux-operator/share/bash-completion/completions; \
  /opt/tools/flux-operator/bin/flux-operator completion bash > /opt/tools/flux-operator/share/bash-completion/completions/flux-operator

FROM fetch AS kubeconform
ARG TARGETARCH
# renovate: datasource=github-releases depName=yannh/kubeconform
ARG KUBECONFORM_VERSION=0.8.0
RUN base="https://github.com/yannh/kubeconform/releases/download/v${KUBECONFORM_VERSION}"; \
  file="kubeconform-linux-${TARGETARCH}.tar.gz"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/CHECKSUMS" | grep " ${file}\$" | sha256sum -c -; \
  install -d /opt/tools/kubeconform/bin; \
  tar -xzf "${file}" -C /opt/tools/kubeconform/bin kubeconform

# Installed under the name kubectl looks up for `kubectl oidc-login`, which Omni kubeconfigs call.
FROM fetch AS kubelogin
ARG TARGETARCH
# renovate: datasource=github-releases depName=int128/kubelogin
ARG KUBELOGIN_VERSION=1.36.5
RUN base="https://github.com/int128/kubelogin/releases/download/v${KUBELOGIN_VERSION}"; \
  file="kubelogin_linux_${TARGETARCH}.zip"; \
  curl -fsSLO "${base}/${file}"; \
  echo "$(curl -fsSL "${base}/${file}.sha256" | cut -d' ' -f1)  ${file}" | sha256sum -c -; \
  unzip -q "${file}" kubelogin; \
  install -D -m 0755 kubelogin /opt/tools/kubelogin/bin/kubectl-oidc_login

FROM fetch AS kustomize
ARG TARGETARCH
# renovate: datasource=github-releases depName=kubernetes-sigs/kustomize
ARG KUSTOMIZE_VERSION=5.8.3
RUN base="https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize%2Fv${KUSTOMIZE_VERSION}"; \
  file="kustomize_v${KUSTOMIZE_VERSION}_linux_${TARGETARCH}.tar.gz"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/checksums.txt" | grep " ${file}\$" | sha256sum -c -; \
  install -d /opt/tools/kustomize/bin; \
  tar -xzf "${file}" -C /opt/tools/kustomize/bin kustomize; \
  install -d /opt/tools/kustomize/share/bash-completion/completions; \
  /opt/tools/kustomize/bin/kustomize completion bash > /opt/tools/kustomize/share/bash-completion/completions/kustomize

# Matches the cluster's Talos version, so Renovate leaves it alone.
FROM fetch AS talosctl
ARG TARGETARCH
ARG TALOSCTL_VERSION=1.14.8
RUN base="https://github.com/siderolabs/talos/releases/download/v${TALOSCTL_VERSION}"; \
  file="talosctl-linux-${TARGETARCH}"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/sha256sum.txt" | grep " ${file}\$" | sha256sum -c -; \
  install -D -m 0755 "${file}" /opt/tools/talosctl/bin/talosctl; \
  install -d /opt/tools/talosctl/share/bash-completion/completions; \
  /opt/tools/talosctl/bin/talosctl completion bash > /opt/tools/talosctl/share/bash-completion/completions/talosctl

# Matches the Omni backend's version, so Renovate leaves it alone.
FROM fetch AS omnictl
ARG TARGETARCH
ARG OMNICTL_VERSION=1.15.1
RUN base="https://github.com/siderolabs/omni/releases/download/v${OMNICTL_VERSION}"; \
  file="omnictl-linux-${TARGETARCH}"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/sha256sum.txt" | grep " ${file}\$" | sha256sum -c -; \
  install -D -m 0755 "${file}" /opt/tools/omnictl/bin/omnictl; \
  install -d /opt/tools/omnictl/share/bash-completion/completions; \
  /opt/tools/omnictl/bin/omnictl completion bash > /opt/tools/omnictl/share/bash-completion/completions/omnictl

FROM fetch AS jsonnet
ARG TARGETARCH
# renovate: datasource=github-releases depName=google/go-jsonnet
ARG JSONNET_VERSION=0.22.0
RUN base="https://github.com/google/go-jsonnet/releases/download/v${JSONNET_VERSION}"; \
  file="go-jsonnet_${JSONNET_VERSION}_linux_${TARGETARCH}.tar.gz"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/checksums.txt" | grep " ${file}\$" | sha256sum -c -; \
  install -d /opt/tools/jsonnet/bin; \
  tar -xzf "${file}" -C /opt/tools/jsonnet/bin jsonnet jsonnetfmt

FROM gobuild AS jb
# renovate: datasource=github-releases depName=jsonnet-bundler/jsonnet-bundler
ARG JB_VERSION=0.6.1
RUN GOBIN=/opt/tools/jb/bin go install -ldflags "-X main.Version=v${JB_VERSION}" \
    "github.com/jsonnet-bundler/jsonnet-bundler/cmd/jb@v${JB_VERSION}" \
  && install -d /opt/tools/jb/share/bash-completion/completions \
  && /opt/tools/jb/bin/jb --completion-script-bash > /opt/tools/jb/share/bash-completion/completions/jb

FROM pybuild AS specify
# renovate: datasource=github-releases depName=github/spec-kit
ARG SPECIFY_VERSION=1.5.1
RUN pyenv specify \
  && uv pip install --python /opt/tools/specify/venv "git+https://github.com/github/spec-kit.git@v${SPECIFY_VERSION}" \
  && pyexpose specify specify

# --- Terraform and CloudFormation --------------------------------------------

FROM fetch AS terraform
ARG TARGETARCH
# renovate: datasource=github-releases depName=hashicorp/terraform
ARG TERRAFORM_VERSION=1.17.3
RUN base="https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}"; \
  file="terraform_${TERRAFORM_VERSION}_linux_${TARGETARCH}.zip"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/terraform_${TERRAFORM_VERSION}_SHA256SUMS" | grep " ${file}\$" | sha256sum -c -; \
  unzip -q "${file}" terraform; \
  install -D -m 0755 terraform /opt/tools/terraform/bin/terraform; \
  install -d /opt/tools/terraform/share/bash-completion/completions; \
  echo 'complete -C /opt/tools/terraform/bin/terraform terraform' \
    > /opt/tools/terraform/share/bash-completion/completions/terraform

# Its own environment: ansible-lint and cfn-lint conflict on jsonschema.
FROM pybuild AS cfn-lint
# renovate: datasource=pypi depName=cfn-lint
ARG CFN_LINT_VERSION=1.64.0
RUN pyenv cfn-lint \
  && uv pip install --python /opt/tools/cfn-lint/venv "cfn-lint==${CFN_LINT_VERSION}" \
  && pyexpose cfn-lint cfn-lint

# --- Node --------------------------------------------------------------------

FROM fetch AS node
ARG TARGETARCH
# renovate: datasource=node-version depName=node
ARG NODE_VERSION=26.15.1
# renovate: datasource=npm depName=corepack
ARG COREPACK_VERSION=0.37.0
# Node stopped bundling corepack in 25, so it is installed beside npm.
RUN case "${TARGETARCH}" in amd64) arch=x64 ;; *) arch="${TARGETARCH}" ;; esac; \
  base="https://nodejs.org/dist/v${NODE_VERSION}"; \
  file="node-v${NODE_VERSION}-linux-${arch}.tar.xz"; \
  curl -fsSLO "${base}/${file}"; \
  curl -fsSL "${base}/SHASUMS256.txt" | grep " ${file}\$" | sha256sum -c -; \
  install -d /opt/tools/node; \
  tar -xJf "${file}" --strip-components=1 -C /opt/tools/node \
    "node-v${NODE_VERSION}-linux-${arch}/bin" "node-v${NODE_VERSION}-linux-${arch}/lib"; \
  export PATH="/opt/tools/node/bin:${PATH}"; \
  npm install --global --prefix /opt/tools/node "corepack@${COREPACK_VERSION}"; \
  install -d /opt/tools/node/share/bash-completion/completions; \
  npm completion > /opt/tools/node/share/bash-completion/completions/npm

# --- Python ------------------------------------------------------------------

# General-purpose Python for scripts. uv finds it through python3 on PATH, so
# it needs no UV_* settings, which login shells would drop.
FROM pybuild AS python
RUN UV_PYTHON_INSTALL_DIR=/opt/tools/python/python uv python install --no-bin --compile-bytecode "${PYTHON_VERSION}" \
  && install -d /opt/tools/python/bin \
  && ln -s "$(UV_PYTHON_INSTALL_DIR=/opt/tools/python/python uv python find --no-project "${PYTHON_VERSION}")" /opt/tools/python/bin/python3 \
  && /opt/tools/python/bin/python3 --version

FROM pybuild AS uv-tool
COPY --from=uv /uv /uvx /opt/tools/uv/bin/
RUN install -d /opt/tools/uv/share/bash-completion/completions \
  && /opt/tools/uv/bin/uv generate-shell-completion bash > /opt/tools/uv/share/bash-completion/completions/uv \
  && /opt/tools/uv/bin/uvx --generate-shell-completion bash > /opt/tools/uv/share/bash-completion/completions/uvx

# --- Ansible -----------------------------------------------------------------

# One environment for Ansible and its linter, so the linter sees the same collections.
FROM pybuild AS ansible
# renovate: datasource=pypi depName=ansible-core
ARG ANSIBLE_CORE_VERSION=2.22.1
# renovate: datasource=pypi depName=ansible-lint
ARG ANSIBLE_LINT_VERSION=26.11.1
# renovate: datasource=pypi depName=ansible-pylibssh
ARG ANSIBLE_PYLIBSSH_VERSION=1.4.0
# renovate: datasource=pypi depName=librouteros
ARG LIBROUTEROS_VERSION=4.2.2
# renovate: datasource=pypi depName=netaddr
ARG NETADDR_VERSION=1.3.0
# renovate: datasource=pypi depName=jmespath
ARG JMESPATH_VERSION=1.1.0
RUN pyenv ansible \
  && uv pip install --python /opt/tools/ansible/venv \
    "ansible-core==${ANSIBLE_CORE_VERSION}" \
    "ansible-lint==${ANSIBLE_LINT_VERSION}" \
    "ansible-pylibssh==${ANSIBLE_PYLIBSSH_VERSION}" \
    "librouteros==${LIBROUTEROS_VERSION}" \
    "netaddr==${NETADDR_VERSION}" \
    "jmespath==${JMESPATH_VERSION}" \
  && cd /opt/tools/ansible/venv/bin \
  && pyexpose ansible ansible*

# --- Final image -------------------------------------------------------------

# Pinned by digest so a base publish reaches this image through a Renovate
# bump, not by whichever base happened to be current at build time.
FROM ghcr.io/bendwyer/coder-images/base:2026.12.27@sha256:be44f43e8906a08573ec68e74f8b7ce1a5398853a259e6620778dc5f6201dd45

# Node links libatomic, which slim Debian leaves out.
USER root
RUN apt-get update \
  && apt-get install -y --no-install-recommends libatomic1 \
  && rm -rf /var/lib/apt/lists/*
USER coder

COPY --link --from=kubectl /opt/tools/kubectl /opt/tools/kubectl
COPY --link --from=helm /opt/tools/helm /opt/tools/helm
COPY --link --from=yq /opt/tools/yq /opt/tools/yq
COPY --link --from=age /opt/tools/age /opt/tools/age
COPY --link --from=sops /opt/tools/sops /opt/tools/sops
COPY --link --from=flux /opt/tools/flux /opt/tools/flux
COPY --link --from=flux-operator /opt/tools/flux-operator /opt/tools/flux-operator
COPY --link --from=kubeconform /opt/tools/kubeconform /opt/tools/kubeconform
COPY --link --from=kubelogin /opt/tools/kubelogin /opt/tools/kubelogin
COPY --link --from=kustomize /opt/tools/kustomize /opt/tools/kustomize
COPY --link --from=talosctl /opt/tools/talosctl /opt/tools/talosctl
COPY --link --from=omnictl /opt/tools/omnictl /opt/tools/omnictl
COPY --link --from=jsonnet /opt/tools/jsonnet /opt/tools/jsonnet
COPY --link --from=jb /opt/tools/jb /opt/tools/jb
COPY --link --from=specify /opt/tools/specify /opt/tools/specify
COPY --link --from=terraform /opt/tools/terraform /opt/tools/terraform
COPY --link --from=cfn-lint /opt/tools/cfn-lint /opt/tools/cfn-lint
COPY --link --from=node /opt/tools/node /opt/tools/node
COPY --link --from=uv-tool /opt/tools/uv /opt/tools/uv
COPY --link --from=python /opt/tools/python /opt/tools/python
COPY --link --from=ansible /opt/tools/ansible /opt/tools/ansible
