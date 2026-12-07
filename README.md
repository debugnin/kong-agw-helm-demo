# Kong AI Gateway (hybrid mode) on kind via Helm

Reproducible demo: Kong **AI Gateway 2.3.1** (Kong EE 3.15.0.6) Control Plane + Data Plane, deployed with the official
`kong/kong` Helm chart **3.4.1** on an existing kind cluster, with PostgreSQL, a mock LLM upstream, and an AI Gateway demo.
Architecture + Mermaid diagram: [docs/architecture.md](docs/architecture.md).

## Prerequisites
| Need | Notes |
|---|---|
| Docker runtime | Colima used here: `colima start` (6 CPU / 12 GiB). **Do not run several kind clusters in it** - see Troubleshooting |
| kind cluster | Default context `kind-spark-aigw` (reused). Override: `KUBE_CONTEXT=...`; or `CREATE_CLUSTER=1` to build `kind/cluster.yaml` |
| Tools | kubectl, helm 3, kind, **decK >= 1.70.1** (needed for `deck ai sync`), openssl, curl |
| Enterprise license | **Not in repo.** `export KONG_LICENSE_FILE=/path/to/license.json` (default `~/.kong-license-data/license.json`) |
| Image | The AI Gateway runtime is the container image `kong/kong-ai-gateway:2.3.1`, hosted on **Docker Hub** (anonymously pullable). Without Docker Hub access, mirror it first - see [Restricted networks](#restricted-networks--no-docker-hub-access) |

## Binaries, images and charts used (for security scanning)
Everything below is downloaded or executed by the demo. Nothing is vendored in this repo; the repo contains only YAML and shell/Bash scripts (`scripts/`, readable and unobfuscated). Digests were recorded on 2026-12-07.

### Container images (pulled by the cluster)
| Image | Used for | Digest (as reported by `docker image inspect`) |
|---|---|---|
| `kong/kong-ai-gateway:2.3.1` | Kong AI Gateway runtime, CP and DP (Kong Enterprise 3.15.0.6) | `sha256:4cc4d7d3377ca27e0c0199b1b0876f04818a57cde8e295151d418ccd615a6381` |
| `postgres:16-alpine` | Control Plane database | `sha256:f2f98726820d0342055351c6e9d36e705f5bfffb3dd53ff556325114b08afb6d` |
| `python:3.12-alpine` | Mock LLM upstream (runs the small script embedded in `k8s/mock-llm.yaml`) | `sha256:c5ba3deef00c7758561a0f03c26f44f10589263d40e732b8748e0d1f38f6dd89` |

Digests are the Docker Hub manifest-list digests (multi-arch); the pull was done on arm64. Tags are mutable, so scan by digest (`image@sha256:...`) and, if you mirror, keep the digest. Mirroring: see [Restricted networks](#restricted-networks--no-docker-hub-access).

### Helm chart
| Artifact | Source | SHA-256 of `helm pull` tarball |
|---|---|---|
| `kong/kong` chart **3.4.1** | `https://charts.konghq.com` | `2c7dbf6bc59846d0c779e2509f45d041cc0dba5af85d6728294b9f37cd02e1d7` (`kong-3.4.1.tgz`) |

### Client tools run on the operator's machine
| Tool | Version used | Used by | Source / integrity |
|---|---|---|---|
| decK | **v1.70.2** (GitHub release `deck_1.70.2_darwin_all.tar.gz`) | `scripts/configure.sh` (`deck ai sync` for the AI example, `deck gateway sync` for the plain proxy example) | https://github.com/Kong/deck/releases/tag/v1.70.2 - tarball SHA-256 `aee2ebb53c164ca9eb9c688978692e15a5110c3e081fbdfaec5ec35218a0f0ca`, matches the release `checksums.txt`. Extracted binary SHA-256 `e7c0a12c55ebae5cb40718d5a2690fa7619b3ee4cec5d2df338e3b2df78e1b42`. Telemetry disabled in the script (`--analytics=false`) |
| kubectl | v1.32.2 (client) | all scripts | Kubernetes release; verify with the vendor checksum for your platform |
| Helm | v3.17.1 | deploy scripts | https://github.com/helm/helm/releases; verify with the vendor checksum |
| kind | v0.27.0 | `install.sh` (only with `CREATE_CLUSTER=1`); kind node image is Kubernetes v1.32.2 | https://github.com/kubernetes-sigs/kind/releases |
| Docker-compatible runtime | Colima 0.10.1, Docker 28.2.2 | provides the cluster nodes | https://github.com/abiosoft/colima |
| openssl, curl, bash, python3 (3.11, `python3 -I`) | OS/system packages | cert generation (`gen-certs.sh`), `verify.sh`, `configure.sh` | OS vendor |

Tools were verified working with these versions. The initial end-to-end run used decK v1.55.0 with plugin-level config; the current examples were then re-applied with decK v1.70.2 (`deck gateway sync` and `deck ai sync`, including a no-change re-sync) and `scripts/verify.sh` passed. Other versions of the tools were not tested. To record the hash of any binary you installed: `shasum -a 256 "$(command -v kubectl)"`.

### Network egress at run time
Docker Hub (images), `charts.konghq.com` (chart) and, if you download them, GitHub release pages. After the images and chart are mirrored the demo needs no outbound access. The Kong license is read from a local file you supply and is never transmitted by the scripts.

## Deploy (copy/paste)
```bash
cd kong-agw-helm-demo
export KONG_LICENSE_FILE=$HOME/.kong-license-data/license.json
./scripts/install.sh          # = gen-certs -> deploy-control-plane -> deploy-data-plane -> configure -> verify
```
Or step by step: `scripts/deploy-control-plane.sh`, `scripts/deploy-data-plane.sh`, `scripts/configure.sh`, `scripts/verify.sh`. All are idempotent.

Try it by hand:
```bash
kubectl --context kind-spark-aigw -n agw-dp port-forward svc/kong-dp-kong-proxy 18000:80 &
curl -s localhost:18000/anything
curl -s localhost:18000/v1/chat/completions -H 'Content-Type: application/json' -d '{"model":"gpt-4o","messages":[{"role":"user","content":"hello"}]}'
```

## Layout
`helm/control-plane/values.yaml`, `helm/data-plane/values.yaml` (separate, commented) · `k8s/` (PostgreSQL, mock LLM) · `examples/` (`proxy-service.yaml`: plain decK state; `ai-gateway-example.yaml`: AI Gateway entity model for `deck ai sync`) · `certificates/` (generated, git-ignored) · `scripts/`.

## Verified result (real output, this environment)
```
Server Version: v1.32.2
  PASS  nodes listed
  PASS  CP running
  PASS  DP running
  Kong 2.3.1 | AI plugins: 24 | license: loaded
  image: kong/kong-ai-gateway:2.3.1
   kong-dp-kong-b76856599-wfz56 ip 10.244.2.11 ver 3.15.0.6 sync_status normal
  PASS  DP connected, sync_status=normal
  PASS  route visible on DP after 4s (HTTP 200)
  PASS  request reached upstream via DP
  PASS  AI route OK; gateway injected system prompt before upstream
ALL CHECKS PASSED
```
AI response seen through the DP: the mock upstream reported `roles_received=['system','user']` although the client sent only a `user` message, proving the gateway-side system-prompt policy ran, and `ai-proxy-advanced` routed it as an OpenAI chat request. Full log: `.evidence/`.

## Important findings (validated against the live system, not docs)
1. **Image tag ≠ Kong version**: set `image.effectiveSemver: "3.15.0"` or the chart cannot pick version-specific config.
2. **AI config is written as AI Gateway entities** (`model_providers`, `models`, `policies`) and applied with `deck ai sync` (decK >= 1.70.1). decK converts them to Kong entities (`ai-model-selector`, `ai-proxy-advanced`, `ai-prompt-decorator`); `ai-proxy` itself is not registered in 2.3.1. See the plain-decK result with `deck file ai2kong -s examples/ai-gateway-example.yaml`; export from a gateway with `deck ai dump`. `deck ai sync` does not resolve decK `${{ env }}` templating, so keep real keys out of the file.
3. **Kong 3.15 routes default to `protocols: [https]`**; plain HTTP gets `426 Please use HTTPS`. Demo routes set `[http, https]`.
4. The route in an AI model is a **prefix**: `paths: [/v1]` serves `POST /v1/chat/completions`, and the client must send `model` in the body (it is used for model selection).
5. License is valid until **2026-12-20** (checked) - renew before the demo date if later.

## Restricted networks / no Docker Hub access
The Kong AI Gateway runtime is **not** in this repo or in the Helm chart: it is the container image
`kong/kong-ai-gateway:2.3.1` (Kong Enterprise 3.15.0.6), pulled from Docker Hub by the kubelet at install time. If the
cluster cannot reach Docker Hub, make the images available internally **before** running `install.sh`.

Images the demo pulls (all from Docker Hub): `kong/kong-ai-gateway:2.3.1`, `postgres:16-alpine` (`k8s/postgres.yaml`), `python:3.12-alpine` (`k8s/mock-llm.yaml`). The Helm chart itself comes from `https://charts.konghq.com`.

**Option A - private registry** (run on a machine with Docker Hub access):
```bash
docker pull --platform linux/amd64 kong/kong-ai-gateway:2.3.1      # match your node architecture
docker tag  kong/kong-ai-gateway:2.3.1 registry.example.com/kong/kong-ai-gateway:2.3.1
docker push registry.example.com/kong/kong-ai-gateway:2.3.1
# repeat for postgres:16-alpine and python:3.12-alpine, then edit the image: lines in k8s/*.yaml

kubectl -n agw-cp create secret docker-registry regcred --docker-server=registry.example.com --docker-username=... --docker-password=...
kubectl -n agw-dp create secret docker-registry regcred --docker-server=registry.example.com --docker-username=... --docker-password=...
# add to BOTH helm/*/values.yaml under image:   pullSecrets: [regcred]
export AGW_IMAGE_REPO=registry.example.com/kong/kong-ai-gateway    # scripts pass this to Helm
```
(The namespaces must exist first: `kubectl create ns agw-cp agw-dp`; the deploy scripts tolerate existing ones.)

**Option B - fully air-gapped kind** (no registry): `docker save` on a connected host, `docker load` on the target, then load into the nodes:
```bash
docker save kong/kong-ai-gateway:2.3.1 postgres:16-alpine python:3.12-alpine -o agw-images.tar
docker load -i agw-images.tar
kind load docker-image kong/kong-ai-gateway:2.3.1 postgres:16-alpine python:3.12-alpine --name <kind-cluster-name>
```
The chart's `pullPolicy` is `IfNotPresent`, so the preloaded images are used. For the chart, run `helm pull kong/kong --version 3.4.1` on a connected host and point the scripts' `kong/kong` reference at the local `.tgz`.

## Security notes
Admin API is ClusterIP-only (no Ingress/NodePort), CP cluster ports are ClusterIP; certs/license/DB password only exist as Kubernetes secrets or git-ignored files. For production enable Admin RBAC + TLS, use `cluster_mtls=pki`, NetworkPolicies, and an HA/managed PostgreSQL.

## Troubleshooting
| Symptom | Cause / fix |
|---|---|
| Pods Pending, API "TLS handshake timeout", kube-proxy/coredns CrashLoop "too many open files" | Colima VM exhausted (memory or inotify). Stop unused kind clusters (`docker stop <nodes>`), `colima ssh -- sudo sysctl -w fs.inotify.max_user_instances=8192`, delete crash-looping kube-system pods, or restart Colima with more memory |
| Helm `context deadline exceeded`, release `pending-install` | Interrupted install. Scripts auto-uninstall pending releases; manual: `helm uninstall kong-dp -n agw-dp` |
| CP-DP cert mismatch | DP log: `tls: bad certificate` / `certificate verify failed`. Both namespaces must hold the **same** `kong-cluster-cert`; re-run deploy scripts, then `kubectl rollout restart` both. Compare: `kubectl get secret kong-cluster-cert -o jsonpath='{.data.tls\.crt}'` in each ns |
| CP-DP connectivity | DP log `failed to connect to control plane`: check `KONG_CLUSTER_CONTROL_PLANE` host = `kong-cp-kong-cluster.agw-cp.svc.cluster.local:8005`; `kubectl -n agw-cp get svc,endpoints` |
| Wrong hybrid config | CP needs `role=control_plane`, `database=postgres`, `cluster.enabled`; DP needs `role=data_plane`, `database=off`, `cluster_control_plane` + `cluster_telemetry_endpoint`. `kubectl exec` and run `env | grep KONG_` |
| Chart/image incompatibility | Keep chart 3.4.1 pin; set `effectiveSemver`; check `kong version -a` in the image |
| Image pull auth | `ErrImagePull`: create docker-registry secret, set `image.pullSecrets: [name]` |
| License | Pod logs "license"/features missing: secret `kong-enterprise-license` key must be `license`; check expiry in the file |
| PostgreSQL | `init-migrations` job stuck: `kubectl -n agw-cp logs job/kong-cp-kong-init-migrations`; `kong-pg` PVC must be Bound (storage provisioner healthy) |
| DNS names | `<svc>.<ns>.svc.cluster.local`; chart names are `<release>-kong-<component>` (`helm template` to see) |
| DP config not syncing | `curl CP:8001/clustering/data-planes` → `sync_status`; DP logs; stale entries of dead pods age out |
| 426 / 404 on route | See finding 3; confirm route exists in CP and `protocols` |
| Port-forward fails | `lsof -i :18000`; kind NodePort is not reachable from the macOS host without `extraPortMappings` - use port-forward |

## Cleanup
```bash
./scripts/cleanup.sh                      # removes only agw-* namespaces + releases
PURGE_CERTS=1 DELETE_CLUSTER=1 ./scripts/cleanup.sh   # also certs / a CREATE_CLUSTER cluster
```
Note: `kind-lb` cluster containers were stopped during this build to free memory; `docker start kind-lb-control-plane kind-lb-worker` restores it.
