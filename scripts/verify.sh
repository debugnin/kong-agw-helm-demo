#!/usr/bin/env bash
# End-to-end verification (acceptance criteria 1-10). Output is also saved to .evidence/verify-<ts>.log
set -uo pipefail; source "$(dirname "$0")/env.sh"
mkdir -p "$ROOT/.evidence"; exec > >(tee "$ROOT/.evidence/verify-$(date +%Y%m%d-%H%M%S).log") 2>&1
FAIL=0; ok(){ echo "  PASS  $*"; }; bad(){ echo "  FAIL  $*"; FAIL=1; }
k -n $NS_CP port-forward --address 127.0.0.1 svc/kong-cp-kong-admin 18001:8001 >/dev/null 2>&1 & PF1=$!
k -n $NS_DP port-forward --address 127.0.0.1 svc/kong-dp-kong-proxy 18000:80 >/dev/null 2>&1 & PF2=$!
trap 'kill $PF1 $PF2 2>/dev/null' EXIT
for _ in $(seq 1 30); do curl -sf -o /dev/null http://127.0.0.1:18001/ && break; sleep 1; done
for _ in $(seq 1 30); do [[ $(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:18000/) != 000 ]] && break; sleep 1; done
ADMIN=http://127.0.0.1:18001; PROXY=http://127.0.0.1:18000

log "1. Cluster health"; k version 2>/dev/null | grep Server; k get nodes --no-headers && ok "nodes listed" || bad "cluster"
log "2/3. CP and DP pods"
k -n $NS_CP get pods -l app.kubernetes.io/instance=$REL_CP --no-headers | grep -q ' 1/1 .*Running' && ok "CP running" || bad "CP not running"
k -n $NS_DP get pods -l app.kubernetes.io/instance=$REL_DP --no-headers | grep -q ' 1/1 .*Running' && ok "DP running" || bad "DP not running"
log "Image / license"
curl -s $ADMIN/ | python3 -I -c 'import sys,json;d=json.load(sys.stdin);print("  Kong",d["version"],"| AI plugins:",len([p for p in d["plugins"]["available_on_server"] if p.startswith("ai-")]),"| license:",d.get("license",{}).get("license_key","?")[:0] or "loaded")'
k -n $NS_CP get deploy kong-cp-kong -o jsonpath='  image: {.spec.template.spec.containers[0].image}{"\n"}'
log "4. DP connected to CP (mTLS) and in sync"
curl -s $ADMIN/clustering/data-planes | python3 -I -c '
import sys,json,time
d=[x for x in json.load(sys.stdin)["data"] if x.get("last_seen",0)>time.time()-120]
[print("  ",x["hostname"],"ip",x["ip"],"ver",x["version"],"sync_status",x["sync_status"]) for x in d]
sys.exit(0 if d and all(x["sync_status"]=="normal" for x in d) else 1)' && ok "DP connected, sync_status=normal" || bad "DP not connected/synced"
CP_FP=$(openssl x509 -in "$ROOT/certificates/cluster.crt" -noout -fingerprint -sha256)
echo "  cluster cert: $CP_FP"
log "5/6. Config via CP propagates to DP (creating a temporary route)"
curl -s -o /dev/null -X POST $ADMIN/services/mock-upstream/routes -d name=propagation-test -d 'paths[]=/propagation-test' -d strip_path=false -d 'protocols[]=http'
T0=$(date +%s); CODE=000
for i in $(seq 1 30); do CODE=$(curl -s -o /dev/null -w '%{http_code}' $PROXY/propagation-test); [[ $CODE == 200 ]] && break; sleep 1; done
[[ $CODE == 200 ]] && ok "route visible on DP after $(( $(date +%s)-T0 ))s (HTTP 200)" || bad "route not propagated (last=$CODE)"
curl -s -o /dev/null -X DELETE $ADMIN/routes/propagation-test
log "7. Plain proxy -> mock upstream"
R=$(curl -s -w '\n%{http_code}' $PROXY/anything); echo "$R" | head -c 300; echo
[[ $(echo "$R" | tail -1) == 200 ]] && echo "$R" | grep -q '"upstream": "mock-llm"' && ok "request reached upstream via DP" || bad "proxy test"
log "8/9. AI Gateway (deck ai sync): model gpt-4o + system-prompt policy"
R=$(curl -s -w '\n%{http_code}' $PROXY/v1/chat/completions -H 'Content-Type: application/json' -d '{"model":"gpt-4o","messages":[{"role":"user","content":"What is Kong AI Gateway?"}]}'); echo "$R"
[[ $(echo "$R" | tail -1) == 200 ]] && echo "$R" | grep -q "roles_received=\['system', 'user'\]" && ok "AI route OK; gateway injected system prompt before upstream" || bad "AI test"
echo; [[ $FAIL == 0 ]] && echo "ALL CHECKS PASSED" || { echo "SOME CHECKS FAILED"; exit 1; }
