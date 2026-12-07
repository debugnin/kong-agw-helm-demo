#!/usr/bin/env bash
set -euo pipefail; source "$(dirname "$0")/env.sh"
D="$ROOT/certificates"
if [[ -s $D/cluster.crt && -s $D/cluster.key ]]; then echo "certs exist, keeping"; exit 0; fi
log "Generating cluster cert"
openssl ecparam -name secp384r1 -genkey -noout -out "$D/cluster.key"
openssl req -new -x509 -key "$D/cluster.key" -out "$D/cluster.crt" -days 1095 -subj "/CN=kong_clustering"
chmod 600 "$D/cluster.key"
