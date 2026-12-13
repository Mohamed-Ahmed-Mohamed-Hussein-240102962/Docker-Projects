#!/bin/sh
set -eu

cd /var/www/html

mkdir -p \
  storage/app/public \
  storage/app/private \
  storage/framework/cache/data \
  storage/framework/sessions \
  storage/framework/views \
  storage/logs \
  bootstrap/cache

# Check for stored APP_KEY in storage (persists across container recreates)
if [ -f storage/.app_key ]; then
  STORED_KEY=$(cat storage/.app_key)
  echo "Found stored APP_KEY in storage/.app_key"
fi

if [ -d .env ]; then
  echo "ERROR: /var/www/html/.env is a directory." >&2
  echo "Remove it on the host, then run: bash scripts/init-env.sh" >&2
  exit 1
fi

if [ ! -f .env ]; then
  echo "No .env found; copying from .env.example"
  cp .env.example .env
  chmod 644 .env
fi

# Prefer an APP_KEY already provided by the environment (Kubernetes Secret).
# This keeps every replica on the same key. Never rotate an existing key.
if [ -n "${APP_KEY:-}" ] && echo "$APP_KEY" | grep -Eq '^base64:.+'; then
  echo "Using APP_KEY from environment"
  if grep -q '^APP_KEY=' .env; then
    sed -i "s|^APP_KEY=.*|APP_KEY=$APP_KEY|" .env
  else
    echo "APP_KEY=$APP_KEY" >> .env
  fi
elif ! grep -Eq '^APP_KEY=base64:.+' .env; then
  echo "Generating Laravel application key"
  if [ -n "${STORED_KEY:-}" ]; then
    echo "Using stored APP_KEY from volume"
    sed -i "s|^APP_KEY=.*|APP_KEY=$STORED_KEY|" .env
  else
    php artisan key:generate --force --no-interaction
    # Store the generated key for persistence
    GENERATED_KEY=$(grep '^APP_KEY=' .env | cut -d '=' -f2)
    echo "$GENERATED_KEY" > storage/.app_key
    echo "Stored APP_KEY in storage/.app_key for persistence"
  fi
else
  echo "Laravel application key already present; leaving it unchanged"
fi

php artisan package:discover --ansi --no-interaction >/dev/null 2>&1 || true

echo "Waiting for MySQL at ${DB_HOST:-mysql}:${DB_PORT:-3306}..."
i=0
until php -r '
$host = getenv("DB_HOST") ?: "mysql";
$port = getenv("DB_PORT") ?: "3306";
$user = getenv("DB_USERNAME") ?: "library";
$pass = getenv("DB_PASSWORD") ?: "";
try {
    new PDO("mysql:host={$host};port={$port}", $user, $pass);
    exit(0);
} catch (Throwable $e) {
    exit(1);
}
'; do
  i=$((i + 1))
  if [ "$i" -ge 30 ]; then
    echo "MySQL did not become reachable in time" >&2
    exit 1
  fi
  sleep 2
done
echo "MySQL is reachable"

if [ "${RUN_MIGRATIONS:-false}" = "true" ]; then
  echo "Applying pending database migrations"
  php artisan migrate --force --no-interaction
fi

if [ "${SEED_DATABASE:-false}" = "true" ]; then
  echo "Running idempotent database seeders"
  php artisan db:seed --force --no-interaction
fi

chown -R www-data:www-data storage bootstrap/cache || true
chmod -R 775 storage bootstrap/cache || true

echo "Starting PHP-FPM"
exec php-fpm
