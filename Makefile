SHELL := /bin/bash

KIND_CLUSTER := ztrust
ISTIO_PROFILE := demo
KC_NS := keycloak
APP_NS := app
SPIRE_NS := spire

UI_IMG := ztrust/ui:local
ORDERS_IMG := ztrust/orders:local
PAYMENTS_IMG := ztrust/payments:local

.PHONY: bootstrap build load deploy keycloak-setup port-forward demo-user-flow demo-s2s rotate clean

bootstrap:
	@echo ">>> Create kind cluster '$(KIND_CLUSTER)'"
	-kind delete cluster --name $(KIND_CLUSTER)
	kind create cluster --name $(KIND_CLUSTER)
	@echo ">>> Install Istio ($(ISTIO_PROFILE))"
	istioctl install -y --set profile=$(ISTIO_PROFILE)
	@echo ">>> Create namespaces & label for injection"
	kubectl create ns $(KC_NS) || true
	kubectl create ns $(APP_NS) || true
	kubectl create ns $(SPIRE_NS) || true
	kubectl label ns $(APP_NS) istio-injection=enabled --overwrite
	@echo ">>> Install Keycloak via Helm (Bitnami)"
	helm repo add bitnami https://charts.bitnami.com/bitnami
	helm upgrade --install keycloak bitnami/keycloak -n $(KC_NS) \
	  --set proxy=edge \
	  --set auth.adminUser=admin \
	  --set auth.adminPassword=admin123
	@echo ">>> Wait for Keycloak pod ready"
	kubectl -n $(KC_NS) rollout status statefulset/keycloak --timeout=300s

build:
	@echo ">>> Build service images"
	docker build -t $(UI_IMG) services/ui
	docker build -t $(ORDERS_IMG) services/orders
	docker build -t $(PAYMENTS_IMG) services/payments

load:
	@echo ">>> Load images into kind"
	kind load docker-image $(UI_IMG) --name $(KIND_CLUSTER)
	kind load docker-image $(ORDERS_IMG) --name $(KIND_CLUSTER)
	kind load docker-image $(PAYMENTS_IMG) --name $(KIND_CLUSTER)

deploy:
	@echo ">>> Apply app workloads"
	kubectl apply -f k8s/apps
	@echo ">>> Apply Istio gateway & routing"
	kubectl apply -f k8s/istio/gateway-virtualservice.yaml
	@echo ">>> Apply Istio mTLS in app ns"
	kubectl apply -f k8s/istio/peer-auth-strict.yaml -n $(APP_NS)
	@echo ">>> Apply JWT policies for orders"
	kubectl apply -f k8s/istio/requestauth-orders.yaml -n $(APP_NS)
	kubectl apply -f k8s/istio/authz-orders.yaml -n $(APP_NS)
	@echo ">>> Deploy OPA + EnvoyFilter for payments"
	kubectl apply -f k8s/istio/opa/opa-deployment.yaml -n $(APP_NS)
	kubectl apply -f k8s/istio/opa/policy-configmap.yaml -n $(APP_NS)
	kubectl apply -f k8s/istio/opa/envoyfilter-payments.yaml -n $(APP_NS)
	@echo ">>> (Optional) Deploy SPIRE demo"
	kubectl apply -f k8s/spire

keycloak-setup:
	@echo ">>> Configure Keycloak realm & clients (ztrust)"
	bash keycloak/setup/keycloak-setup.sh

port-forward:
	@echo ">>> Port-forward Istio Ingress :8080"
	@-pkill -f "kubectl -n istio-system port-forward svc/istio-ingressgateway 8080:80" || true
	kubectl -n istio-system port-forward svc/istio-ingressgateway 8080:80 &
	@sleep 2 && echo "Open: curl -i -H 'Host: ui.local.ztrust.test' http://127.0.0.1:8080/"

demo-user-flow:
	@echo ">>> Without token -> 401"
	curl -i -H "Host: ui.local.ztrust.test" http://127.0.0.1:8080/orders || true
	@echo ">>> Get user token from Keycloak"
	TOKEN=$$(curl -s -X POST http://127.0.0.1:8080/realms/ztrust/protocol/openid-connect/token \
	  -H 'Content-Type: application/x-www-form-urlencoded' \
	  -d 'grant_type=password&client_id=ui&username=demo&password=demo&scope=orders:read' | jq -r '.access_token'); \
	echo "$${TOKEN:0:60}..."; \
	echo ">>> With token -> 200"; \
	curl -i -H "Host: ui.local.ztrust.test" -H "Authorization: Bearer $$TOKEN" http://127.0.0.1:8080/orders

demo-s2s:
	@echo ">>> Call /call-payments via orders (orders exchanges token -> payments)"
	TOKEN=$$(curl -s -X POST http://127.0.0.1:8080/realms/ztrust/protocol/openid-connect/token \
	  -H 'Content-Type: application/x-www-form-urlencoded' \
	  -d 'grant_type=password&client_id=ui&username=demo&password=demo&scope=orders:read' | jq -r '.access_token'); \
	curl -i -H "Host: ui.local.ztrust.test" -H "Authorization: Bearer $$TOKEN" http://127.0.0.1:8080/call-payments

rotate:
	@echo ">>> Restart SPIRE agent to show SVID rotation"
	kubectl -n spire rollout restart ds/spire-agent || true
	kubectl -n spire logs ds/spire-agent --tail=50 || true

clean:
	@echo ">>> Delete kind cluster"
	-kind delete cluster --name $(KIND_CLUSTER)
