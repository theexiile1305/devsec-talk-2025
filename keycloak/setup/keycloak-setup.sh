#!/usr/bin/env bash
set -euo pipefail

KC_NS=${KC_NS:-keycloak}
REALM=${REALM:-ztrust}
ADMIN=${ADMIN:-admin}
PASS=${PASS:-admin123}

echo ">>> Exec into keycloak pod and run kcadm"
POD=$(kubectl -n "$KC_NS" get pod -l app.kubernetes.io/name=keycloak -o jsonpath='{.items[0].metadata.name}')

kubectl -n "$KC_NS" exec -it "$POD" -- bash -lc '
set -e
/opt/bitnami/keycloak/bin/kcadm.sh config credentials --server http://127.0.0.1:8080 --realm master --user '"$ADMIN"' --password '"$PASS"'
/opt/bitnami/keycloak/bin/kcadm.sh create realms -s realm='"$REALM"' -s enabled=true || true

echo ">>> Create demo user demo/demo"
/opt/bitnami/keycloak/bin/kcadm.sh create users -r '"$REALM"' -s username=demo -s enabled=true || true
USER_ID=$(/opt/bitnami/keycloak/bin/kcadm.sh get users -r '"$REALM"' -q username=demo | jq -r '.[0].id')
/opt/bitnami/keycloak/bin/kcadm.sh set-password -r '"$REALM"' --userid "$USER_ID" --new-password demo

echo ">>> Create clients (ui public, orders & payments confidential)"
/opt/bitnami/keycloak/bin/kcadm.sh create clients -r '"$REALM"' -s clientId=ui -s publicClient=true -s directAccessGrantsEnabled=true -s "redirectUris=[\"http://ui.local.ztrust.test/*\"]" || true

/opt/bitnami/keycloak/bin/kcadm.sh create clients -r '"$REALM"' \
  -s clientId=orders -s publicClient=false -s serviceAccountsEnabled=true \
  -s directAccessGrantsEnabled=false -s standardFlowEnabled=false || true

/opt/bitnami/keycloak/bin/kcadm.sh create clients -r '"$REALM"' \
  -s clientId=payments -s publicClient=false -s serviceAccountsEnabled=true \
  -s authorizationServicesEnabled=true || true

ORDERS_ID=$(/opt/bitnami/keycloak/bin/kcadm.sh get clients -r '"$REALM"' -q clientId=orders | jq -r '.[0].id')
PAYMENTS_ID=$(/opt/bitnami/keycloak/bin/kcadm.sh get clients -r '"$REALM"' -q clientId=payments | jq -r '.[0].id')

echo ">>> Get orders client secret for k8s secret"
ORDERS_SECRET=$(/opt/bitnami/keycloak/bin/kcadm.sh get clients/$ORDERS_ID/client-secret -r '"$REALM"' | jq -r .value)
echo "$ORDERS_SECRET" | kubectl -n app create secret generic orders-client-secret --from-literal=CLIENT_SECRET=/dev/stdin --dry-run=client -o yaml | kubectl apply -f -

echo ">>> NOTE: Token Exchange (standard) must be enabled on target client (payments) and permit client orders."
echo "Open Admin UI -> Clients -> payments -> Tokens & Claims -> Token Exchange: enable and add permitted client: orders."
'
