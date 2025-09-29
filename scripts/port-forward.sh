#!/usr/bin/env bash
set -euo pipefail
kubectl -n istio-system port-forward svc/istio-ingressgateway 8080:80
