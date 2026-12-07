#!/usr/bin/env bash
set -euo pipefail; source "$(dirname "$0")/env.sh"
[[ -s $KONG_LICENSE_FILE ]] || { echo "ERROR: license not found at \$KONG_LICENSE_FILE"; exit 1; }
"$ROOT/scripts/gen-certs.sh"

log "Namespaces + secrets (DP)"
k create ns $NS_DP --dry-run=client -o yaml | k apply -f -
k -n $NS_DP create secret tls kong-cluster-cert --cert="$ROOT/certificates/cluster.crt" --key="$ROOT/certificates/cluster.key" --dry-run=client -o yaml | k apply -f -
k -n $NS_DP create secret generic kong-enterprise-license --from-file=license="$KONG_LICENSE_FILE" --dry-run=client -o yaml | k apply -f -

log "Mock upstream"
k create ns $NS_DEMO --dry-run=client -o yaml | k apply -f -
k -n $NS_DEMO apply -f "$ROOT/k8s/mock-llm.yaml"
k -n $NS_DEMO rollout status deploy/mock-llm --timeout=180s

log "Helm: Kong Data Plane"
# recover from an interrupted install (release stuck in pending-*)
if h status $REL_DP -n $NS_DP 2>/dev/null | grep -q 'STATUS: pending'; then h uninstall $REL_DP -n $NS_DP; fi
h repo add kong https://charts.konghq.com >/dev/null 2>&1 || true
h upgrade --install $REL_DP kong/kong --version "$CHART_VERSION" -n $NS_DP -f "$ROOT/helm/data-plane/values.yaml" \
  --set image.repository="$AGW_IMAGE_REPO" --set image.tag="$AGW_IMAGE_TAG" --wait --timeout 5m
k -n $NS_DP get pods
