# Stage 4 – Hybrid Multi-Layer Deployment

This directory contains the Stage 4 hybrid deployment configuration for the Library Management System, combining all three deployment techniques from Stages 1, 2, and 3 into a single cohesive architecture.

## Overview

Stage 4 demonstrates a hybrid deployment approach that leverages the strengths of each deployment method:

- **Stage 1 (Bare-Metal)**: MySQL database running directly on Ubuntu VM
- **Stage 2 (Docker)**: Application container image (`library-ms-app:latest`)
- **Stage 3 (Kubernetes)**: Minikube orchestration for application Pods and services

All components run inside a single Ubuntu VM, managed by VMware Workstation.

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                   VMware Workstation                    │
│                                                         │
│  ┌───────────────────────────────────────────────────┐ │
│  │              Ubuntu 20.04 VM                       │ │
│  │                                                   │ │
│  │  STAGE 1 - BARE-METAL SERVICES                    │ │
│  │  ┌─────────────────────────────────────────────┐ │ │
│  │  │ MySQL 8.0                                   │ │ │
│  │  │ Listening: 0.0.0.0:3306                      │ │ │
│  │  │ Data: /var/lib/mysql                         │ │ │
│  │  └─────────────────────────────────────────────┘ │ │
│  │                      ^                            │ │
│  │                      | TCP 3306                   │ │
│  │                      |                            │ │
│  │  STAGE 2 - DOCKER IMAGE                         │ │
│  │  ┌─────────────────────────────────────────────┐ │ │
│  │  │ library-ms-app:latest                        │ │ │
│  │  │ PHP-FPM 8.2 + Laravel 12                    │ │ │
│  │  └─────────────────────────────────────────────┘ │ │
│  │                      |                            │ │
│  │                      v                            │ │
│  │  STAGE 3 - MINIKUBE / KUBERNETES                │ │
│  │  ┌─────────────────────────────────────────────┐ │ │
│  │  │ Deployment: nginx-frontend (1 replica)      │ │ │
│  │  │ Service: NodePort 30080                     │ │ │
│  │  │                                             │ │ │
│  │  │ Deployment: laravel-backend (2 replicas)    │ │ │
│  │  │ Service: ClusterIP 9000                     │ │ │
│  │  │                                             │ │ │
│  │  │ Pods connect to Ubuntu MySQL at            │ │ │
│  │  │ 192.168.172.130:3306                        │ │ │
│  │  └─────────────────────────────────────────────┘ │ │
│  │                                                   │ │
│  └───────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────┘
```

See [architecture.mmd](./architecture.mmd) for the detailed Mermaid diagram.

## Prerequisites

- Ubuntu 20.04 VM (with MySQL installed from Stage 1)
- Docker Engine running
- Minikube running with docker driver
- kubectl configured
- Sudo access to configure MySQL

## Quick Start

### 1. Configure MySQL on Ubuntu

MySQL must be configured to listen on all interfaces and allow connections from Kubernetes Pods:

```bash
sudo bash stage-4/configure-mysql.sh
```

This script:
- Backs up the current MySQL configuration
- Changes MySQL to listen on `0.0.0.0:3306` (all interfaces)
- Restarts MySQL
- Creates the `library` database and user
- Grants privileges for connections from any host (for Minikube)

**Security Note**: In production, restrict the MySQL user to specific IPs instead of `%`.

### 2. Deploy Stage 4

```bash
bash stage-4/kubernetes/scripts/deploy.sh
```

This script:
- Verifies Minikube is running
- Builds or reuses the Docker image `library-ms-app:latest`
- Loads the image into Minikube
- Detects the Ubuntu VM IP address
- Creates Kubernetes namespace, ConfigMaps, and Secrets
- Applies Laravel and Nginx Deployments and Services
- Patches the ConfigMap with the Ubuntu VM IP for database connection
- Runs database migrations and seeders against the Ubuntu MySQL

### 3. Verify Deployment

```bash
bash stage-4/kubernetes/scripts/verify.sh
```

### 4. Access the Application

```bash
echo "http://$(minikube ip):30080/login"
```

Demo credentials (password: `password`):
- Admin: `admin@library.com`
- Librarian: `librarian@library.com`
- Member: `member@library.com`

## Directory Structure

```
stage-4/
├── architecture.mmd              # Mermaid architecture diagram
├── configure-mysql.sh            # MySQL configuration script (requires sudo)
├── test-db-connectivity.sh       # Test script for database connectivity
├── test-persistence.sh           # Automated data persistence test
├── kubernetes/
│   ├── base/
│   │   ├── namespace.yaml        # Kubernetes namespace
│   │   ├── configmap.yaml        # App and Nginx ConfigMaps (DB_HOST = Ubuntu IP)
│   │   └── secret.example.yaml   # Secret template (not applied)
│   ├── app/
│   │   ├── laravel-deployment.yaml  # Laravel Deployment (2 replicas)
│   │   └── laravel-service.yaml     # Laravel Service (ClusterIP 9000)
│   ├── nginx/
│   │   ├── nginx-deployment.yaml    # Nginx Deployment (1 replica)
│   │   └── nginx-service.yaml       # Nginx Service (NodePort 30080)
│   └── scripts/
│       ├── deploy.sh            # Deployment script
│       ├── verify.sh            # Verification script
│       └── cleanup.sh           # Cleanup script
└── README.md
```

## Key Differences from Stage 3

| Aspect | Stage 3 | Stage 4 |
|--------|---------|---------|
| Database | MySQL StatefulSet in Kubernetes | MySQL on Ubuntu host |
| DB_HOST | `mysql` (Kubernetes Service) | Ubuntu VM IP (e.g., `192.168.172.130`) |
| MySQL PVC | Kubernetes PVC | Host filesystem (`/var/lib/mysql`) |
| MySQL Service | Kubernetes Service | None (direct TCP) |
| Application | Same | Same (reuses `library-ms-app:latest`) |
| Nginx | Same | Same |

## Network Configuration

The deployment script automatically detects the Ubuntu VM network interface. Typical configuration:

- **Ubuntu VM IP**: `192.168.172.130` (ens33 interface)
- **Minikube IP**: `192.168.49.2`
- **Database connection**: Pods connect to `192.168.172.130:3306`

If auto-detection fails, manually edit the ConfigMap:

```bash
kubectl patch configmap app-config -n production --type merge -p '{"data":{"DB_HOST":"<your-vm-ip>"}}'
```

## Data Persistence Demonstration

To demonstrate that data persists when Pods are deleted, use the automated test script:

```bash
bash stage-4/test-persistence.sh
```

This script:
1. Counts the current number of books in the database
2. Adds a test book through Laravel tinker
3. Verifies the book was added
4. Deletes all Laravel backend Pods
5. Waits for Kubernetes to recreate them
6. Verifies the data still exists in the new Pods

Or perform the test manually:

```bash
# 1. Create a test record through the application
# (e.g., add a new book via the web UI)

# 2. Verify the record exists in the database
kubectl exec -n production deploy/laravel-backend -- php artisan tinker --execute="echo Book::count();"

# 3. Delete the application Pods
kubectl delete pods -n production -l app=laravel-backend

# 4. Wait for Kubernetes to recreate them
kubectl rollout status deployment/laravel-backend -n production

# 5. Verify the record still exists
kubectl exec -n production deploy/laravel-backend -- php artisan tinker --execute="echo Book::count();"
```

The record should still be present because the database is on the Ubuntu host, not in Kubernetes.

## Troubleshooting

### MySQL not reachable from Pods

```bash
# Check MySQL is listening on all interfaces
ss -tlnp | grep 3306

# Should show: 0.0.0.0:3306 (not 127.0.0.1:3306)

# If not, reconfigure MySQL
sudo bash stage-4/configure-mysql.sh

# Test connectivity from a Pod
bash stage-4/test-db-connectivity.sh
```

### Pods cannot start

```bash
# Check Pod status
kubectl get pods -n production -o wide

# Check Pod logs
kubectl logs -n production <pod-name>

# Describe Pod for events
kubectl describe pod -n production <pod-name>
```

### Database connection errors

```bash
# Check ConfigMap DB_HOST value
kubectl get configmap app-config -n production -o yaml

# Check Secret values
kubectl get secret library-secrets -n production -o yaml

# Test MySQL connection from a Pod
kubectl exec -n production <laravel-pod> -- php artisan db:show
```

## Cleanup

To remove Kubernetes resources while preserving the Ubuntu MySQL database:

```bash
bash stage-4/kubernetes/scripts/cleanup.sh
```

This removes:
- Laravel and Nginx Deployments and Pods
- Kubernetes Services
- ConfigMaps
- Migration Jobs

This does NOT remove:
- Ubuntu MySQL database or data
- Docker images
- Minikube cluster

## Security Considerations

- The MySQL configuration script creates a user with host `%` for simplicity in the coursework environment
- In production, restrict to specific IP ranges or use VPN/private networks
- Change default passwords before any shared deployment
- Database credentials are stored in Kubernetes Secrets (not in Git)
- Use TLS for database connections in production

## Ubuntu 20.04 / PHP Compatibility Note

The Stage 1 bare-metal Laravel application may not work on Ubuntu 20.04 due to PHP version compatibility issues. However:

- MySQL service is independent and works correctly
- Docker and Kubernetes deployments use their own PHP runtime (PHP 8.2 in containers)
- Stage 4 uses the Docker image (Stage 2) which has the correct PHP version
- The PHP compatibility issue only affects the bare-metal web application, not the database service

## Acceptance Checklist

| Requirement | Status |
|-------------|--------|
| Single VM | PASS - All components run in one Ubuntu VM |
| Stage 1 Database | PASS - MySQL runs directly on Ubuntu |
| Stage 2 Docker Image | PASS - Reuses `library-ms-app:latest` |
| Stage 3 Kubernetes | PASS - Reuses existing Minikube cluster |
| Kubernetes Deployment | PASS - Laravel runs with 2 replicas |
| Kubernetes Service | PASS - Nginx NodePort 30080, Laravel ClusterIP 9000 |
| Database Networking | MANUAL - Requires `configure-mysql.sh` with sudo |
| Laravel Connectivity | TEST - Verify after MySQL configuration |
| Persistence | TEST - Demonstrate after deployment |
| Architecture Diagram | PASS - See `architecture.mmd` |
| Documentation | PASS - This README and scripts |
| Security | PASS - Secrets in Kubernetes, not in Git |

## Next Steps

1. Run `sudo bash stage-4/configure-mysql.sh` to configure MySQL
2. Run `bash stage-4/kubernetes/scripts/deploy.sh` to deploy
3. Run `bash stage-4/kubernetes/scripts/verify.sh` to verify
4. Access the application and test functionality
5. Perform the data persistence demonstration
6. Document any issues or deviations

## References

- Stage 1: `../vm/README.md`
- Stage 2: `../docker/README.md`
- Stage 3: `../kubernetes/README.md`
- Root README: `../README.md`
