#!/usr/bin/env bash
# Проверяем, что исправленные (secure) манифесты успешно проходят
# валидацию в audit-zone и запускаются без нарушений.

set -u

NS="audit-zone"
DIR="$(cd "$(dirname "$0")/../secure-manifests" && pwd)"

pass=0
fail=0

for manifest in "$DIR"/*.yaml; do
  name=$(basename "$manifest")
  echo "=== apply ${name} ==="
  out=$(kubectl apply -n "$NS" -f "$manifest" 2>&1)
  rc=$?
  echo "$out"
  if [[ $rc -eq 0 ]]; then
    echo "OK: manifest accepted"
    pass=$((pass+1))
  else
    echo "FAIL: manifest rejected (should have been accepted)"
    fail=$((fail+1))
  fi
  echo
done

echo "--- pods in ${NS} ---"
kubectl get pods -n "$NS" -o wide

echo "--- summary ---"
echo "accepted (expected): $pass"
echo "rejected (unexpected): $fail"
exit $fail
