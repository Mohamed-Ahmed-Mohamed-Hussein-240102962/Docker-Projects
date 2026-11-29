# Stage 1 — Troubleshooting

## 403 Forbidden or Nginx directory listing

Nginx is not using Laravel's `public` directory.

- Document root must be `.../src/public`, not the repository root and not `src/`.
- Confirm with `grep root /etc/nginx/sites-enabled/library-ms`.
- `sudo nginx -t` then `sudo systemctl reload nginx`.

## 502 Bad Gateway

PHP-FPM is down, or Nginx is pointing at the wrong socket.

```bash
sudo systemctl status php8.2-fpm
ls -l /run/php/php8.2-fpm.sock
sudo tail -n 50 /var/log/nginx/error.log
```

The `fastcgi_pass` path in the site config must match the socket file.

## 500 Internal Server Error / blank page

Typical causes:

1. Missing `APP_KEY` in `src/.env`.
2. `storage/` or `bootstrap/cache` not writable by `www-data`.
3. Database connection failure.
4. Vendor directory missing (`composer install` not run).

```bash
cd /var/www/library-ms/src
php artisan config:clear
php artisan key:generate
sudo chown -R www-data:www-data storage bootstrap/cache
sudo chmod -R 775 storage bootstrap/cache
tail -n 80 storage/logs/laravel.log
```

## SQLSTATE[HY000] [1045] Access denied

The `.env` username/password do not match MySQL.

```bash
sudo mysql -e "SELECT user, host FROM mysql.user;"
```

Recreate the user as documented in `database-setup.md`. Laravel must use `127.0.0.1`, not `localhost`, if you created `'library'@'localhost'` and still see socket auth issues — or create `'library'@'127.0.0.1'` as well:

```sql
CREATE USER IF NOT EXISTS 'library'@'127.0.0.1' IDENTIFIED BY 'secret';
GRANT ALL PRIVILEGES ON library.* TO 'library'@'127.0.0.1';
FLUSH PRIVILEGES;
```

## SQLSTATE[HY000] [2002] Connection refused

MySQL is not running:

```bash
sudo systemctl start mysql
```

## Tables missing / "no such table: sessions"

Migrations were not applied. Sessions use the database driver.

```bash
cd /var/www/library-ms/src
php artisan migrate --force
php artisan db:seed --force
```

## Host browser cannot open the VM site

1. In VirtualBox, use a **Bridged Adapter** or add a **Host-only Adapter**. NAT alone does not expose port 80 to the host unless you add a port forward (host `8080` → guest `80`).
2. On the VM: `ip -4 addr show` and note the address.
3. `curl http://127.0.0.1/up` on the VM must return a successful Laravel health response.
4. `sudo ufw status` — allow port 80 if the firewall is active: `sudo ufw allow 80/tcp`.

## PHP version too old

This host image may ship PHP 7.4. Laravel 12 requires PHP 8.2+.

```bash
php -v
```

Install PHP 8.2 as in `README.md` / `install.sh`. Confirm Nginx uses `php8.2-fpm`, not `php7.4-fpm`.

## Composer errors (`Your PHP version does not satisfy...`)

You ran Composer with system PHP 7.4. Use PHP 8.2:

```bash
sudo update-alternatives --set php /usr/bin/php8.2
php -v
composer -V
```

Install Composer 2; Composer 1.10 cannot install this project.

## Permission denied writing logs

```bash
sudo chown -R www-data:www-data /var/www/library-ms/src/storage /var/www/library-ms/src/bootstrap/cache
sudo chmod -R 775 /var/www/library-ms/src/storage /var/www/library-ms/src/bootstrap/cache
```

If you run Artisan as your user and then as `www-data`, mixed ownership causes intermittent failures. Keep those two directories owned by `www-data` and use `sudo -u www-data php artisan ...` when needed.

## Changes to `.env` have no effect

```bash
cd /var/www/library-ms/src
php artisan config:clear
php artisan cache:clear
```

## `Role already exists` during seeding

Current seeders use `firstOrCreate` and can be re-run. If you are on an old seeder copy, update the repository and seed again, or run `php artisan migrate:fresh --seed --force` on an empty development database only.
