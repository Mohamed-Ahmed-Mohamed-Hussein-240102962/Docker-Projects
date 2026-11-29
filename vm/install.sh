#!/usr/bin/env bash
# Stage 1 installer for the Library Management System on Ubuntu Server.
# Intended for a dedicated VirtualBox VM. Review before running on a shared host.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run this script with sudo: sudo bash docs/stage-1-vm/install.sh" >&2
  exit 1
fi

if [ ! -f /etc/os-release ]; then
  echo "This installer supports Ubuntu Server only." >&2
  exit 1
fi
# shellcheck disable=SC1091
. /etc/os-release
if [ "${ID:-}" != "ubuntu" ]; then
  echo "This installer supports Ubuntu Server only (found: ${ID:-unknown})." >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
APP_SRC="$REPO_ROOT/src"
APP_PUBLIC="$APP_SRC/public"
TARGET_LINK="/var/www/library-ms"
PHP_VERSION="8.2"

if [ ! -f "$APP_SRC/artisan" ]; then
  echo "Laravel application not found at $APP_SRC" >&2
  exit 1
fi

DB_NAME="${DB_NAME:-library}"
DB_USER="${DB_USER:-library}"
DB_PASSWORD="${DB_PASSWORD:-secret}"
APP_URL="${APP_URL:-http://$(hostname -I | awk '{print $1}')}"

export DEBIAN_FRONTEND=noninteractive

echo "==> Installing base packages"
apt-get update
apt-get install -y \
  software-properties-common \
  ca-certificates \
  curl \
  unzip \
  git \
  nginx \
  mysql-server \
  ufw

echo "==> Installing PHP ${PHP_VERSION} and extensions"
add-apt-repository -y ppa:ondrej/php
apt-get update
apt-get install -y \
  "php${PHP_VERSION}-fpm" \
  "php${PHP_VERSION}-cli" \
  "php${PHP_VERSION}-mysql" \
  "php${PHP_VERSION}-mbstring" \
  "php${PHP_VERSION}-xml" \
  "php${PHP_VERSION}-curl" \
  "php${PHP_VERSION}-zip" \
  "php${PHP_VERSION}-bcmath" \
  "php${PHP_VERSION}-intl" \
  "php${PHP_VERSION}-gd"

update-alternatives --set php "/usr/bin/php${PHP_VERSION}"

echo "==> Installing Composer 2"
if ! command -v composer >/dev/null 2>&1 || composer -V 2>/dev/null | grep -q 'Composer 1'; then
  curl -sS https://getcomposer.org/installer -o /tmp/composer-setup.php
  php /tmp/composer-setup.php --install-dir=/usr/local/bin --filename=composer
  rm -f /tmp/composer-setup.php
fi

echo "==> Configuring MySQL database and user"
systemctl enable --now mysql
mysql <<SQL
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASSWORD}';
CREATE USER IF NOT EXISTS '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${DB_PASSWORD}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'localhost';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'127.0.0.1';
FLUSH PRIVILEGES;
SQL

echo "==> Linking application to ${TARGET_LINK}"
mkdir -p /var/www
ln -sfn "$REPO_ROOT" "$TARGET_LINK"

if [ ! -f "$APP_SRC/.env" ]; then
  cp "$APP_SRC/.env.example" "$APP_SRC/.env"
fi

sed -i "s|^APP_URL=.*|APP_URL=${APP_URL}|" "$APP_SRC/.env"
sed -i "s|^DB_CONNECTION=.*|DB_CONNECTION=mysql|" "$APP_SRC/.env"
sed -i "s|^DB_HOST=.*|DB_HOST=127.0.0.1|" "$APP_SRC/.env"
sed -i "s|^DB_PORT=.*|DB_PORT=3306|" "$APP_SRC/.env"
sed -i "s|^DB_DATABASE=.*|DB_DATABASE=${DB_NAME}|" "$APP_SRC/.env"
sed -i "s|^DB_USERNAME=.*|DB_USERNAME=${DB_USER}|" "$APP_SRC/.env"
sed -i "s|^DB_PASSWORD=.*|DB_PASSWORD=${DB_PASSWORD}|" "$APP_SRC/.env"

echo "==> Installing PHP dependencies"
cd "$APP_SRC"
composer install --no-interaction --prefer-dist --optimize-autoloader

if ! grep -Eq '^APP_KEY=base64:.+' .env; then
  php artisan key:generate --force --no-interaction
fi

php artisan migrate --force --no-interaction
php artisan db:seed --force --no-interaction

echo "==> Setting Laravel permissions"
chown -R www-data:www-data "$APP_SRC/storage" "$APP_SRC/bootstrap/cache"
chmod -R 775 "$APP_SRC/storage" "$APP_SRC/bootstrap/cache"

echo "==> Configuring Nginx"
NGINX_SITE="/etc/nginx/sites-available/library-ms"
sed "s|/var/www/library-ms/src/public|${APP_PUBLIC}|g" "$SCRIPT_DIR/nginx.conf" > "$NGINX_SITE"
ln -sfn "$NGINX_SITE" /etc/nginx/sites-enabled/library-ms
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl enable --now nginx "php${PHP_VERSION}-fpm" mysql
systemctl reload nginx
systemctl restart "php${PHP_VERSION}-fpm"

if command -v ufw >/dev/null 2>&1; then
  ufw allow OpenSSH || true
  ufw allow 'Nginx Full' || ufw allow 80/tcp || true
fi

echo
echo "Stage 1 installation finished."
echo "Application root: $APP_SRC"
echo "Try: curl -I http://127.0.0.1/up"
echo "From the host browser, open http://<vm-ip>/"
echo "Demo admin: admin@library.com / password"
echo "Change DB_PASSWORD and demo passwords before any shared deployment."
