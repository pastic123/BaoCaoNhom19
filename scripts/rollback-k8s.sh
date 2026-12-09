#!/usr/bin/env bash
set -euo pipefail
NAMESPACE="${NAMESPACE:-devsecops}"
kubectl -n "$NAMESPACE" rollout undo deployment/devsecops-web
kubectl -n "$NAMESPACE" rollout status deployment/devsecops-web --timeout=180s
