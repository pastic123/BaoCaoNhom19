#!/usr/bin/env bash
set -euo pipefail
TARGET="${1:-http://127.0.0.1:5000}"
ZAP_IMAGE="${ZAP_IMAGE:-ghcr.io/zaproxy/zaproxy:2.16.0}"
mkdir -p reports
chmod 777 reports
rc=0
docker run --rm --network host -v "$PWD/reports:/zap/wrk:rw" "$ZAP_IMAGE" \
  zap-baseline.py -t "$TARGET" -J zap-report.json -r zap-report.html -m 3 || rc=$?
echo "[dast-zap] zap-baseline exit code: $rc"
if [ "$rc" -eq 0 ] || [ "$rc" -eq 2 ]; then exit 0; fi
exit "$rc"
