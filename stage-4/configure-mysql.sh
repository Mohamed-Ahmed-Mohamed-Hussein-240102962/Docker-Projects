#!/usr/bin/env bash
# Configure MySQL on Ubuntu for Stage 4 hybrid deployment
# This script must be run with sudo privileges
# Usage: sudo bash stage-4/configure-mysql.sh

set -euo pipefail

log() { printf '\n==> %s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

if [ "$EUID" -ne 0 ]; then
    fail "This script must be run as root (use sudo)"
fi

log "Checking current MySQL bind address"
MYSQL_CONF="/etc/mysql/mysql.conf.d/mysqld.cnf"
if [ ! -f "$MYSQL_CONF" ]; then
    fail "MySQL configuration file not found at $MYSQL_CONF"
fi

# Backup current configuration
BACKUP_FILE="/etc/mysql/mysql.conf.d/mysqld.cnf.backup.$(date +%Y%m%d_%H%M%S)"
cp "$MYSQL_CONF" "$BACKUP_FILE"
log "Backed up MySQL configuration to $BACKUP_FILE"

# Change bind-address from 127.0.0.1 to 0.0.0.0 to allow external connections
log "Configuring MySQL to listen on all interfaces (0.0.0.0)"
sed -i 's/^bind-address\s*=\s*127.0.0.1/bind-address = 0.0.0.0/' "$MYSQL_CONF"

log "Restarting MySQL service"
systemctl restart mysql

# Wait for MySQL to be ready
log "Waiting for MySQL to be ready"
for i in {1..30}; do
    if systemctl is-active --quiet mysql; then
        log "MySQL is active"
        break
    fi
    if [ $i -eq 30 ]; then
        fail "MySQL failed to start after restart"
    fi
    sleep 1
done

log "Verifying MySQL is listening on all interfaces"
sleep 2
ss -tlnp | grep 3306 || fail "MySQL is not listening on port 3306"

log "Creating or updating database and user for Stage 4"
# Execute SQL commands
mysql <<'EOF'
-- Create database if not exists
CREATE DATABASE IF NOT EXISTS library CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- Create user for Kubernetes connections (allow from any host for Minikube)
-- In production, restrict to specific Minikube network
CREATE USER IF NOT EXISTS 'library'@'%' IDENTIFIED BY 'secret';

-- Grant privileges
GRANT ALL PRIVILEGES ON library.* TO 'library'@'%';

-- Also allow localhost connections for local testing
CREATE USER IF NOT EXISTS 'library'@'localhost' IDENTIFIED BY 'secret';
GRANT ALL PRIVILEGES ON library.* TO 'library'@'localhost';

FLUSH PRIVILEGES;

-- Verify
SELECT user, host FROM mysql.user WHERE user='library';
SHOW DATABASES;
EOF

log "MySQL configuration complete"
log "Database: library"
log "User: library"
log "Password: secret (CHANGE THIS IN PRODUCTION)"
log "MySQL is now listening on 0.0.0.0:3306"
log ""
log "Kubernetes Pods can now connect using:"
log "  DB_HOST: $(ip -4 addr show ens33 | grep -oP '(?<=inet\s)\d+(\.\d+){3}')"
log "  DB_PORT: 3306"
log "  DB_DATABASE: library"
log "  DB_USERNAME: library"
log "  DB_PASSWORD: secret"
