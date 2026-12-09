#!/usr/bin/env python3
"""Security Gate: doc bao cao Gitleaks / Semgrep / Trivy va quyet dinh PASS/FAIL.

Chinh sach (co the doi o dau file):
  - Gitleaks : bat ky secret nao        -> FAIL
  - Semgrep  : finding ERROR hoac WARNING -> FAIL (INFO bi bo qua)
  - Trivy    : lo hong/secret HIGH hoac CRITICAL (fs va image) -> FAIL
Thieu hoac khong doc duoc bao cao -> FAIL (fail-closed, tranh "quet hong ma van qua").

Dung:  python scripts/security_gate.py [thu_muc_bao_cao]   (mac dinh: reports)
Exit code: 0 = PASS, 1 = FAIL.
Chi dung thu vien chuan, in ASCII de chay duoc tren console Windows.
"""
import json
import os
import sys

SEMGREP_BLOCKING = {"ERROR", "WARNING"}
TRIVY_BLOCKING = {"HIGH", "CRITICAL"}


def load(path):
    """Tra ve (du_lieu, loi). loi = None neu doc duoc."""
    if not os.path.isfile(path):
        return None, "thieu bao cao"
    try:
        with open(path, encoding="utf-8-sig") as fh:
            text = fh.read().strip()
        if not text:
            return None, "bao cao rong"
        return json.loads(text), None
    except (OSError, ValueError) as exc:
        return None, "khong doc duoc bao cao (%s)" % exc


def count_gitleaks(data):
    # Gitleaks ghi [] khi sach (hoac null o mot so phien ban)
    return len(data) if isinstance(data, list) else 0


def count_semgrep(data):
    results = data.get("results") or []
    return sum(
        1
        for r in results
        if str((r.get("extra") or {}).get("severity", "")).upper() in SEMGREP_BLOCKING
    )


def count_trivy(data):
    total = 0
    for res in data.get("Results") or []:
        for key in ("Vulnerabilities", "Secrets", "Misconfigurations"):
            for item in res.get(key) or []:
                if str(item.get("Severity", "")).upper() in TRIVY_BLOCKING:
                    total += 1
    return total


CHECKS = [
    # (ten hien thi, ten file, ham dem, nhan don vi)
    ("Gitleaks", "gitleaks.json", count_gitleaks, "finding(s)"),
    ("Semgrep", "semgrep.json", count_semgrep, "ERROR/WARNING finding(s)"),
    ("trivy-fs.json", "trivy-fs.json", count_trivy, "HIGH/CRITICAL finding(s)"),
    ("trivy-image.json", "trivy-image.json", count_trivy, "HIGH/CRITICAL finding(s)"),
]


def main(argv):
    reports = argv[1] if len(argv) > 1 else "reports"
    print("[SECURITY GATE] Doc bao cao trong: %s" % reports)

    failures = []
    for name, fname, counter, unit in CHECKS:
        data, err = load(os.path.join(reports, fname))
        if err:
            failures.append(" - %s: %s" % (name, err))
            continue
        n = counter(data)
        if n > 0:
            failures.append(" - %s: %d %s" % (name, n, unit))
        else:
            print(" [OK] %s: 0 %s" % (name, unit))

    if failures:
        for line in failures:
            print(line)
        print("[SECURITY GATE] FAIL")
        print("[DUNG] Security Gate KHONG DAT - pipeline dung, khong deploy.")
        return 1

    print("[SECURITY GATE] PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
