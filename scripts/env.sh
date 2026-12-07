#!/usr/bin/env bash
# Shared settings. Source-only. Override any value via the environment.
export KUBE_CONTEXT="${KUBE_CONTEXT:-kind-spark-aigw}"
export CHART_VERSION="${CHART_VERSION:-3.4.1}"                 # kong/kong chart (pinned)
export AGW_IMAGE_REPO="${AGW_IMAGE_REPO:-kong/kong-ai-gateway}"
export AGW_IMAGE_TAG="${AGW_IMAGE_TAG:-2.3.1}"                  # Kong EE 3.15.0.6 + AI Gateway 2.3.1 (pinned)
export NS_CP=hkma-kong-cp NS_DP=hkma-kong-dp NS_DEMO=hkma-demo
export REL_CP=kong-cp REL_DP=kong-dp
# Never committed: point at your own license file.
export KONG_LICENSE_FILE="${KONG_LICENSE_FILE:-$HOME/.kong-license-data/license.json}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; export ROOT
k() { kubectl --context "$KUBE_CONTEXT" "$@"; }
h() { helm --kube-context "$KUBE_CONTEXT" "$@"; }
log() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
