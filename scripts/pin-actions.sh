#!/usr/bin/env bash
# Pin các GitHub Action trong workflow từ tag (v4, v5) sang commit SHA. Cần git và mạng.
set -euo pipefail
WF=".github/workflows/devsecops.yml"
refs=$(grep -oE 'actions/[A-Za-z0-9_-]+@v[0-9]+' "$WF" | sort -u || true)
[ -n "$refs" ] || { echo "Không còn action nào dùng tag."; exit 0; }
for ref in $refs; do
  repo="${ref%@*}"; tag="${ref#*@}"
  out=$(git ls-remote "https://github.com/$repo" "refs/tags/$tag" "refs/tags/$tag^{}")
  # Tag có chú thích thì dòng ^{} (đứng sau) mới là commit
  sha=$(printf '%s\n' "$out" | sort -k2 | tail -n1 | cut -f1)
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || { echo "Không lấy được SHA cho $ref" >&2; exit 1; }
  sed -i -E "s|$repo@$tag([^0-9.]\|$)|$repo@$sha # $tag\1|g" "$WF"
  echo "$ref -> $sha"
done
