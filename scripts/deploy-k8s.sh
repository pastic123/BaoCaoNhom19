#!/usr/bin/env bash
set -euo pipefail
NAMESPACE="${NAMESPACE:-devsecops}"
IMAGE="${IMAGE:-devsecops-demo:local}"
kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
sed "s|devsecops-demo:local|${IMAGE}|g; s|namespace: devsecops|namespace: ${NAMESPACE}|g" k8s/deployment.yaml | kubectl apply -f -
sed "s|namespace: devsecops|namespace: ${NAMESPACE}|g" k8s/service.yaml | kubectl apply -f -
kubectl -n "$NAMESPACE" rollout status deployment/devsecops-web --timeout=180s
