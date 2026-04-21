#!/bin/bash

echo "[" > audit-extract.json

echo "Поиск доступа к secrets"
jq 'select(.objectRef.resource=="secrets" and (.verb=="list" or .verb=="get") and .responseStatus.status=="Failure")' audit.log > audit-extract.json
echo "," >> audit-extract.json

echo "Поиск выполнения exec в pod"
jq 'select(.objectRef.subresource=="exec")' audit.log >> audit-extract.json
echo "," >> audit-extract.json

echo "Поиск создания rolebindings"
jq 'select(.objectRef.resource=="rolebindings" and .verb=="create")' audit.log >> audit-extract.json
echo "," >> audit-extract.json

echo "Поиск создания privileged pod"
jq 'select(.objectRef.resource=="pods" and (.requestObject.spec.containers | length)>0 and .requestObject.spec.containers[].securityContext.privileged==true) ' audit.log >> audit-extract.json

echo "]" >> audit-extract.json

echo "Результаты анализа сохранены: ./audit-extract.json"