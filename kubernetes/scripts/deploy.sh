#!/usr/bin/env bash
# Deploy the Library Management System to a local Minikube cluster (CET322 Stage 3).
# This script prints every important step. It does not embed production credentials.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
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

if ! docker info >/dev/null 2>&1; then
  fail "Docker daemon is not running"
fi

if ! minikube status >/dev/null 2>&1; then
  log "Starting Minikube (modest resources for student laptops)"
  minikube start --cpus=2 --memory=3072 --driver=docker
else
  log "Minikube is already running"
  minikube status
fi

log "Ensuring Docker client talks to the host daemon (not minikube docker-env)"
# minikube docker-env is experimental with containerd and breaks local build contexts.
unset DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH DOCKER_API_VERSION || true

log "Building application image on the host: ${APP_IMAGE}"
docker build -t "${APP_IMAGE}" -f "${ROOT_DIR}/docker/Dockerfile" "${ROOT_DIR}"

log "Loading ${APP_IMAGE} into Minikube"
minikube image load "${APP_IMAGE}"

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

log "Applying ConfigMaps, Services, StatefulSet, and Deployments"
kubectl apply -f "${K8S_DIR}/base/configmap.yaml"
# Align Laravel APP_URL with the Minikube NodePort used in demos.
NODE_IP="$(minikube ip)"
kubectl -n "${NAMESPACE}" patch configmap app-config \
  --type merge \
  -p "{\"data\":{\"APP_URL\":\"http://${NODE_IP}:30080\"}}"
kubectl apply -f "${K8S_DIR}/mysql/mysql-service.yaml"
kubectl apply -f "${K8S_DIR}/mysql/mysql-statefulset.yaml"
kubectl apply -f "${K8S_DIR}/app/laravel-deployment.yaml"
kubectl apply -f "${K8S_DIR}/app/laravel-service.yaml"
kubectl apply -f "${K8S_DIR}/nginx/nginx-deployment.yaml"
kubectl apply -f "${K8S_DIR}/nginx/nginx-service.yaml"

log "Waiting for MySQL to become Ready"
kubectl rollout status statefulset/mysql -n "${NAMESPACE}" --timeout=300s
kubectl wait --for=condition=ready pod -l app=mysql -n "${NAMESPACE}" --timeout=300s

log "Waiting for laravel-backend (2 replicas) to become Available"
kubectl rollout status deployment/laravel-backend -n "${NAMESPACE}" --timeout=300s

log "Running database migrations and seeders once (Job)"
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
kubectl get pods,deploy,sts,svc,pvc -n "${NAMESPACE}" -o wide

NODE_IP="$(minikube ip)"
printf '\nApplication URL (NodePort): http://%s:30080/login\n' "${NODE_IP}"
printf 'Health check:              http://%s:30080/up\n' "${NODE_IP}"
printf 'API health:                http://%s:30080/api/health\n' "${NODE_IP}"
printf '\nTip: minikube service nginx-frontend -n %s --url\n' "${NAMESPACE}"
printf 'Verify:  bash kubernetes/scripts/verify.sh\n'
printf 'Cleanup: bash kubernetes/scripts/cleanup.sh\n'
