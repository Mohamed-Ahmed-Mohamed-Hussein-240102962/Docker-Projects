#!/usr/bin/env bash
# Remove application workloads from the production namespace.
# By default this does NOT delete PersistentVolumeClaims (MySQL data is kept).
#
# Usage:
#   bash kubernetes/scripts/cleanup.sh           # delete workloads, keep PVC/Secret
#   bash kubernetes/scripts/cleanup.sh --wipe-data # also delete PVCs (destroys MySQL data)
#   bash kubernetes/scripts/cleanup.sh --all       # delete namespace (everything inside)
set -euo pipefail

NAMESPACE="production"
WIPE_DATA=0
DELETE_NS=0

for arg in "$@"; do
  case "$arg" in
    --wipe-data) WIPE_DATA=1 ;;
    --all) DELETE_NS=1 ;;
    -h|--help)
      sed -n '2,9p' "$0"
      exit 0
      ;;
    *)
      printf 'Unknown argument: %s\n' "$arg" >&2
      exit 1
      ;;
  esac
done

if [[ "${DELETE_NS}" -eq 1 ]]; then
  printf 'Deleting namespace %s (includes Secrets, PVCs, and all workloads)\n' "${NAMESPACE}"
  kubectl delete namespace "${NAMESPACE}" --ignore-not-found
  printf 'Done.\n'
  exit 0
fi

printf 'Deleting Jobs, Deployments, StatefulSets, and Services in %s\n' "${NAMESPACE}"
kubectl delete job library-migrate -n "${NAMESPACE}" --ignore-not-found
kubectl delete deployment laravel-backend nginx-frontend -n "${NAMESPACE}" --ignore-not-found
kubectl delete statefulset mysql -n "${NAMESPACE}" --ignore-not-found
kubectl delete service laravel-backend nginx-frontend mysql mysql-headless -n "${NAMESPACE}" --ignore-not-found
kubectl delete configmap app-config nginx-config -n "${NAMESPACE}" --ignore-not-found

if [[ "${WIPE_DATA}" -eq 1 ]]; then
  printf 'WARNING: deleting PersistentVolumeClaims (MySQL data will be lost)\n'
  kubectl delete pvc -l app=mysql -n "${NAMESPACE}" --ignore-not-found
  # StatefulSet volumeClaimTemplates label may differ; delete by name prefix too.
  kubectl get pvc -n "${NAMESPACE}" -o name | grep 'data-mysql-' | xargs -r kubectl delete -n "${NAMESPACE}"
else
  printf 'Kept PersistentVolumeClaims (MySQL data preserved). Use --wipe-data to destroy them.\n'
fi

printf 'Kept Secret library-secrets (if present). Delete manually if needed:\n'
printf '  kubectl delete secret library-secrets -n %s\n' "${NAMESPACE}"
printf 'Cleanup complete.\n'
