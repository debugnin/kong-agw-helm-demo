# Certificates

Hybrid-mode CP<->DP traffic is mutual TLS. This demo uses **shared mode** (`cluster_mtls=shared`):
one self-signed key pair, present on both CP and DP, pinned as the trust anchor.

`scripts/gen-certs.sh` creates (idempotently) in this directory:

| File | Purpose | Committed? |
|------|---------|-----------|
| `cluster.crt` / `cluster.key` | CP+DP cluster cert (EC secp384r1, CN=kong_clustering, 3y) | **No** (.gitignore) |

They are loaded into the Kubernetes TLS secret `kong-cluster-cert` in both `hkma-kong-cp` and `hkma-kong-dp`
and mounted at `/etc/secrets/kong-cluster-cert/`.

**Production:** use `cluster_mtls=pki` with a private CA (DP certs issued by the CA, `cluster_ca_cert` on the CP,
`cluster_server_name` on the DP), sourced from cert-manager/Vault. Never commit keys.

The license (`$KONG_LICENSE_FILE`) is likewise never copied into this repo; it is read at deploy time into
secret `kong-enterprise-license`.
