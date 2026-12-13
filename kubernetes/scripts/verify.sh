#!/usr/bin/env bash
# Verify Stage 3 Kubernetes deployment against CET322 acceptance checks.
set -euo pipefail

NAMESPACE="production"
FAIL=0

pass() { printf 'PASS  %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*"; FAIL=1; }
info() { printf 'INFO  %s\n' "$*"; }

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || { printf 'ERROR: missing %s\n' "$1" >&2; exit 1; }
}

need_cmd kubectl
need_cmd curl
need_cmd minikube

printf '\n=== Cluster ===\n'
kubectl get nodes || fail "cannot list nodes"

printf '\n=== Namespace resources ===\n'
kubectl get pods,deploy,sts,svc,pvc -n "${NAMESPACE}" -o wide

printf '\n=== CET322 checks ===\n'

BACKEND_REPLICAS="$(kubectl get deploy laravel-backend -n "${NAMESPACE}" -o jsonpath='{.spec.replicas}' 2>/dev/null || echo 0)"
BACKEND_READY="$(kubectl get deploy laravel-backend -n "${NAMESPACE}" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo 0)"
if [[ "${BACKEND_REPLICAS}" == "2" || "${BACKEND_REPLICAS}" == "4" ]]; then
  pass "laravel-backend desired replicas=${BACKEND_REPLICAS}"
else
  fail "laravel-backend desired replicas should be 2 (initial) or 4 (after scale demo); got ${BACKEND_REPLICAS}"
fi

if [[ "${BACKEND_READY}" == "${BACKEND_REPLICAS}" && "${BACKEND_READY}" != "0" ]]; then
  pass "laravel-backend readyReplicas=${BACKEND_READY}"
else
  fail "laravel-backend readyReplicas=${BACKEND_READY}, expected ${BACKEND_REPLICAS}"
fi

MYSQL_READY="$(kubectl get pods -n "${NAMESPACE}" -l app=mysql -o jsonpath='{.items[0].status.containerStatuses[0].ready}' 2>/dev/null || echo false)"
if [[ "${MYSQL_READY}" == "true" ]]; then
  pass "MySQL Pod is Ready"
else
  fail "MySQL Pod is not Ready"
fi

PVC_PHASE="$(kubectl get pvc -n "${NAMESPACE}" -o jsonpath='{.items[0].status.phase}' 2>/dev/null || echo Missing)"
if [[ "${PVC_PHASE}" == "Bound" ]]; then
  pass "MySQL PVC is Bound"
else
  fail "MySQL PVC phase=${PVC_PHASE}"
fi

NGINX_READY="$(kubectl get deploy nginx-frontend -n "${NAMESPACE}" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo 0)"
if [[ "${NGINX_READY}" -ge 1 ]]; then
  pass "nginx-frontend readyReplicas=${NGINX_READY}"
else
  fail "nginx-frontend has no ready replicas"
fi

EP_BACKEND="$(kubectl get endpoints laravel-backend -n "${NAMESPACE}" -o jsonpath='{.subsets[*].addresses[*].ip}' 2>/dev/null || true)"
if [[ -n "${EP_BACKEND}" ]]; then
  pass "laravel-backend Service has endpoints"
else
  fail "laravel-backend Service has no endpoints"
fi

EP_NGINX="$(kubectl get endpoints nginx-frontend -n "${NAMESPACE}" -o jsonpath='{.subsets[*].addresses[*].ip}' 2>/dev/null || true)"
if [[ -n "${EP_NGINX}" ]]; then
  pass "nginx-frontend Service has endpoints"
else
  fail "nginx-frontend Service has no endpoints"
fi

NODE_IP="$(minikube ip 2>/dev/null || true)"
if [[ -z "${NODE_IP}" ]]; then
  fail "cannot resolve minikube ip"
else
  info "Minikube IP: ${NODE_IP}"
  if curl -fsS --max-time 10 "http://${NODE_IP}:30080/up" >/dev/null; then
    pass "HTTP /up is reachable"
  else
    fail "HTTP /up is not reachable at http://${NODE_IP}:30080/up"
  fi
  if curl -fsS --max-time 10 "http://${NODE_IP}:30080/api/health" >/dev/null; then
    pass "HTTP /api/health is reachable"
  else
    fail "HTTP /api/health is not reachable"
  fi
  if curl -fsS --max-time 10 "http://${NODE_IP}:30080/api/ready" >/dev/null; then
    pass "HTTP /api/ready reports database up"
  else
    fail "HTTP /api/ready failed (Laravel may not reach MySQL)"
  fi
fi

printf '\n=== Recent events ===\n'
kubectl get events -n "${NAMESPACE}" --sort-by=.metadata.creationTimestamp | tail -n 20 || true

printf '\n=== Self-healing demo (manual) ===\n'
info "POD=\$(kubectl get pod -n ${NAMESPACE} -l app=laravel-backend -o jsonpath='{.items[0].metadata.name}')"
info "kubectl delete pod \$POD -n ${NAMESPACE}"
info "kubectl get pods -n ${NAMESPACE} -l app=laravel-backend -w"

printf '\n=== Scaling demo (manual) ===\n'
info "kubectl scale deployment/laravel-backend --replicas=4 -n ${NAMESPACE}"
info "kubectl get pods -n ${NAMESPACE} -l app=laravel-backend"

if [[ "${FAIL}" -ne 0 ]]; then
  printf '\nVerification finished with failures.\n'
  exit 1
fi

printf '\nAll automated verification checks passed.\n'
