# Laravel application (`src/`)

This directory is the Laravel 12 Library Management System.

## Deployment

- **Docker**: See `../docker/README.md` for containerized deployment
- **VM**: See `../vm/README.md` for VirtualBox VM deployment

## Quick Start (Docker)

From the repository root:

```bash
bash docker/scripts/init-env.sh
cd docker
docker compose up -d --build
```

## Directory Structure

Standard Laravel 12 structure:
- `app/` - Application logic (Models, Controllers, etc.)
- `config/` - Configuration files
- `database/` - Migrations and seeders
- `public/` - Web-accessible files
- `resources/` - Views and assets
- `routes/` - Route definitions
- `storage/` - Application storage (logs, cache, etc.)
- `tests/` - PHPUnit tests
