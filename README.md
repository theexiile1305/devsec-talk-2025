# Zero Trust with Keycloak — Lab (Istio + SPIRE + OPA)

> Workshop repo placeholder: https://github.com/theexiile1305/devsec-talk-2025

## Prerequisites
- Docker, kind, kubectl, helm, istioctl
- jq, yq
- (optional) k9s
- Linux/macOS shell
- Timezone: Europe/Berlin (timestamps in examples)

## Quickstart

```bash
# 1) Create cluster + Istio + Keycloak
make bootstrap

# 2) Build local images and load into kind
make build load

# 3) Deploy app stack + Istio policies (JWT, OPA) + SPIRE
make deploy

# 4) (Optional) Configure Keycloak realm & clients via kcadm
make keycloak-setup

# 5) Port-forward Istio ingress for local access
make port-forward

# 6) Demo user flow (401 → 200 with JWT)
make demo-user-flow

# 7) Demo service-to-service with Token Exchange
make demo-s2s

# 8) Rotate SPIRE SVIDs
make rotate

# 9) Clean everything
make clean
```

> DNS: either use `curl -H "Host: ui.local.ztrust.test"` with port-forward to :8080, or add to `/etc/hosts`:
```
127.0.0.1 ui.local.ztrust.test
```
and browse `http://ui.local.ztrust.test:8080`.

## Layout
```
k8s/
  apps/              # Deployments + Services (ui, orders, payments)
  istio/             # Gateway/VS, JWT policies, OPA EnvoyFilter, mTLS
  spire/             # Minimal SPIRE server/agent demo
keycloak/
  setup/             # kcadm script to create realm ztrust + clients
services/
  ui/                # Node.js static UI
  orders/            # Go service (calls payments with exchanged token)
  payments/          # Go service (responds JSON)
scripts/
  *.sh               # helpers (port-forward, reset, etc.)
Makefile
README.md
```

## Notes
- Keycloak **Token Exchange** requires Keycloak **26.2+**. In that case, enable **Standard Token Exchange** on the target client (`payments`) and permit `orders` to exchange. See `keycloak/setup/TOKEN_EXCHANGE.md`.
- Access tokens (user/service) are short-lived (5m/2m in examples). Adjust to your org policy.
