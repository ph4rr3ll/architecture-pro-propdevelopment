# Task7. Pod Security и OPA Gatekeeper в namespace `audit-zone`

В изолированном namespace `audit-zone` необходимо выстроить двухуровневую защиту от небезопасных манифестов подов и продемонстрировать, что admission chain отбрасывает нарушения.

Два уровня защиты:

1. Pod Security Admission
2. OPA Gatekeeper

## Требования к конфигурации подов в `audit-zone`

| Правило | Где проверяется |
|---|---|
| `privileged: true` запрещён | PSA restricted + `K8sDenyPrivileged` |
| `hostPath` запрещён | PSA restricted + `K8sDenyHostPath` |
| `runAsNonRoot: true` обязателен | PSA restricted + `K8sRunAsNonRoot` |
| `readOnlyRootFilesystem: true` обязателен | `K8sRunAsNonRoot` |

PSA restricted дополнительно требует `seccompProfile`, `allowPrivilegeEscalation: false` и `capabilities.drop: ["ALL"]` — secure-манифесты это учитывают.

## Структура

```
Task7/
├── 01-create-namespace.yaml          # namespace + метки PSS restricted
├── insecure-manifests/               # три нарушителя (должны быть отклонены)
├── secure-manifests/                 # исправленные (должны запуститься)
├── gatekeeper/
│   ├── constraint-templates/         # шаблоны
│   └── constraints/                  # инстансы политик для audit-zone
├── verify/
│   ├── verify-admission.sh           # insecure → deny
│   └── validate-security.sh          # secure → allow
├── audit-policy.yaml                 # политика аудита
└── README_FOR_REVIEWER.md
```

## 0. Подготовка кластера

Нужен кластер с установленным Gatekeeper:

```bash
kubectl apply -f https://raw.githubusercontent.com/open-policy-agent/gatekeeper/release-3.17/deploy/gatekeeper.yaml
kubectl -n gatekeeper-system wait --for=condition=Available deploy --all --timeout=120s
```

Pod Security Admission встроен в API server и включён по умолчанию с Kubernetes 1.25+.

## 1. Разворачиваем namespace и политики

```bash
kubectl apply -f 01-create-namespace.yaml

kubectl apply -f gatekeeper/constraint-templates/

kubectl wait --for=condition=established crd/k8sdenyprivileged crd/k8sdenyhostpath crd/k8srunasnonroot --timeout=60s
kubectl apply -f gatekeeper/constraints/
```

Проверка:

```bash
kubectl get ns audit-zone --show-labels
kubectl get constrainttemplates
kubectl get constraints
```

## 2. Воспроизводим нарушения (должны быть отклонены)

```bash
./verify/verify-admission.sh
```

Скрипт последовательно делает `kubectl apply --dry-run=server` каждого манифеста из `insecure-manifests/` и ждёт, что admission controller вернёт ошибку.

Ожидаемый вывод для каждого файла содержит одно из:

- `Error from server (Forbidden): ... violates PodSecurity "restricted:latest"` — сработал встроенный PSA;
- `admission webhook "validation.gatekeeper.sh" denied the request: [deny-privileged] ...` — сработал Gatekeeper.

В конце скрипт печатает счётчики; `rejected (expected): 3` — тест пройден.

## 3. Разворачиваем исправленные манифесты

```bash
./verify/validate-security.sh
```

Скрипт применяет все три манифеста из `secure-manifests/` и выводит `kubectl get pods -n audit-zone`. Ожидаем три пода в статусе `Running`.

Что именно поменяли в исправленных манифестах:

- убрали `privileged: true`, добавили `privileged: false` и `allowPrivilegeEscalation: false`;
- заменили `hostPath` на `emptyDir` (локальная эфемерная ФС пода);
- на pod-level `runAsNonRoot: true`, `runAsUser: 1000`;
- `readOnlyRootFilesystem: true`, `capabilities.drop: ["ALL"]`,и`seccompProfile: RuntimeDefault` — обязательные атрибуты PSS restricted.

## 4. Аудит-политика

`audit-policy.yaml` включает `level: RequestResponse` для операций с подамив `audit-zone` и с CRD Gatekeeper — чтобы в audit-логе оставались попытки деплоя небезопасных манифестов, их отклонения и правки самих политик.

Подключение на `minikube`:

```bash
minikube cp audit-policy.yaml /etc/kubernetes/audit-policy.yaml
minikube ssh -- sudo sed -i \
  -e '/--etcd-cafile/a\    - --audit-policy-file=/etc/kubernetes/audit-policy.yaml' \
  -e '/--etcd-cafile/a\    - --audit-log-path=/var/log/kubernetes/audit.log' \
  /etc/kubernetes/manifests/kube-apiserver.yaml
```

После перезапуска kube-apiserver (делается автоматически) в `/var/log/kubernetes/audit.log` появятся события по `pods` в `audit-zone` и по ресурсам Gatekeeper.

## 5. Очистка

```bash
kubectl delete -f secure-manifests/ --ignore-not-found
kubectl delete -f gatekeeper/constraints/
kubectl delete -f gatekeeper/constraint-templates/
kubectl delete -f 01-create-namespace.yaml
```