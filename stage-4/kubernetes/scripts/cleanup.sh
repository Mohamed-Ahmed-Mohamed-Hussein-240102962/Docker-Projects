#!/usr/bin/env bash
# Clean up Stage 4 hybrid deployment resources from Kubernetes.
# This removes Kubernetes resources but does NOT touch the Ubuntu MySQL database.
set -euo pipefail

NAMESPACE="production"

log() { printf '\n==> %s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

log "Cleaning up Stage 4 Kubernetes resources"
log "This will remove:"
log "  - Laravel application Deployment and Pods"
log "  - Nginx frontend Deployment and Pods"
log "  - Kubernetes Services"
log "  - ConfigMaps"
log "  - Migration Jobs"
log ""
log "This will NOT remove:"
log "  - Ubuntu MySQL database (data is preserved)"
log "  - Docker images"
log "  - Minikube cluster"
log ""

read -p "Continue? (y/N) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
  log "Cleanup cancelled"
  exit 0
fi

log "Deleting migration jobs"
kubectl delete job library-migrate -n "${NAMESPACE}" --ignore-not-found

log "Deleting Deployments"
kubectl delete deployment laravel-backend -n "${NAMESPACE}" --ignore-not-found
kubectl delete deployment nginx-frontend -n "${NAMESPACE}" --ignore-not-found

log "Deleting Services"
kubectl delete service laravel-backend -n "${NAMESPACE}" --ignore-not-found
kubectl delete service nginx-frontend -n "${NAMESPACE}" --ignore-not-found

log "Deleting ConfigMaps"
kubectl delete configmap app-config -n "${NAMESPACE}" --ignore-not-found
kubectl delete configmap nginx-config -n "${NAMESPACE}" --ignore-not-found

log "Waiting for resources to be deleted"
kubectl wait --for=delete pods -l app=laravel-backend -n "${NAMESPACE}" --timeout=60s || true
kubectl wait --for=delete pods -l app=nginx-frontend -n "${NAMESPACE}" --timeout=60s || true

log "Cleanup complete"
log "Ubuntu MySQL database and data are preserved"
log "To redeploy: bash stage-4/kubernetes/scripts/deploy.sh"
