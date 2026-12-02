#!/usr/bin/env bash
# Build the three local images and import them into the k3d cluster:
#   potj/server:dev, potj/assets:dev  (prompts-on-the-job)
#   potj/gomcp:dev                    (gomcp)
#
# Usage: scripts/build-images.sh
#   env: POTJ_SRC (../prompts-on-the-job), GOMCP_SRC (../gomcp),
#        K3D_CLUSTER (haven), TAG (dev)
#
# The prompts-on-the-job build takes kik-os, kik-prompts, kik-oidc and
# patterns from sibling checkouts (see its tools/build-local-images.sh) and
# needs `docker buildx` (named build contexts); without a local buildx it
# uses the docker inside a running colima VM. gomcp builds with buildx or
# the classic builder.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
potj_src="$(cd "${POTJ_SRC:-${root}/../prompts-on-the-job}" && pwd)"
gomcp_src="$(cd "${GOMCP_SRC:-${root}/../gomcp}" && pwd)"
cluster="${K3D_CLUSTER:-haven}"
tag="${TAG:-dev}"

echo "==> prompts-on-the-job: potj/server:${tag}, potj/assets:${tag}"
TAG="${tag}" "${potj_src}/tools/build-local-images.sh"

echo "==> gomcp: potj/gomcp:${tag}"
gomcp_args=(-t "potj/gomcp:${tag}" -f "${gomcp_src}/Containerfile" "${gomcp_src}")

# A credsStore whose helper is missing (e.g. Docker Desktop removed) breaks
# every pull. The base images are public, so build with an empty config,
# keeping the current context's endpoint.
docker_config="${DOCKER_CONFIG:-${HOME}/.docker}/config.json"
helper="$(sed -n 's/.*"credsStore"[^"]*"\([^"]*\)".*/\1/p' "${docker_config}" 2>/dev/null || true)"
if [ -n "${helper}" ] && ! command -v "docker-credential-${helper}" >/dev/null 2>&1; then
  echo "docker-credential-${helper} not found; building without the docker config" >&2
  docker_host="$(docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null || true)"
  tmp_config="$(mktemp -d)"
  trap 'rm -rf "${tmp_config}"' EXIT
  export DOCKER_CONFIG="${tmp_config}"
  if [ -n "${docker_host}" ]; then
    export DOCKER_HOST="${docker_host}"
  fi
fi

if docker buildx version >/dev/null 2>&1; then
  docker buildx build --load "${gomcp_args[@]}"
elif command -v colima >/dev/null 2>&1 && colima ssh -- docker buildx version >/dev/null 2>&1; then
  # colima mounts the home directory at the same path inside the VM.
  colima ssh -- docker buildx build --load "${gomcp_args[@]}"
else
  # gomcp's Containerfile works with the classic builder.
  DOCKER_BUILDKIT=0 docker build "${gomcp_args[@]}"
fi

echo "==> importing into k3d cluster ${cluster}"
k3d image import -c "${cluster}" \
  "potj/server:${tag}" "potj/assets:${tag}" "potj/gomcp:${tag}"
