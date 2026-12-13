#!/usr/bin/env bash
# Verify Stage 4 hybrid deployment of the Library Management System.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
NAMESPACE="production"

log() { printf '\n==> %s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

log "Checking Minikube status"
minikube status

log "Checking Kubernetes resources in namespace: ${NAMESPACE}"
kubectl get pods,deploy,svc -n "${NAMESPACE}" -o wide

log "Checking ConfigMap values (DB_HOST should be Ubuntu VM IP)"
kubectl get configmap app-config -n "${NAMESPACE}" -o yaml

log "Checking Laravel application health endpoint"
NODE_IP="$(minikube ip)"
HEALTH_URL="http://${NODE_IP}:30080/up"
log "Testing: ${HEALTH_URL}"
if curl -f -s "${HEALTH_URL}"; then
  log "Health check passed"
else
  fail "Health check failed"
fi

log "Checking database connectivity from a Pod"
POD_NAME=$(kubectl get pods -n "${NAMESPACE}" -l app=laravel-backend -o jsonpath='{.items[0].metadata.name}')
log "Using pod: ${POD_NAME}"

log "Testing MySQL connection from Pod"
kubectl exec -n "${NAMESPACE}" "${POD_NAME}" -- php artisan db:show

log "Checking Laravel migration status"
kubectl exec -n "${NAMESPACE}" "${POD_NAME}" -- php artisan migrate:status

log "========================================"
log "Stage 4 verification complete"
log "========================================"
