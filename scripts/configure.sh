#!/usr/bin/env bash
# Pushes examples/*.yaml to the CP Admin API (via localhost port-forward) with decK. Idempotent.
set -euo pipefail; source "$(dirname "$0")/env.sh"
k -n $NS_CP port-forward --address 127.0.0.1 svc/kong-cp-kong-admin 18001:8001 >/dev/null 2>&1 & PF=$!
trap 'kill $PF 2>/dev/null' EXIT; sleep 3
# Both files share the tag "hkma-demo", so they MUST be synced together (one state), or the second sync deletes the first.
log "decK sync: examples/proxy-service.yaml + examples/ai-gateway-example.yaml"
deck gateway sync --kong-addr http://127.0.0.1:18001 --select-tag hkma-demo \
  "$ROOT/examples/proxy-service.yaml" "$ROOT/examples/ai-gateway-example.yaml"
