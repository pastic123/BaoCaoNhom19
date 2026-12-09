#!/usr/bin/env bash
set -euo pipefail
mkdir -p reports

python -m pip install --upgrade pip "setuptools>=78.1.1" wheel
python -m pip install -r app/requirements-dev.txt
python -m pytest -q

GL_MODE=()
if [ ! -d .git ]; then
  echo "[local-ci] Không có .git -> Gitleaks chạy với --no-git"
  GL_MODE=(--no-git)
fi
docker run --rm \
  -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0=/repo \
  -v "$PWD:/repo" -w /repo zricethezav/gitleaks:v8.24.2 detect --source=/repo "${GL_MODE[@]}" \
  --redact --report-format=json --report-path=reports/gitleaks.json --exit-code=0

docker run --rm -v "$PWD:/src" -w /src semgrep/semgrep:1.99.0 \
  semgrep scan --metrics=off --exclude reports --exclude image --config p/owasp-top-ten --config p/python --config p/security-audit \
  --json --output reports/semgrep.json .

docker build --build-arg APP_VERSION=local -t devsecops-demo:local .
docker run --rm -v "$PWD:/work" aquasec/trivy:0.58.1 fs --ignore-unfixed --severity HIGH,CRITICAL \
  --format json --output /work/reports/trivy-fs.json /work
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "$PWD:/work" aquasec/trivy:0.58.1 image \
  --ignore-unfixed --severity HIGH,CRITICAL --format json --output /work/reports/trivy-image.json devsecops-demo:local

python scripts/security_gate.py reports
