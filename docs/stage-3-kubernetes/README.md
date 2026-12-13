# Stage 3 — Kubernetes (Minikube)

CET322 Introduction to Cloud Computing — El Sewedy University of Technology.

This stage deploys the same Library Management System used in Stage 2 (Docker Compose) onto a local Kubernetes cluster with Minikube and `kubectl`.

## 1. Stage 3 overview

Goals:

- Run the application on Minikube.
- Deploy the Laravel application with a Kubernetes **Deployment** that starts with **exactly two replicas**.
- Expose the application with a Kubernetes **Service**.
- Demonstrate **self-healing** (delete a Pod → ReplicaSet recreates it).
- Demonstrate **scaling** from **2 → 4** replicas with **one** `kubectl scale` command.
- Keep MySQL data on a **PersistentVolumeClaim**.
- Keep credentials out of Git.

## 2. Kubernetes architecture

```text
Browser
   |
   v
NodePort Service nginx-frontend (:30080 -> :80)
   |
   v
Deployment nginx-frontend (1 Pod)
   |  FastCGI
   v
ClusterIP Service laravel-backend (:9000)
   |
   v
Deployment laravel-backend (2 Pods, PHP-FPM)
   |
   v
ClusterIP Service mysql (:3306)
   |
   v
StatefulSet mysql (1 Pod) + PVC
```

Namespace: `production`

No HorizontalPodAutoscaler is enabled. Manual `kubectl scale` must remain predictable for the coursework demo.

## 3. Docker-to-Kubernetes mapping

| Docker Compose service | Image | Kubernetes resource | Pod / container | Service |
|------------------------|-------|---------------------|-----------------|---------|
| `app` | `library-ms-app:latest` (built from `docker/Dockerfile`) | Deployment `laravel-backend` | Pod(s) / container `php-fpm` | `laravel-backend` (`ClusterIP:9000`) |
| `nginx` | `nginx:1.27-alpine` | Deployment `nginx-frontend` | Pod / container `nginx` (+ initContainer `copy-public-assets`) | `nginx-frontend` (`NodePort:30080`) |
| `mysql` | `mysql:8.0` | StatefulSet `mysql` | Pod `mysql-0` / container `mysql` | `mysql` + `mysql-headless` |

Notes:

- One MySQL instance is intentional. Do not scale the database to satisfy a Pod-count requirement.
- Application scaling means scaling `laravel-backend` only.
- Nginx copies `public/` from the app image via an initContainer (same idea as mounting `src/public` in Compose).

## 4. Kubernetes component explanation

| Component | Role |
|-----------|------|
| Namespace `production` | Isolates Stage 3 resources |
| ConfigMap `app-config` | Non-secret Laravel settings (`DB_HOST`, `APP_URL`, …) |
| ConfigMap `nginx-config` | Nginx `default.conf` with `fastcgi_pass laravel-backend:9000` |
| Secret `library-secrets` | DB passwords + shared `APP_KEY` (created by `deploy.sh`, not committed) |
| StatefulSet `mysql` | Stable MySQL identity + PVC for `/var/lib/mysql` |
| Deployment `laravel-backend` | Desired state = 2 PHP-FPM Pods (course requirement) |
| Deployment `nginx-frontend` | HTTP front door |
| Job `library-migrate` | One-shot `migrate` + `db:seed` after MySQL is Ready |
| Services | Stable DNS names inside the cluster; NodePort for host access |

## 5. Minikube prerequisites

Install:

- Docker Engine
- Minikube
- kubectl

Suggested laptop resources:

- 2 CPUs
- ≥ 3 GiB RAM available for the Minikube VM/container
- ≥ 20 GiB free disk

Check:

```bash
docker info
minikube version
kubectl version --client
```

## 6. Installation instructions (quick path)

From the repository root:

```bash
bash kubernetes/scripts/deploy.sh
bash kubernetes/scripts/verify.sh
```

`deploy.sh` will:

1. Start Minikube if needed.
2. Build `library-ms-app:latest` from `docker/Dockerfile`.
3. Load the image into Minikube (`minikube image load`).
4. Create the `production` namespace.
5. Create `library-secrets` if missing (local coursework defaults).
6. Apply manifests.
7. Wait for MySQL and Laravel.
8. Run migrations/seeders via a Job.
9. Wait for Nginx.
10. Print the application URL.

## 7. Image build / load instructions (manual)

```bash
# From repository root
docker build -t library-ms-app:latest -f docker/Dockerfile .

# Make the image visible to the Minikube container runtime
minikube image load library-ms-app:latest

# Confirm
minikube image ls | grep library-ms-app
```

Do **not** rely on a private Docker Hub image or registry pull secrets for this coursework deployment.

## 8. Secret and ConfigMap configuration

### ConfigMaps (safe to commit)

Applied from `kubernetes/base/configmap.yaml`.

Important values:

- `DB_HOST=mysql`
- `DB_DATABASE=library`
- `SESSION_DRIVER=database` (required so sessions survive across the two Laravel Pods)
- `CACHE_STORE=database`
- `RUN_MIGRATIONS=false` / `SEED_DATABASE=false` (migrations run once via Job)

### Secrets (never commit real values)

Preferred creation (also done by `deploy.sh`):

```bash
APP_KEY="base64:$(openssl rand -base64 32)"

kubectl create secret generic library-secrets \
  --namespace=production \
  --from-literal=MYSQL_ROOT_PASSWORD='rootsecret' \
  --from-literal=MYSQL_USER='library' \
  --from-literal=MYSQL_PASSWORD='secret' \
  --from-literal=APP_KEY="${APP_KEY}"
```

Template only: `kubernetes/base/secret.example.yaml`

Base64 in Kubernetes Secret manifests is **encoding, not encryption**.

## 9. Deployment instructions (manual step-by-step)

```bash
minikube start --cpus=2 --memory=3072 --driver=docker

docker build -t library-ms-app:latest -f docker/Dockerfile .
minikube image load library-ms-app:latest

kubectl apply -f kubernetes/base/namespace.yaml
# create secret (see section 8) if it does not exist

kubectl apply -f kubernetes/base/configmap.yaml
kubectl apply -f kubernetes/mysql/mysql-service.yaml
kubectl apply -f kubernetes/mysql/mysql-statefulset.yaml
kubectl rollout status statefulset/mysql -n production --timeout=300s

kubectl apply -f kubernetes/app/laravel-deployment.yaml
kubectl apply -f kubernetes/app/laravel-service.yaml
kubectl rollout status deployment/laravel-backend -n production --timeout=300s

# Then run the migrate Job (see deploy.sh) or:
kubectl exec -n production deploy/laravel-backend -- php artisan migrate --force
kubectl exec -n production deploy/laravel-backend -- php artisan db:seed --force

kubectl apply -f kubernetes/nginx/nginx-deployment.yaml
kubectl apply -f kubernetes/nginx/nginx-service.yaml
kubectl rollout status deployment/nginx-frontend -n production --timeout=300s
```

## 10. Service and networking instructions

| Service | Type | Port | Purpose |
|---------|------|------|---------|
| `nginx-frontend` | NodePort | `80` → node `30080` | Browser access |
| `laravel-backend` | ClusterIP | `9000` | FastCGI from Nginx |
| `mysql` | ClusterIP | `3306` | Laravel DB host name `mysql` |
| `mysql-headless` | Headless | `3306` | StatefulSet DNS |

There is no custom Ingress controller in this Stage 3 tree. NodePort keeps Minikube access simple and reproducible.

## 11. How to access the application

```bash
minikube ip
# Example: http://192.168.49.2:30080/login

curl -s http://$(minikube ip):30080/up
curl -s http://$(minikube ip):30080/api/health
curl -s http://$(minikube ip):30080/api/ready

# Alternative helper
minikube service nginx-frontend -n production --url
```

Demo accounts (from seeders; password `password`):

| Role | Email |
|------|--------|
| Admin | `admin@library.com` |
| Librarian | `librarian@library.com` |
| Member | `member@library.com` |

## 12. How to verify Pods and Deployments

```bash
kubectl get nodes
kubectl get pods -n production -o wide
kubectl get deployments -n production
kubectl get statefulsets -n production
kubectl get services -n production
kubectl get pvc -n production
kubectl get endpoints -n production
kubectl get events -n production --sort-by=.metadata.creationTimestamp

bash kubernetes/scripts/verify.sh
```

Expected initial state:

- `laravel-backend` Deployment: **2/2** ready
- `nginx-frontend` Deployment: **1/1** ready
- `mysql` StatefulSet: **1/1** ready
- PVC for MySQL: **Bound**

## 13. Self-healing demonstration

Explain: a Deployment owns a ReplicaSet. The ReplicaSet continually reconciles the number of Pods to `.spec.replicas`. Deleting one Pod does not change the desired count, so Kubernetes creates a replacement Pod automatically.

```bash
# List application Pods
kubectl get pods -n production -l app=laravel-backend

# Delete ONE running Pod (replace the name)
kubectl delete pod <POD_NAME> -n production

# Watch the replacement appear
kubectl get pods -n production -l app=laravel-backend -w

# Confirm the app still answers
curl -s http://$(minikube ip):30080/up
curl -s http://$(minikube ip):30080/api/ready
```

While the deleted Pod terminates, the second replica continues serving traffic through the Service.

## 14. Scaling demonstration

Start from **two** replicas, then scale to **four** with **one** command:

```bash
kubectl get deploy laravel-backend -n production

kubectl scale deployment/laravel-backend --replicas=4 -n production

kubectl get pods -n production -l app=laravel-backend
kubectl get deploy laravel-backend -n production
```

Return to the coursework baseline:

```bash
kubectl scale deployment/laravel-backend --replicas=2 -n production
```

## 15. Database persistence verification

```bash
# Optional: create a visible row via the UI (add a book) or tinker

# Delete an application Pod (not MySQL)
kubectl delete pod -n production -l app=laravel-backend

# Wait until 2 Laravel Pods are Ready again
kubectl get pods -n production -l app=laravel-backend

# Data should still be present
curl -s http://$(minikube ip):30080/api/ready

# Confirm PVC still Bound
kubectl get pvc -n production
```

Normal cleanup keeps PVCs:

```bash
bash kubernetes/scripts/cleanup.sh
```

Destroy MySQL data only when you intend to:

```bash
bash kubernetes/scripts/cleanup.sh --wipe-data
```

## 16. Troubleshooting

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `ImagePullBackOff` for `library-ms-app` | Image not loaded into Minikube | `minikube image load library-ms-app:latest` |
| Laravel Pods CrashLoop | Secret missing / wrong `APP_KEY` / DB password | `kubectl describe pod …`; recreate `library-secrets` |
| Nginx Ready but `/up` fails | PHP-FPM Service/endpoints | `kubectl get ep laravel-backend -n production` |
| `/api/ready` returns 503 | MySQL not Ready or wrong `DB_*` | `kubectl logs statefulset/mysql -n production` |
| PVC Pending | StorageClass / disk | `kubectl get sc,pvc -n production` |
| Minikube won't start | RAM/CPU pressure | Close apps; `minikube start --memory=2048` |
| Port confusion | Using localhost without Minikube IP | Use `$(minikube ip):30080` or `minikube service` |

Useful logs:

```bash
kubectl logs -n production deploy/laravel-backend --tail=100
kubectl logs -n production deploy/nginx-frontend --tail=100
kubectl logs -n production statefulset/mysql --tail=100
kubectl describe pod -n production -l app=laravel-backend
```

## 17. Cleanup instructions

```bash
# Remove workloads; keep PVC + Secret (MySQL data kept)
bash kubernetes/scripts/cleanup.sh

# Also destroy MySQL PVC data
bash kubernetes/scripts/cleanup.sh --wipe-data

# Delete entire namespace
bash kubernetes/scripts/cleanup.sh --all

# Optional: stop or delete the cluster
minikube stop
# minikube delete
```
