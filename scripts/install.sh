#!/usr/bin/env bash
# One-shot: preflight -> CP -> DP -> configure -> verify.   CREATE_CLUSTER=1 builds kind/cluster.yaml first.
set -euo pipefail; source "$(dirname "$0")/env.sh"
log "Step 1: inspect environment"
for b in docker kubectl helm kind deck openssl curl; do command -v $b >/dev/null || { echo "missing: $b"; exit 1; }; done
docker info >/dev/null 2>&1 || { echo "Docker/Colima not running (colima start)"; exit 1; }
if [[ "${CREATE_CLUSTER:-0}" == "1" ]]; then
  kind get clusters | grep -qx hkma-agw || kind create cluster --config "$ROOT/kind/cluster.yaml"
  export KUBE_CONTEXT=kind-hkma-agw
fi
echo "context=$KUBE_CONTEXT"; k get nodes -o wide; k get sc; h version --short
[[ -s $KONG_LICENSE_FILE ]] || { echo "License missing: set KONG_LICENSE_FILE"; exit 1; }
echo "image=$AGW_IMAGE_REPO:$AGW_IMAGE_TAG chart=kong/kong@$CHART_VERSION"
"$ROOT/scripts/deploy-control-plane.sh"
"$ROOT/scripts/deploy-data-plane.sh"
"$ROOT/scripts/configure.sh"
"$ROOT/scripts/verify.sh"
