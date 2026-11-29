# Virtual Machine Deployment

Deploy the Library Management System on a dedicated Ubuntu Server virtual machine (VirtualBox) using Nginx, PHP-FPM 8.2, Composer 2, and MySQL 8.

Do **not** run `install.sh` on a shared workstation that already hosts unrelated Nginx/MySQL sites unless you have reviewed every step. This host was designed for a student VM.

## Target software

| Component | Version |
|-----------|---------|
| Guest OS | Ubuntu Server 22.04 LTS (20.04 works via the PHP PPA) |
| PHP | 8.2 with FPM |
| Composer | 2.x |
| MySQL | 8.0 |
| Web server | Nginx |
| Application | Laravel 12 in `src/` |

## VirtualBox networking

Pick one:

1. **Bridged Adapter** — the VM gets an LAN IP. Browse to `http://<vm-ip>/` from the host.
2. **NAT + port forwarding** — forward host `8080` to guest `80`, then browse to `http://127.0.0.1:8080/`.
3. **Host-only Adapter** — browse to the host-only IP shown by `ip -4 addr`.

Confirm the guest IP:

```bash
ip -4 addr show
hostname -I
```

## Automated install (recommended on a fresh VM)

From the cloned repository:

```bash
sudo bash vm/install.sh
```

The script:

- installs Nginx, MySQL, PHP 8.2 extensions, and Composer 2
- creates database `library` and user `library`
- copies `src/.env.example` if `src/.env` is missing
- generates `APP_KEY` only when empty
- runs migrations and seeders
- installs the Nginx site from `nginx.conf`
- enables `nginx`, `php8.2-fpm`, and `mysql` on boot
- sets `storage/` and `bootstrap/cache` permissions

Optional overrides:

```bash
sudo DB_PASSWORD='choose-a-strong-password' APP_URL='http://192.168.56.10' bash vm/install.sh
```

## Manual install

Use this if you need to understand every step, or if `install.sh` is not appropriate.

### 1. System packages

```bash
sudo apt-get update
sudo apt-get install -y software-properties-common curl unzip git nginx mysql-server
sudo add-apt-repository -y ppa:ondrej/php
sudo apt-get update
sudo apt-get install -y php8.2-fpm php8.2-cli php8.2-mysql php8.2-mbstring php8.2-xml php8.2-curl php8.2-zip php8.2-bcmath php8.2-intl php8.2-gd
sudo update-alternatives --set php /usr/bin/php8.2
php -v
```

### 2. Composer 2

```bash
curl -sS https://getcomposer.org/installer -o /tmp/composer-setup.php
sudo php /tmp/composer-setup.php --install-dir=/usr/local/bin --filename=composer
composer -V
```

### 3. Application files

Clone (or copy) the repository. This documentation assumes:

```text
/var/www/library-ms          # git clone
/var/www/library-ms/src      # Laravel application
```

```bash
sudo mkdir -p /var/www
sudo git clone <repository-url> /var/www/library-ms
cd /var/www/library-ms/src
```

### 4. Database

Follow [database-setup.md](./database-setup.md).

### 5. Laravel environment

```bash
cd /var/www/library-ms/src
cp .env.example .env
nano .env
```

Set at least:

```dotenv
APP_URL=http://<vm-ip>
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=library
DB_USERNAME=library
DB_PASSWORD=secret
```

```bash
composer install --no-interaction --prefer-dist --optimize-autoloader
php artisan key:generate
php artisan migrate --force
php artisan db:seed --force
sudo chown -R www-data:www-data storage bootstrap/cache
sudo chmod -R 775 storage bootstrap/cache
```

### 6. Nginx and PHP-FPM

Copy [nginx.conf](../vm/nginx.conf) to `/etc/nginx/sites-available/library-ms`, enable it, remove the default site, then:

```bash
sudo nginx -t
sudo systemctl enable --now nginx php8.2-fpm mysql
sudo systemctl reload nginx
```

PHP-FPM must listen on `/run/php/php8.2-fpm.sock`.

### 7. Verify

On the VM:

```bash
php -v
composer -V
sudo systemctl is-active nginx php8.2-fpm mysql
curl -s http://127.0.0.1/up
curl -sI http://127.0.0.1/login
```

From the host browser open `http://<vm-ip>/login` and sign in with the demo admin account in the root README.

## Services on boot

`install.sh` enables `nginx`, `php8.2-fpm`, and `mysql`. To confirm:

```bash
systemctl is-enabled nginx php8.2-fpm mysql
```

## Next

If something fails, use [troubleshooting.md](./troubleshooting.md). Docker deployment is documented in `../docker/README.md`.
