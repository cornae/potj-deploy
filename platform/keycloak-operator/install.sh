#!/usr/bin/env bash
# Install or upgrade the Keycloak operator (cluster-wide variant, one per
# cluster) into namespace keycloak-operator, from the manifests vendored in
# manifests/ (keycloak/keycloak-k8s-resources, tag in VERSION), with the
# patches in kustomization.yaml.
#
# Usage: platform/keycloak-operator/install.sh
#        platform/keycloak-operator/install.sh --update-manifests  # re-vendor VERSION
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
version="$(cat "${here}/VERSION")"
namespace="keycloak-operator"   # fixed in manifests/kustomization.yml

if [ "${1:-}" = "--update-manifests" ]; then
  base="https://raw.githubusercontent.com/keycloak/keycloak-k8s-resources/${version}/kubernetes/cluster-wide"
  for f in kustomization.yml kubernetes.yml \
    keycloaks.k8s.keycloak.org-v1.yml \
    keycloakrealmimports.k8s.keycloak.org-v1.yml \
    keycloakoidcclients.k8s.keycloak.org-v1.yml \
    keycloaksamlclients.k8s.keycloak.org-v1.yml; do
    curl -fsSL -o "${here}/manifests/${f}" "${base}/${f}"
  done
  echo "Vendored keycloak-k8s-resources ${version}; review the diff and commit."
  exit 0
fi

kubectl create namespace "${namespace}" --dry-run=client -o yaml | kubectl apply -f -
# The CRDs are too large for client-side apply's last-applied annotation.
kubectl apply --server-side --force-conflicts -k "${here}"
kubectl wait --for=condition=Established --timeout=2m \
  crd/keycloaks.k8s.keycloak.org crd/keycloakrealmimports.k8s.keycloak.org
kubectl -n "${namespace}" rollout status deployment/keycloak-operator --timeout=5m
echo "Keycloak operator ${version} ready in ${namespace}"
