# syntax=docker/dockerfile:1

# admin: base plus the cluster tools, for reaching the cluster from a laptop.
# The tools are copied from workspace, so their versions are pinned only there.

FROM ghcr.io/bendwyer/coder-images/workspace:2026.12.29@sha256:86bf5c450db039d3cf053d378fdb22efe70036ee4d56a46642668eea28eeb502 AS workspace

FROM ghcr.io/bendwyer/coder-images/base:2026.12.28@sha256:83deb06d3fc1e66301b327729bd7a47671f403012f6c039386e1c819466425eb

COPY --link --from=workspace /opt/tools/kubectl /opt/tools/kubectl
COPY --link --from=workspace /opt/tools/kubelogin /opt/tools/kubelogin
COPY --link --from=workspace /opt/tools/talosctl /opt/tools/talosctl
COPY --link --from=workspace /opt/tools/omnictl /opt/tools/omnictl
COPY --link --from=workspace /opt/tools/flux /opt/tools/flux
COPY --link --from=workspace /opt/tools/sops /opt/tools/sops
COPY --link --from=workspace /opt/tools/yq /opt/tools/yq
COPY --link --from=workspace /opt/tools/python /opt/tools/python
