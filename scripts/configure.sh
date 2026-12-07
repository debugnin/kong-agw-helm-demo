#!/usr/bin/env bash
# Pushes the examples to the CP Admin API (via localhost port-forward). Idempotent.
#   examples/proxy-service.yaml      -> deck gateway sync   (plain decK state, tag agw-demo)
#   examples/ai-gateway-example.yaml -> deck ai sync        (AI Gateway entity model, tag managed_by:deck-ai)
# The two syncs use different tags, so neither deletes the other's entities.
set -euo pipefail; source "$(dirname "$0")/env.sh"
k -n $NS_CP port-forward --address 127.0.0.1 svc/kong-cp-kong-admin 18001:8001 >/dev/null 2>&1 & PF=$!
trap 'kill $PF 2>/dev/null' EXIT
for _ in $(seq 1 30); do curl -sf -o /dev/null http://127.0.0.1:18001/ && break; sleep 1; done
ADDR=http://127.0.0.1:18001
log "deck gateway sync: examples/proxy-service.yaml"
deck gateway sync --analytics=false --kong-addr $ADDR --select-tag agw-demo "$ROOT/examples/proxy-service.yaml"
log "deck ai sync: examples/ai-gateway-example.yaml"
deck ai sync --analytics=false --kong-addr $ADDR --yes "$ROOT/examples/ai-gateway-example.yaml"
