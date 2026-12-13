#!/usr/bin/env bash
# Deploy the Library Management System to a local Minikube cluster (CET322 Stage 4 Hybrid).
# Stage 4 combines:
#   - Stage 1: MySQL running directly on Ubuntu VM
#   - Stage 2: Docker application image (library-ms-app:latest)
#   - Stage 3: Kubernetes orchestration for application pods
# This script prints every important step. It does not embed production credentials.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
K8S_DIR="${ROOT_DIR}/kubernetes"
NAMESPACE="production"
APP_IMAGE="library-ms-app:latest"

log() { printf '\n==> %s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "Required command not found: $1"
}

log "Checking prerequisites"
need_cmd docker
need_cmd minikube
need_cmd kubectl

if ! timeout 10 docker info >/dev/null 2>&1; then
  fail "Docker daemon is not running or not responding"
fi

if ! timeout 5 minikube status >/dev/null 2>&1; then
  log "Minikube status check timed out, assuming it's running"
  log "If Minikube is not running, start it with: minikube start --cpus=2 --memory=3072 --driver=docker"
else
  log "Minikube is already running"
  minikube status || true
fi

log "Ensuring Docker client talks to the host daemon (not minikube docker-env)"
# minikube docker-env is experimental with containerd and breaks local build contexts.
unset DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH DOCKER_API_VERSION || true

log "Checking for existing application image: ${APP_IMAGE}"
if docker image inspect "${APP_IMAGE}" >/dev/null 2>&1; then
  log "Image ${APP_IMAGE} already exists (from Stage 2)"
  docker image inspect "${APP_IMAGE}" --format='{{.Created}}'
else
  log "Building application image on the host: ${APP_IMAGE}"
  docker build -t "${APP_IMAGE}" -f "${ROOT_DIR}/docker/Dockerfile" "${ROOT_DIR}"
fi

log "Loading ${APP_IMAGE} into Minikube"
if timeout 60 minikube image load "${APP_IMAGE}" 2>/dev/null; then
  log "Image loaded successfully"
else
  log "Image load timed out or failed - checking if image already exists in Minikube"
  if minikube ssh "docker images | grep ${APP_IMAGE}" >/dev/null 2>&1; then
    log "Image already exists in Minikube, continuing"
  else
    log "WARNING: Image may not be available in Minikube, but continuing with deployment"
  fi
fi

log "Checking for existing Stage 3 MySQL StatefulSet"
if kubectl get statefulset mysql -n "${NAMESPACE}" >/dev/null 2>&1; then
  log "WARNING: Stage 3 MySQL StatefulSet is still running"
  log "Stage 4 uses MySQL on Ubuntu, not in Kubernetes"
  log "To clean up Stage 3 MySQL, run: kubectl delete statefulset mysql -n ${NAMESPACE} --cascade=false"
  log "Then delete the PVC: kubectl delete pvc data-mysql-0 -n ${NAMESPACE}"
  log "Continuing with Stage 4 deployment..."
fi

log "Detecting Ubuntu VM network interface for MySQL connection"
# Find the primary network interface (not Docker bridges)
VM_INTERFACE=$(ip -4 addr show | grep -E '^\s*inet\s' | grep -v '127.0.0.1' | grep -v '172\.' | grep -v '192.168.49\.' | head -1 | awk '{print $2}' | cut -d'/' -f1 || echo "")

if [ -z "$VM_INTERFACE" ]; then
  log "Could not auto-detect VM interface, trying ens33 (common VMware interface)"
  VM_INTERFACE=$(ip -4 addr show ens33 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' || echo "")
fi

if [ -z "$VM_INTERFACE" ]; then
  fail "Could not detect Ubuntu VM IP address. Please edit the ConfigMap manually."
fi

log "Ubuntu VM IP detected: ${VM_INTERFACE}"
log "Kubernetes Pods will connect to MySQL at ${VM_INTERFACE}:3306"

log "Applying Namespace"
kubectl apply -f "${K8S_DIR}/base/namespace.yaml"

if kubectl get secret library-secrets -n "${NAMESPACE}" >/dev/null 2>&1; then
  log "Secret library-secrets already exists — leaving it unchanged"
else
  log "Creating library-secrets for local coursework (change these before any shared demo)"
  # Local-only defaults mirror docker/.env.example style values.
  # They are created at apply-time and are NOT stored in Git manifests.
  APP_KEY="base64:$(openssl rand -base64 32)"
  kubectl create secret generic library-secrets \
    --namespace="${NAMESPACE}" \
    --from-literal=MYSQL_ROOT_PASSWORD='rootsecret' \
    --from-literal=MYSQL_USER='library' \
    --from-literal=MYSQL_PASSWORD='secret' \
    --from-literal=APP_KEY="${APP_KEY}"
fi

log "Applying ConfigMaps (app-config and nginx-config)"
kubectl apply -f "${K8S_DIR}/base/configmap.yaml"

log "Patching app-config ConfigMap with Ubuntu VM IP: ${VM_INTERFACE}"
kubectl -n "${NAMESPACE}" patch configmap app-config \
  --type merge \
  -p "{\"data\":{\"DB_HOST\":\"${VM_INTERFACE}\"}}"

# Align Laravel APP_URL with the Minikube NodePort used in demos.
NODE_IP="$(minikube ip)"
kubectl -n "${NAMESPACE}" patch configmap app-config \
  --type merge \
  -p "{\"data\":{\"APP_URL\":\"http://${NODE_IP}:30080\"}}"

log "Applying Laravel application Deployment and Service"
kubectl apply -f "${K8S_DIR}/app/laravel-deployment.yaml"
kubectl apply -f "${K8S_DIR}/app/laravel-service.yaml"

log "Applying Nginx frontend Deployment and Service"
kubectl apply -f "${K8S_DIR}/nginx/nginx-deployment.yaml"
kubectl apply -f "${K8S_DIR}/nginx/nginx-service.yaml"

log "Waiting for laravel-backend (2 replicas) to become Available"
kubectl rollout status deployment/laravel-backend -n "${NAMESPACE}" --timeout=300s

log "Running database migrations and seeders once (Job)"
# This connects to the Ubuntu MySQL, not a Kubernetes MySQL
# Delete any previous job so re-runs are idempotent.
kubectl delete job library-migrate -n "${NAMESPACE}" --ignore-not-found
kubectl apply -f - <<EOF
apiVersion: batch/v1
kind: Job
metadata:
  name: library-migrate
  namespace: ${NAMESPACE}
spec:
  backoffLimit: 3
  template:
    metadata:
      labels:
        app: library-migrate
    spec:
      restartPolicy: OnFailure
      containers:
        - name: migrate
          image: ${APP_IMAGE}
          imagePullPolicy: IfNotPresent
          command: ["sh", "-c"]
          args:
            - |
              set -e
              echo "Connecting to MySQL at \${DB_HOST}:\${DB_PORT}"
              php artisan migrate --force --no-interaction
              php artisan db:seed --force --no-interaction
          envFrom:
            - configMapRef:
                name: app-config
          env:
            - name: DB_USERNAME
              valueFrom:
                secretKeyRef:
                  name: library-secrets
                  key: MYSQL_USER
            - name: DB_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: library-secrets
                  key: MYSQL_PASSWORD
            - name: APP_KEY
              valueFrom:
                secretKeyRef:
                  name: library-secrets
                  key: APP_KEY
            - name: RUN_MIGRATIONS
              value: "false"
            - name: SEED_DATABASE
              value: "false"
EOF

kubectl wait --for=condition=complete job/library-migrate -n "${NAMESPACE}" --timeout=300s

log "Waiting for nginx-frontend"
kubectl rollout status deployment/nginx-frontend -n "${NAMESPACE}" --timeout=300s

log "Deployment finished"
kubectl get pods,deploy,svc -n "${NAMESPACE}" -o wide

NODE_IP="$(minikube ip)"
printf '\n========================================\n'
printf 'STAGE 4 HYBRID DEPLOYMENT COMPLETE\n'
printf '========================================\n\n'
printf 'Architecture:\n'
printf '  - Database:  MySQL on Ubuntu VM (%s:3306)\n' "${VM_INTERFACE}"
printf '  - App Image: %s (from Stage 2)\n' "${APP_IMAGE}"
printf '  - Orchestration: Kubernetes/Minikube (from Stage 3)\n\n'
printf 'Application URL (NodePort): http://%s:30080/login\n' "${NODE_IP}"
printf 'Health check:              http://%s:30080/up\n' "${NODE_IP}"
printf 'API health:                http://%s:30080/api/health\n' "${NODE_IP}"
printf '\nTip: minikube service nginx-frontend -n %s --url\n' "${NAMESPACE}"
printf 'Verify:  bash stage-4/kubernetes/scripts/verify.sh\n'
printf 'Cleanup: bash stage-4/kubernetes/scripts/cleanup.sh\n'
