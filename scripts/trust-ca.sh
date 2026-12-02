#!/usr/bin/env bash
# Trust the haven-container cluster CA (cert-manager's haven-ca root) on this
# machine, so browsers and curl accept https://*.potj.localhost:8443.
# The root is new for every cluster: run again after cluster-up.
#
# Usage: scripts/trust-ca.sh [--remove]
#   env: KUBE_CONTEXT (current context), CA_NAMESPACE (haven)
#
# macOS: adds the certificate to the login keychain (asks for your
# password). Linux: installs it into the system trust store (sudo).
set -euo pipefail

namespace="${CA_NAMESPACE:-haven}"
secret="haven-ca-root"
name="haven-container-cluster-ca"
context_args=()
if [ -n "${KUBE_CONTEXT:-}" ]; then
  context_args=(--context "${KUBE_CONTEXT}")
fi

remove_macos() {
  local keychain="$1"
  while security find-certificate -c "Haven container cluster CA" "${keychain}" >/dev/null 2>&1; do
    security delete-certificate -c "Haven container cluster CA" "${keychain}" >/dev/null
  done
}

case "$(uname -s)" in
  Darwin)
    keychain="${HOME}/Library/Keychains/login.keychain-db"
    # Remove roots of earlier clusters first (same common name).
    remove_macos "${keychain}"
    [ "${1:-}" = "--remove" ] && { echo "Removed"; exit 0; }
    ;;
  Linux)
    if [ "${1:-}" = "--remove" ]; then
      sudo rm -f "/usr/local/share/ca-certificates/${name}.crt" "/etc/pki/ca-trust/source/anchors/${name}.crt"
      if command -v update-ca-certificates >/dev/null 2>&1; then sudo update-ca-certificates --fresh >/dev/null; fi
      if command -v update-ca-trust >/dev/null 2>&1; then sudo update-ca-trust; fi
      echo "Removed"
      exit 0
    fi
    ;;
  *)
    echo "unsupported OS: $(uname -s)" >&2
    exit 1
    ;;
esac

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
crt="${tmp}/${name}.crt"
kubectl "${context_args[@]}" -n "${namespace}" get secret "${secret}" \
  -o jsonpath='{.data.ca\.crt}' | base64 -d > "${crt}"
[ -s "${crt}" ] || { echo "Secret ${namespace}/${secret} has no ca.crt" >&2; exit 1; }
openssl x509 -in "${crt}" -noout -subject -enddate

case "$(uname -s)" in
  Darwin)
    security add-trusted-cert -r trustRoot -k "${keychain}" "${crt}"
    ;;
  Linux)
    if command -v update-ca-certificates >/dev/null 2>&1; then
      sudo install -m 0644 "${crt}" "/usr/local/share/ca-certificates/${name}.crt"
      sudo update-ca-certificates >/dev/null
    elif command -v update-ca-trust >/dev/null 2>&1; then
      sudo install -m 0644 "${crt}" "/etc/pki/ca-trust/source/anchors/${name}.crt"
      sudo update-ca-trust
    else
      echo "No update-ca-certificates or update-ca-trust; trust ${crt} by hand" >&2
      exit 1
    fi
    echo "Note: Firefox and Chrome on Linux may use their own NSS store."
    ;;
esac
echo "Trusted the haven-ca root; restart the browser if it was open."
