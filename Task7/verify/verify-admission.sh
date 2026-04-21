#!/usr/bin/env bash
# Проверяем, что admission controller (PodSecurity + Gatekeeper)
# действительно блокирует небезопасные манифесты в audit-zone.

set -u

NS="audit-zone"
DIR="$(cd "$(dirname "$0")/../insecure-manifests" && pwd)"

pass=0
fail=0

for manifest in "$DIR"/*.yaml; do
  name=$(basename "$manifest")
  echo "=== apply ${name} ==="
  # --dry-run=server гоняет запрос через admission chain, не создавая ресурс
  out=$(kubectl apply -n "$NS" --dry-run=server -f "$manifest" 2>&1)
  rc=$?
  echo "$out"
  if [[ $rc -ne 0 ]]; then
    echo "OK: manifest rejected"
    pass=$((pass+1))
  else
    echo "FAIL: manifest accepted (should have been denied)"
    fail=$((fail+1))
  fi
  echo
done

echo "--- summary ---"
echo "rejected (expected): $pass"
echo "accepted (unexpected): $fail"
exit $fail
