# Kubernetes manifests (CET322 Stage 3)

Clean Minikube-oriented manifests for the Library Management System.

## Directory Structure

```
kubernetes/
├── base/                          # Base infrastructure
│   ├── namespace.yaml            # production namespace
│   ├── configmap.yaml            # App + Nginx ConfigMaps
│   └── secret.example.yaml       # Secret template (not applied by deploy.sh)
├── mysql/                         # MySQL resources
│   ├── mysql-service.yaml        # MySQL headless + ClusterIP Services
│   └── mysql-statefulset.yaml    # MySQL StatefulSet + PVC
├── app/                           # Laravel application
│   ├── laravel-deployment.yaml   # Laravel PHP-FPM Deployment (**2 replicas**)
│   └── laravel-service.yaml      # PHP-FPM ClusterIP Service (`:9000`)
├── nginx/                         # Nginx frontend
│   ├── nginx-deployment.yaml     # Nginx Deployment
│   └── nginx-service.yaml        # Nginx NodePort Service (`30080`)
├── scripts/                       # Automation scripts
│   ├── deploy.sh                 # Deploy to Minikube
│   ├── verify.sh                 # Verify deployment
│   └── cleanup.sh                # Clean up resources
└── README.md
```

## Quick Start

```bash
# Deploy the application
bash kubernetes/scripts/deploy.sh

# Verify the deployment
bash kubernetes/scripts/verify.sh

# Clean up (keeps MySQL data by default)
bash kubernetes/scripts/cleanup.sh
```

Full student guide: [docs/stage-3-kubernetes/README.md](../docs/stage-3-kubernetes/README.md)
