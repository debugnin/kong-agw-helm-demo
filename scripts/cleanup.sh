#!/usr/bin/env bash
# Removes ONLY what this demo created (hkma-* namespaces, 2 Helm releases). Other cluster workloads are untouched.
set -uo pipefail; source "$(dirname "$0")/env.sh"
h uninstall $REL_DP -n $NS_DP 2>/dev/null; h uninstall $REL_CP -n $NS_CP 2>/dev/null
k delete ns $NS_DP $NS_CP $NS_DEMO --ignore-not-found      # also removes PG PVC + secrets
[[ "${PURGE_CERTS:-0}" == 1 ]] && rm -f "$ROOT"/certificates/cluster.{crt,key}
[[ "${DELETE_CLUSTER:-0}" == 1 ]] && kind delete cluster --name hkma-agw
echo done
