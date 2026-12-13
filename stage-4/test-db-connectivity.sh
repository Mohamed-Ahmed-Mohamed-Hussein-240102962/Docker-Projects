#!/usr/bin/env bash
# Test database connectivity from Kubernetes Pods to Ubuntu MySQL (Stage 4)
# This script should be run after MySQL is configured on Ubuntu
set -euo pipefail

NAMESPACE="production"

log() { printf '\n==> %s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

log "Getting network interface information"
ip addr show

log "Minikube network information"
minikube ip

log "Detecting Ubuntu VM IP for MySQL connection"
VM_INTERFACE=$(ip -4 addr show | grep -E '^\s*inet\s' | grep -v '127.0.0.1' | grep -v '172\.' | grep -v '192.168.49\.' | head -1 | awk '{print $2}' | cut -d'/' -f1 || echo "")
log "Detected VM IP: ${VM_INTERFACE}"

if [ -z "$VM_INTERFACE" ]; then
  log "Trying ens33 interface (common VMware)"
  VM_INTERFACE=$(ip -4 addr show ens33 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' || echo "")
  log "VM IP from ens33: ${VM_INTERFACE}"
fi

if [ -z "$VM_INTERFACE" ]; then
  fail "Could not detect Ubuntu VM IP address"
fi

log "Checking if MySQL is listening on the VM"
ss -tlnp | grep 3306 || log "MySQL may not be running or not listening on expected port"

log "Testing connectivity from host to MySQL at ${VM_INTERFACE}:3306"
if timeout 5 bash -c "cat < /dev/null > /dev/tcp/${VM_INTERFACE}/3306" 2>/dev/null; then
  log "Host can reach MySQL at ${VM_INTERFACE}:3306"
else
  log "Host cannot reach MySQL at ${VM_INTERFACE}:3306 (MySQL may be listening only on localhost)"
  log "Run: sudo bash stage-4/configure-mysql.sh"
fi

log "Checking if Stage 4 is deployed"
if kubectl get namespace production >/dev/null 2>&1; then
  log "Production namespace exists"
  POD_NAME=$(kubectl get pods -n "${NAMESPACE}" -l app=laravel-backend -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || echo "")
  if [ -n "$POD_NAME" ]; then
    log "Found Laravel pod: ${POD_NAME}"
    log "Testing TCP connectivity from Pod to ${VM_INTERFACE}:3306"
    kubectl exec -n "${NAMESPACE}" "${POD_NAME}" -- timeout 5 bash -c "cat < /dev/null > /dev/tcp/${VM_INTERFACE}/3306" 2>/dev/null && log "Pod can reach MySQL at ${VM_INTERFACE}:3306" || log "Pod cannot reach MySQL at ${VM_INTERFACE}:3306"
  else
    log "No Laravel pods found - deploy Stage 4 first"
  fi
else
  log "Production namespace does not exist - deploy Stage 4 first"
fi

log "========================================"
log "MySQL Connectivity Test Summary"
log "========================================"
log "Ubuntu VM IP: ${VM_INTERFACE}"
log "MySQL Port: 3306"
log ""
log "If connectivity fails:"
log "1. Run: sudo bash stage-4/configure-mysql.sh"
log "2. Ensure MySQL is running: systemctl status mysql"
log "3. Check firewall rules: sudo ufw status"
log "4. Deploy Stage 4: bash stage-4/kubernetes/scripts/deploy.sh"
