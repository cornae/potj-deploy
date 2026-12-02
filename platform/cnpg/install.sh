#!/usr/bin/env bash
# Install or upgrade the CloudNativePG operator (cluster-scoped, once per
# cluster) into namespace cnpg-system.
#
# Usage: platform/cnpg/install.sh
set -euo pipefail

# CloudNativePG 1.30.2. The operand images are pinned in the charts
# (ghcr.io/cloudnative-pg/postgresql:18.7-*-trixie).
CHART_VERSION="0.29.2"
NAMESPACE="${CNPG_NAMESPACE:-cnpg-system}"
here="$(cd "$(dirname "$0")" && pwd)"

helm repo add cnpg https://cloudnative-pg.github.io/charts --force-update >/dev/null
helm upgrade --install cnpg cnpg/cloudnative-pg \
  --version "${CHART_VERSION}" \
  --namespace "${NAMESPACE}" --create-namespace \
  --values "${here}/values.yaml" \
  --wait --timeout 10m

kubectl wait --for=condition=Established --timeout=2m \
  crd/clusters.postgresql.cnpg.io
echo "CloudNativePG operator ${CHART_VERSION} ready in ${NAMESPACE}"
