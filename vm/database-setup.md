# Stage 1 — Database setup

This application uses **MySQL 8** and Laravel migrations. Do not create application tables by hand.

## 1. Confirm MySQL is running

```bash
sudo systemctl enable --now mysql
sudo systemctl status mysql
```

On some Ubuntu images the service name is `mysqld`. Use whichever `systemctl status` accepts.

## 2. Create the database and application user

Connect as root:

```bash
sudo mysql
```

Run:

```sql
CREATE DATABASE IF NOT EXISTS library CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE USER IF NOT EXISTS 'library'@'localhost' IDENTIFIED BY 'secret';
GRANT ALL PRIVILEGES ON library.* TO 'library'@'localhost';
FLUSH PRIVILEGES;
```

Change `secret` before any shared or assessed deployment. Use the same value in `src/.env`.

Verify:

```sql
SHOW DATABASES;
SELECT user, host FROM mysql.user WHERE user = 'library';
QUIT;
```

## 3. Laravel environment values (VM)

In `src/.env`:

```dotenv
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=library
DB_USERNAME=library
DB_PASSWORD=secret
SESSION_DRIVER=database
CACHE_STORE=file
QUEUE_CONNECTION=sync
```

`DB_HOST` must be `127.0.0.1` on the VM. Use `mysql` only inside Docker Compose.

## 4. Application key, migrations, and seeders

From the Laravel root (`src/`):

```bash
php artisan key:generate
php artisan migrate --force
php artisan db:seed --force
```

`key:generate` without `--force` will refuse to overwrite an existing key in recent Laravel versions; do not add `--force` unless you intentionally want to invalidate encrypted data and sessions.

Seeders are idempotent. The first seed creates demo users listed in the root README.

## 5. Connectivity check

```bash
php artisan db:show
php artisan migrate:status
```

Both commands must succeed before Nginx traffic is useful.

## 6. Resetting the database (destructive)

Only when you intend to wipe library data:

```bash
php artisan migrate:fresh --seed --force
```

This does not delete the MySQL data directory; it drops and recreates application tables.
