#!/usr/bin/env bash
set -euo pipefail; source "$(dirname "$0")/env.sh"
[[ -s $KONG_LICENSE_FILE ]] || { echo "ERROR: license not found at \$KONG_LICENSE_FILE=$KONG_LICENSE_FILE"; exit 1; }
"$ROOT/scripts/gen-certs.sh"

log "Namespaces + secrets (CP)"
k create ns $NS_CP --dry-run=client -o yaml | k apply -f -
k -n $NS_CP create secret tls kong-cluster-cert --cert="$ROOT/certificates/cluster.crt" --key="$ROOT/certificates/cluster.key" --dry-run=client -o yaml | k apply -f -
k -n $NS_CP create secret generic kong-enterprise-license --from-file=license="$KONG_LICENSE_FILE" --dry-run=client -o yaml | k apply -f -
# DB password: generated once, kept only in the cluster
if ! k -n $NS_CP get secret kong-pg >/dev/null 2>&1; then
  k -n $NS_CP create secret generic kong-pg --from-literal=password="$(openssl rand -hex 16)"
fi

log "PostgreSQL"
k -n $NS_CP apply -f "$ROOT/k8s/postgres.yaml"
k -n $NS_CP rollout status sts/kong-pg --timeout=180s

log "Helm: Kong Control Plane"
# recover from an interrupted install (release stuck in pending-*)
if h status $REL_CP -n $NS_CP 2>/dev/null | grep -q 'STATUS: pending'; then h uninstall $REL_CP -n $NS_CP; fi
h repo add kong https://charts.konghq.com >/dev/null 2>&1 || true
h upgrade --install $REL_CP kong/kong --version "$CHART_VERSION" -n $NS_CP -f "$ROOT/helm/control-plane/values.yaml" \
  --set image.repository="$AGW_IMAGE_REPO" --set image.tag="$AGW_IMAGE_TAG" --wait --timeout 8m
k -n $NS_CP get pods
