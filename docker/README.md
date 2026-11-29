# Docker Deployment

This directory contains the Docker configuration for deploying the Library Management System.

## Structure

```
docker/
├── Dockerfile              # PHP-FPM 8.2 application container
├── docker-compose.yml      # Multi-container orchestration
├── entrypoint.sh          # Application startup script
├── nginx/
│   └── default.conf       # Nginx web server configuration
├── php/
│   ├── laravel.ini        # PHP configuration for Laravel
│   └── www.conf           # PHP-FPM pool configuration
└── scripts/
    └── init-env.sh        # Environment initialization script
```

## Services

The docker-compose.yml defines three services:

1. **nginx** - Web server (port 8080 by default)
2. **app** - PHP-FPM 8.2 application
3. **mysql** - MySQL 8.0 database

## Quick Start

From the repository root:

```bash
# Initialize environment files
bash docker/scripts/init-env.sh

# Build and start containers
cd docker
docker compose up -d --build
```

## Environment Variables

Create a `.env` file in the repository root (or use defaults):

```env
APP_PORT=8080
APP_URL=http://localhost:8080
MYSQL_DATABASE=library
MYSQL_USER=library
MYSQL_PASSWORD=secret
MYSQL_ROOT_PASSWORD=rootsecret
RUN_MIGRATIONS=true
SEED_DATABASE=true
```

## Volumes

- `mysql-data` - Persistent MySQL data
- `laravel-storage` - Laravel storage directory

## Health Checks

All services include health checks:
- nginx: HTTP health endpoint at `/up`
- app: PHP-FPM socket check on port 9000
- mysql: Database ping check

## Networks

Two networks are defined:
- `front-end` - Connects nginx and app
- `back-end` - Connects app and mysql

## Stopping

```bash
cd docker
docker compose down
```

To remove volumes as well:

```bash
docker compose down -v
```

## Logs

View logs for all services:

```bash
docker compose logs -f
```

View logs for a specific service:

```bash
docker compose logs -f app
```
