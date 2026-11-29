# Library Management System

CET322 Cloud Computing project. A Laravel 12 library application with role-based access (Admin, Librarian, Member), a Blade web UI, and a Sanctum REST API.

This repository is deployment-ready for:

- **Stage 1** — Ubuntu virtual machine (Nginx + PHP-FPM + MySQL)
- **Stage 2** — Docker Compose (Nginx + Laravel PHP-FPM + MySQL 8)

Stages 3 (Kubernetes) and 4 (hybrid) are intentionally not included yet.

## Project objectives

- Deploy the existing application on a Linux VM with a documented, repeatable process.
- Package the same stack in containers that a teammate can start after cloning.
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
| Web server | Nginx | 1.18+ (VM) / 1.27 Alpine (Docker) |
| PHP runtime | PHP-FPM | 8.2 |
| Containers | Docker Engine + Compose v2 | Engine 24+ / Compose 2.x |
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
    subgraph stage1 ["Stage 1 Ubuntu VM"]
        N["Nginx :80"]
        F["PHP-FPM 8.2 unix socket"]
        M["MySQL 8 localhost:3306"]
        Code["src/ public/index.php"]
        N --> Code
        N --> F
        F --> M
    end
    HostBrowser -->|"VM IP or forwarded port"| N
```

- Nginx is the only HTTP entry point.
- PHP-FPM executes Laravel.
- MySQL stores users, roles, books, borrows, sessions, and jobs.
- In Docker, MySQL is reachable only on the Compose network. It is not published to the host.

## Repository structure

```text
.
├── docker/                    # Docker deployment
│   ├── Dockerfile             # Laravel / PHP-FPM image
│   ├── docker-compose.yml     # nginx + app + mysql
│   ├── nginx/                 # Nginx configuration
│   ├── php/                   # PHP-FPM configuration
│   ├── scripts/               # Helper scripts
│   └── README.md              # Docker deployment guide
├── vm/                        # Virtual Machine deployment
│   ├── install.sh             # Automated VM installer
│   ├── nginx.conf             # VM Nginx configuration
│   ├── database-setup.md      # Database setup instructions
│   ├── troubleshooting.md    # VM troubleshooting guide
│   └── README.md              # VM deployment guide
├── src/                       # Laravel application
│   ├── app/                   # Controllers, models
│   ├── database/              # Migrations and seeders
│   ├── routes/                # web.php + api.php
│   ├── public/                # Web root
│   └── README.md              # Application documentation
├── .env.example               # Compose variables (no secrets of value)
└── README.md
```

## Prerequisites

**Stage 1 VM:** Ubuntu Server, VirtualBox, Git, and internet access to install packages.

**Stage 2 Docker:** Git, Docker Engine, Docker Compose v2. Port **8080** on the host should be free (port 80 is often already taken).

## Quick start — Stage 2 (recommended on a development PC)

```bash
git clone <repository-url>
cd Docker-Projects
bash docker/scripts/init-env.sh
cd docker
docker compose up -d --build
docker compose ps
```

Open [http://127.0.0.1:8080/login](http://127.0.0.1:8080/login).

```bash
docker compose logs -f app
docker compose exec app php artisan migrate --force
docker compose down
```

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

Manual steps, database SQL, Nginx config, and fixes: [vm/README.md](vm/README.md).

## Environment configuration

Never commit `.env` files.

**Stage 2 (Docker):**
- Copy `.env.example` → `.env` for Docker Compose variables (ports, database credentials, migration flags)
- Laravel configuration is injected via environment variables in `docker-compose.yml`
- The entrypoint generates `APP_KEY` automatically on first boot and stores it in the `laravel-storage` volume for persistence

**Stage 1 (VM):**
- Copy `src/.env.example` → `src/.env` for Laravel configuration
- Set database credentials and `APP_URL` to match the VM's IP address

Important Laravel values (VM):

```dotenv
APP_URL=http://<vm-ip>
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_DATABASE=library
DB_USERNAME=library
DB_PASSWORD=secret
```

Change passwords before any shared demonstration.

## Database setup and migrations

Schema lives in `src/database/migrations/` and must stay in Git.

```bash
# Docker
docker compose exec app php artisan migrate --force
docker compose exec app php artisan db:seed --force

# VM (from src/)
php artisan migrate --force
php artisan db:seed --force
```

Default container startup runs pending migrations and idempotent seeders. Disable with `RUN_MIGRATIONS=false` and `SEED_DATABASE=false` in `.env` after the first boot if you want strictly manual control.

## Demo accounts

These accounts are created by seeders for coursework only. Password for each is `password`.

| Role | Email |
|------|--------|
| Admin | `admin@library.com` |
| Librarian | `librarian@library.com` |
| Member | `member@library.com` |

A Postman collection is at `src/Library_API.postman_collection.json`.

## Common troubleshooting commands

```bash
docker compose ps
docker compose logs --tail=100 nginx app mysql
docker compose exec app php artisan config:clear
docker compose exec app php artisan migrate:status
curl -s http://127.0.0.1:8080/up
curl -s http://127.0.0.1:8080/api/health
curl -s http://127.0.0.1:8080/api/ready
```

VM:

```bash
sudo nginx -t
sudo systemctl status nginx php8.2-fpm mysql
tail -n 80 src/storage/logs/laravel.log
```

See [vm/troubleshooting.md](vm/troubleshooting.md).

## Git collaboration workflow

Branches:

- `main` — stable, demonstrable version
- `develop` — shared integration
- `feature/<short-name>` — individual work

Typical flow:

```bash
git clone <repository-url>
cd Docker-Projects
git checkout develop
git pull
git checkout -b feature/fix-nginx-timeout
# ... edit, test ...
git add -A
git status
git commit -m "Fix Nginx FastCGI timeout for long catalogue queries"
git push -u origin feature/fix-nginx-timeout
```

Open a pull request into `develop`. After review, merge `develop` into `main` for a stable snapshot.

Commit messages should explain **why**. Do not commit `src/.env`, `vendor/`, `node_modules/`, or real passwords.

Do not force-push `main` or `develop`.

## Current project progress

| Stage | Status |
|-------|--------|
| Application (Laravel LMS) | Implemented (web UI + API) |
| Stage 1 VM deployment docs + installer | In repository |
| Stage 2 Docker Compose | In repository |
| Stage 3 Kubernetes | Not started |
| Stage 4 Hybrid deployment | Not started |

## License

Application scaffolding follows the Laravel MIT license. Coursework documentation in this repository is for CET322 team use.
