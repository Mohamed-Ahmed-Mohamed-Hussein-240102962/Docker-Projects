# Library Management System

CET322 Cloud Computing project (El Sewedy University of Technology). A Laravel 12 library application with role-based access (Admin, Librarian, Member), a Blade web UI, and a Sanctum REST API.

This repository covers:

- **Stage 1** — Ubuntu virtual machine (Nginx + PHP-FPM + MySQL)
- **Stage 2** — Docker Compose (Nginx + Laravel PHP-FPM + MySQL 8)
- **Stage 3** — Kubernetes on Minikube (Deployment, Service, self-healing, scaling)
- **Stage 4** — Hybrid deployment (MySQL on Ubuntu, Docker image, Kubernetes orchestration)

## Project objectives

- Deploy the existing application on a Linux VM with a documented, repeatable process.
- Package the same stack in containers that a teammate can start after cloning.
- Orchestrate the same stack on Kubernetes with two application replicas, Service exposure, self-healing, and manual scaling to four replicas.
- Combine all three deployment techniques into a hybrid architecture that leverages the strengths of each approach.
- Keep secrets out of Git, persist MySQL data, and avoid destroying data on a normal shutdown.
- Preserve application behaviour; deployment files are the main change set.

## Technologies and versions

| Layer | Technology | Version |
|-------|------------|---------|
| Application | Laravel | 12.x |
| Language | PHP | 8.2+ (`composer.json` requires `^8.2`) |
| Auth (web) | Laravel session auth | — |
| Auth (API) | Laravel Sanctum | 4.x |
| Authorization | spatie/laravel-permission | 6.x |
| Database | MySQL | 8.0 |
| Web server | Nginx | 1.18+ (VM) / 1.27 Alpine (Docker/K8s) |
| PHP runtime | PHP-FPM | 8.2 |
| Containers | Docker Engine + Compose v2 | Engine 24+ / Compose 2.x |
| Orchestration | Kubernetes + Minikube + kubectl | client v1.28+ recommended |
| Frontend | Blade + static CSS in `src/public/css` | Vite exists but is not required to serve the current UI |

## System architecture

```mermaid
flowchart LR
    Browser["Browser / Postman"]
    subgraph stage2 ["Stage 2 Docker"]
        Nginx["nginx :80 in container<br/>published as APP_PORT"]
        App["app: php-fpm :9000"]
        DB["mysql:8.0"]
        Vol[("mysql-data volume")]
        Nginx -->|"static /public"| Public["src/public"]
        Nginx -->|"FastCGI"| App
        App --> DB
        DB --> Vol
    end
    Browser --> Nginx
```

```mermaid
flowchart LR
    HostBrowser["Host browser"]
    subgraph stage3 ["Stage 3 Kubernetes / Minikube"]
        NP["Service nginx-frontend<br/>NodePort 30080"]
        NDep["Deployment nginx-frontend"]
        LSvc["Service laravel-backend :9000"]
        LDep["Deployment laravel-backend<br/>2 replicas"]
        MSvc["Service mysql :3306"]
        MSet["StatefulSet mysql"]
        PVC[("PVC mysql data")]
        HostBrowser --> NP --> NDep --> LSvc --> LDep --> MSvc --> MSet --> PVC
    end
```

```mermaid
flowchart LR
    subgraph stage4 ["Stage 4 Hybrid - Single Ubuntu VM"]
        direction TB
        subgraph ubuntu ["Ubuntu 20.04 VM"]
            subgraph s1 ["Stage 1: Bare-Metal"]
                MySQL["MySQL on Ubuntu<br/>0.0.0.0:3306"]
                Data[("Host filesystem")]
                MySQL --> Data
            end
            subgraph s2 ["Stage 2: Docker Image"]
                Img["library-ms-app:latest"]
            end
            subgraph s3 ["Stage 3: Kubernetes"]
                NP4["nginx-frontend<br/>NodePort 30080"]
                LD4["laravel-backend<br/>2 replicas"]
                NP4 --> LD4
                LD4 -.->|"TCP 3306"| MySQL
                LD4 -->|"uses"| Img
            end
        end
    end
```

- Nginx is the only HTTP entry point.
- PHP-FPM executes Laravel.
- MySQL stores users, roles, books, borrows, sessions, and jobs.
- In Docker and Kubernetes, MySQL is not published to the host.
- **Stage 4**: MySQL runs directly on Ubuntu, application uses Docker image, Kubernetes manages Pods.

## Repository structure

```text
.
├── docker/                         # Stage 2 Docker deployment
│   ├── Dockerfile                  # Laravel / PHP-FPM image
│   ├── docker-compose.yml          # nginx + app + mysql
│   ├── nginx/                      # Nginx configuration
│   ├── php/                        # PHP-FPM configuration
│   ├── scripts/                    # Helper scripts
│   └── README.md
├── kubernetes/                    # Stage 3 Kubernetes manifests + scripts
│   ├── base/                      # Base infrastructure
│   │   ├── namespace.yaml
│   │   ├── configmap.yaml
│   │   └── secret.example.yaml    # template only
│   ├── mysql/                     # MySQL resources
│   │   ├── mysql-service.yaml
│   │   └── mysql-statefulset.yaml
│   ├── app/                       # Laravel application
│   │   ├── laravel-deployment.yaml  # starts at 2 replicas
│   │   └── laravel-service.yaml
│   ├── nginx/                     # Nginx frontend
│   │   ├── nginx-deployment.yaml
│   │   └── nginx-service.yaml
│   ├── scripts/                   # Automation scripts
│   │   ├── deploy.sh
│   │   ├── verify.sh
│   │   └── cleanup.sh
│   └── README.md
├── docs/stage-3-kubernetes/        # Stage 3 student guide
│   └── README.md
├── stage-4/                        # Stage 4 hybrid deployment
│   ├── architecture.mmd            # Architecture diagram
│   ├── configure-mysql.sh          # MySQL configuration script
│   ├── test-db-connectivity.sh     # Database connectivity test
│   ├── kubernetes/                 # Kubernetes manifests (no MySQL)
│   │   ├── base/
│   │   ├── app/
│   │   ├── nginx/
│   │   └── scripts/
│   └── README.md
├── vm/                             # Stage 1 VM deployment
│   ├── install.sh
│   ├── nginx.conf
│   ├── database-setup.md
│   ├── troubleshooting.md
│   └── README.md
├── src/                            # Laravel application
├── .env.example                    # Compose variables (no production secrets)
└── README.md
```

## Prerequisites

| Stage | Requirements |
|-------|----------------|
| Stage 1 VM | Ubuntu Server, VirtualBox, Git, internet access |
| Stage 2 Docker | Git, Docker Engine, Docker Compose v2; host port **8080** free |
| Stage 3 Kubernetes | Git, Docker, Minikube, kubectl; ~2 CPUs and ≥3 GiB RAM for Minikube |
| Stage 4 Hybrid | All of the above + sudo access to configure MySQL |

## Quick start — Stage 2 (Docker)

```bash
git clone <repository-url>
cd Docker-Projects
bash docker/scripts/init-env.sh
cd docker
docker compose up -d --build
docker compose ps
```

Open [http://127.0.0.1:8080/login](http://127.0.0.1:8080/login).

`docker compose down` keeps the MySQL volume. Do not add `-v` unless you intend to delete library data.

Full notes: [docker/README.md](docker/README.md).

## Stage 1 — VM installation

On a **fresh Ubuntu VM**:

```bash
git clone <repository-url> /home/<user>/Docker-Projects
cd /home/<user>/Docker-Projects
sudo bash vm/install.sh
```

Then browse to `http://<vm-ip>/login`.

Manual steps: [vm/README.md](vm/README.md).

## Stage 3 — Kubernetes (Minikube)

```bash
bash kubernetes/scripts/deploy.sh
bash kubernetes/scripts/verify.sh
```

Application URL:

```bash
echo "http://$(minikube ip):30080/login"
```

Course demos:

```bash
# Self-healing
kubectl get pods -n production -l app=laravel-backend
kubectl delete pod <POD_NAME> -n production
kubectl get pods -n production -l app=laravel-backend -w

# Scale 2 → 4 with one command
kubectl scale deployment/laravel-backend --replicas=4 -n production
kubectl get pods -n production -l app=laravel-backend
```

Full guide: [docs/stage-3-kubernetes/README.md](docs/stage-3-kubernetes/README.md).

## Stage 4 — Hybrid Deployment

Stage 4 combines all three deployment techniques:

- **Database**: MySQL running directly on Ubuntu (from Stage 1)
- **Application**: Docker image `library-ms-app:latest` (from Stage 2)
- **Orchestration**: Kubernetes Deployments and Services (from Stage 3)

All components run inside a single Ubuntu VM.

```bash
# 1. Configure MySQL to accept connections from Kubernetes Pods
sudo bash stage-4/configure-mysql.sh

# 2. Deploy the hybrid architecture
bash stage-4/kubernetes/scripts/deploy.sh

# 3. Verify the deployment
bash stage-4/kubernetes/scripts/verify.sh
```

Application URL:

```bash
echo "http://$(minikube ip):30080/login"
```

Full guide: [stage-4/README.md](stage-4/README.md).

### Docker → Kubernetes mapping

| Docker service | Kubernetes resource | Notes |
|----------------|---------------------|-------|
| `app` | Deployment `laravel-backend` | PHP-FPM, **2 replicas** initially |
| `nginx` | Deployment `nginx-frontend` | NodePort **30080** |
| `mysql` | StatefulSet `mysql` | 1 replica + PVC |

## Environment configuration

Never commit `.env` files or real Kubernetes Secret data.

**Stage 2 (Docker):** copy `.env.example` → `.env`. Laravel settings are injected by Compose. The entrypoint can generate `APP_KEY` on first boot.

**Stage 1 (VM):** copy `src/.env.example` → `src/.env`.

**Stage 3 (Kubernetes):** create Secret `library-secrets` (done automatically by `deploy.sh`). See `kubernetes/base/secret.example.yaml` for the template shape only.

## Database setup and migrations

```bash
# Docker
docker compose exec app php artisan migrate --force
docker compose exec app php artisan db:seed --force

# VM (from src/)
php artisan migrate --force
php artisan db:seed --force

# Kubernetes (also run by deploy.sh Job)
kubectl exec -n production deploy/laravel-backend -- php artisan migrate --force
```

## Demo accounts

Password for each seeded account is `password`.

| Role | Email |
|------|--------|
| Admin | `admin@library.com` |
| Librarian | `librarian@library.com` |
| Member | `member@library.com` |

Postman collection: `src/Library_API.postman_collection.json`.

## Common troubleshooting commands

```bash
# Docker
docker compose ps
docker compose logs --tail=100 nginx app mysql
curl -s http://127.0.0.1:8080/up

# Kubernetes
kubectl get pods -n production -o wide
kubectl get events -n production --sort-by=.metadata.creationTimestamp
bash kubernetes/scripts/verify.sh
curl -s http://$(minikube ip):30080/up
```

VM troubleshooting: [vm/troubleshooting.md](vm/troubleshooting.md).

## Git collaboration workflow

Branches:

- `main` — stable, demonstrable version
- `develop` — shared integration
- `feature/<short-name>` — individual work

```bash
git checkout develop
git pull
git checkout -b feature/fix-nginx-timeout
# ... edit, test ...
git add -A
git status
git commit -m "Fix Nginx FastCGI timeout for long catalogue queries"
git push -u origin feature/fix-nginx-timeout
```

Open a pull request into `develop`. Do not commit `src/.env`, `vendor/`, `node_modules/`, TLS private keys, or real passwords. Do not force-push `main` or `develop`.

## Current project progress

| Stage | Status |
|-------|--------|
| Application (Laravel LMS) | Implemented (web UI + API) |
| Stage 1 VM deployment docs + installer | In repository |
| Stage 2 Docker Compose | In repository |
| Stage 3 Kubernetes (Minikube) | Implemented — verify on your machine with `bash kubernetes/scripts/deploy.sh` |
| Stage 4 Hybrid deployment | Implemented — see `stage-4/README.md` |

## License

Application scaffolding follows the Laravel MIT license. Coursework documentation in this repository is for CET322 team use.
