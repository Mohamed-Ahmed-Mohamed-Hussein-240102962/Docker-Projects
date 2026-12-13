#!/usr/bin/env bash
# Data Persistence Demonstration for Stage 4 Hybrid Deployment
# This script demonstrates that data persists when application Pods are deleted
# because the database runs on Ubuntu (outside Kubernetes)
set -euo pipefail

NAMESPACE="production"

log() { printf '\n==> %s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

log "=========================================="
log "Stage 4 Data Persistence Demonstration"
log "=========================================="
log ""
log "This test demonstrates that data persists when"
log "application Pods are deleted because the database"
log "runs on Ubuntu (outside Kubernetes)."
log ""

log "Step 1: Check current Laravel backend Pods"
kubectl get pods -n "${NAMESPACE}" -l app=laravel-backend -o wide

log ""
log "Step 2: Get current book count from database"
POD_NAME=$(kubectl get pods -n "${NAMESPACE}" -l app=laravel-backend -o jsonpath='{.items[0].metadata.name}')
log "Using pod: ${POD_NAME}"

INITIAL_COUNT=$(kubectl exec -n "${NAMESPACE}" "${POD_NAME}" -- php artisan tinker --execute="echo Book::count();" 2>/dev/null | grep -oP '\d+' || echo "0")
log "Initial book count: ${INITIAL_COUNT}"

log ""
log "Step 3: Add a test book to the database"
log "This simulates user creating data through the application"
kubectl exec -n "${NAMESPACE}" "${POD_NAME}" -- php artisan tinker --execute="
\$book = new \App\Models\Book();
\$book->title = 'Persistence Test Book ' . time();
\$book->author = 'Test Author';
\$book->isbn = 'TEST-' . time();
\$book->copies = 10;
\$book->save();
echo 'Book ID: ' . \$book->id;
" 2>/dev/null || fail "Failed to create test book"

log ""
log "Step 4: Verify the book was added"
NEW_COUNT=$(kubectl exec -n "${NAMESPACE}" "${POD_NAME}" -- php artisan tinker --execute="echo Book::count();" 2>/dev/null | grep -oP '\d+' || echo "0")
log "Book count after adding: ${NEW_COUNT}"

if [ "$NEW_COUNT" -gt "$INITIAL_COUNT" ]; then
  log "SUCCESS: Book count increased from ${INITIAL_COUNT} to ${NEW_COUNT}"
else
  fail "FAILED: Book count did not increase"
fi

log ""
log "Step 5: Delete all Laravel backend Pods"
log "This simulates a Pod failure or rolling update"
kubectl delete pods -n "${NAMESPACE}" -l app=laravel-backend --grace-period=5 --timeout=30s

log ""
log "Step 6: Wait for Kubernetes to recreate the Pods"
log "Kubernetes will automatically recreate Pods due to the Deployment"
kubectl rollout status deployment/laravel-backend -n "${NAMESPACE}" --timeout=120s

log ""
log "Step 7: Get the new Pod name"
NEW_POD_NAME=$(kubectl get pods -n "${NAMESPACE}" -l app=laravel-backend -o jsonpath='{.items[0].metadata.name}')
log "New pod: ${NEW_POD_NAME}"

log ""
log "Step 8: Verify the data still exists in the new Pod"
FINAL_COUNT=$(kubectl exec -n "${NAMESPACE}" "${NEW_POD_NAME}" -- php artisan tinker --execute="echo Book::count();" 2>/dev/null | grep -oP '\d+' || echo "0")
log "Book count after Pod recreation: ${FINAL_COUNT}"

if [ "$FINAL_COUNT" -eq "$NEW_COUNT" ]; then
  log "=========================================="
  log "PERSISTENCE TEST PASSED"
  log "=========================================="
  log ""
  log "Data persisted across Pod deletion!"
  log "Initial count: ${INITIAL_COUNT}"
  log "After adding: ${NEW_COUNT}"
  log "After Pod deletion: ${FINAL_COUNT}"
  log ""
  log "This proves that:"
  log "  1. Database is independent of Kubernetes Pods"
  log "  2. Data persists on Ubuntu host filesystem"
  log "  3. New Pods reconnect to the same database"
  log ""
  log "To clean up the test book, run:"
  log "  kubectl exec -n production <pod-name> -- php artisan tinker --execute=\"App\\\Models\\\Book::where('title', 'like', 'Persistence Test%')->delete();\""
else
  fail "FAILED: Book count changed from ${NEW_COUNT} to ${FINAL_COUNT}"
fi
