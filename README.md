# Kong AI Gateway (hybrid mode) on kind via Helm

Reproducible demo: Kong **AI Gateway 2.3.1** (Kong EE 3.15.0.6) Control Plane + Data Plane, deployed with the official
`kong/kong` Helm chart **3.4.1** on an existing kind cluster, with PostgreSQL, a mock LLM upstream, and an AI Gateway demo.
Architecture + Mermaid diagram: [docs/architecture.md](docs/architecture.md).

## Prerequisites
| Need | Notes |
|---|---|
| Docker runtime | Colima used here: `colima start` (6 CPU / 12 GiB). **Do not run several kind clusters in it** - see Troubleshooting |
| kind cluster | Default context `kind-spark-aigw` (reused). Override: `KUBE_CONTEXT=...`; or `CREATE_CLUSTER=1` to build `kind/cluster.yaml` |
| Tools | kubectl, helm 3, kind, decK, openssl, curl |
| Enterprise license | **Not in repo.** `export KONG_LICENSE_FILE=/path/to/license.json` (default `~/.kong-license-data/license.json`) |
| Image | The AI Gateway runtime is the container image `kong/kong-ai-gateway:2.3.1`, hosted on **Docker Hub** (anonymously pullable). Without Docker Hub access, mirror it first - see [Restricted networks](#restricted-networks--no-docker-hub-access) |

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
curl -s localhost:18000/ai/chat -H 'Content-Type: application/json' -d '{"messages":[{"role":"user","content":"hello"}]}'
```

## Layout
`helm/control-plane/values.yaml`, `helm/data-plane/values.yaml` (separate, commented) · `k8s/` (PostgreSQL, mock LLM) · `examples/` (decK state) · `certificates/` (generated, git-ignored) · `scripts/`.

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
AI response seen through the DP: the mock upstream reported `roles_received=['system','user']` although the client sent only a `user` message, proving the gateway's `ai-prompt-decorator` ran, and `ai-proxy-advanced` routed it as an OpenAI chat request. Full log: `.evidence/`.

## Important findings (validated against the live system, not docs)
1. **Image tag ≠ Kong version**: set `image.effectiveSemver: "3.15.0"` or the chart cannot pick version-specific config.
2. **`ai-proxy` is not registered in 2.3.1** (`/plugins` → "No plugin named 'ai-proxy'"); use `ai-proxy-advanced` (`config.targets[]`). Check with `curl CP:8001/ | jq .plugins.available_on_server`.
3. **Kong 3.15 routes default to `protocols: [https]`**; plain HTTP gets `426 Please use HTTPS`. Demo routes set `[http, https]`.
4. `ai-prompt-decorator` fields live under `config.prompts.prepend|append`.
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
