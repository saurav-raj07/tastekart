#!/usr/bin/env bash

set -euo pipefail

NAMESPACE="monitoring"
RELEASE="tastekart-monitoring"
CHART="prometheus-community/kube-prometheus-stack"

log_section() {
    printf '\n===== %s =====\n' "$1"
}

log_info() {
    printf '  %s\n' "$1"
}

log_success() {
    printf '✅ %s\n' "$1"
}

test -f deploy/helm/tastekart-monitoring/values.yaml
test -f deploy/helm/tastekart-monitoring/manifests/prometheus-rules.yaml
test -f deploy/helm/tastekart-monitoring/manifests/platform-dashboard.yaml
test -f deploy/helm/tastekart-monitoring/manifests/application-dashboard.yaml
test -f deploy/helm/tastekart-monitoring/manifests/service-monitor.yaml
test -f deploy/helm/tastekart-monitoring/manifests/ingress.yaml

log_section "Monitoring deployment"
log_info "Preparing the Prometheus community Helm repository"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo update >/dev/null
log_success "Helm repository is ready"

helm upgrade --install "$RELEASE" "$CHART" \
    --namespace "$NAMESPACE" \
    --create-namespace \
    --values deploy/helm/tastekart-monitoring/values.yaml \
    --wait \
    --timeout 10m >/dev/null
log_success "Release ${RELEASE} has been upgraded"

kubectl wait --for=condition=Established \
    crd/prometheusrules.monitoring.coreos.com \
    --timeout=180s >/dev/null
log_success "PrometheusRule CRD is ready"

kubectl apply -f deploy/helm/tastekart-monitoring/manifests/prometheus-rules.yaml >/dev/null
kubectl apply -f deploy/helm/tastekart-monitoring/manifests/platform-dashboard.yaml >/dev/null
kubectl apply -f deploy/helm/tastekart-monitoring/manifests/application-dashboard.yaml >/dev/null
kubectl apply -f deploy/helm/tastekart-monitoring/manifests/service-monitor.yaml >/dev/null
kubectl apply -f deploy/helm/tastekart-monitoring/manifests/ingress.yaml >/dev/null
log_success "Alert rules, Grafana dashboards, and ServiceMonitor are configured"

kubectl -n "$NAMESPACE" rollout status deployment/"$RELEASE"-grafana --timeout=5m >/dev/null
log_success "Grafana deployment is ready"
log_info "Monitoring pods:"
kubectl -n "$NAMESPACE" get pods --selector="app.kubernetes.io/instance=${RELEASE}" \
    --output=custom-columns='NAME:.metadata.name,READY:.status.containerStatuses[*].ready,STATUS:.status.phase' \
    --no-headers | sed 's/^/  /'
kubectl -n "$NAMESPACE" get prometheusrule tastekart-application-alerts >/dev/null
log_success "Prometheus alert rules are ready"

GRAFANA_SERVICE="${RELEASE}-grafana"
PUBLIC_HOST=""
for attempt in $(seq 1 60); do
    PUBLIC_HOST="$(kubectl -n "$NAMESPACE" get ingress tastekart-monitoring-public \
        -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)"
    if [[ -n "$PUBLIC_HOST" ]]; then
        break
    fi
    log_info "Waiting for the shared ALB address (attempt ${attempt}/60)"
    sleep 10
done

test -n "$PUBLIC_HOST"
GRAFANA_URL="http://${PUBLIC_HOST}/monitoring"
GRAFANA_PASSWORD="$(kubectl -n "$NAMESPACE" get secret "${GRAFANA_SERVICE}" \
    -o jsonpath='{.data.admin-password}' | base64 --decode)"
test -n "$GRAFANA_PASSWORD"

GRAFANA_HEALTH_OK=false
for attempt in $(seq 1 60); do
    if curl --fail --silent --show-error \
        --connect-timeout 5 --max-time 15 \
        "${GRAFANA_URL}/api/health" >/dev/null; then
        GRAFANA_HEALTH_OK=true
        break
    fi
    log_info "Waiting for Grafana HTTP health (attempt ${attempt}/60)"
    sleep 10
done

test "$GRAFANA_HEALTH_OK" = true

GRAFANA_DATASOURCE_OK=false
for attempt in $(seq 1 30); do
    if curl --fail --silent --show-error \
        --connect-timeout 5 --max-time 15 \
        --user "admin:${GRAFANA_PASSWORD}" \
        "${GRAFANA_URL}/api/datasources/uid/prometheus" \
        | grep -q 'Prometheus'; then
        GRAFANA_DATASOURCE_OK=true
        break
    fi
    log_info "Waiting for the Prometheus Grafana datasource (attempt ${attempt}/30)"
    sleep 5
done

test "$GRAFANA_DATASOURCE_OK" = true

GRAFANA_DASHBOARD_OK=false
for attempt in $(seq 1 60); do
    if curl --fail --silent --show-error \
        --connect-timeout 5 --max-time 15 \
        --user "admin:${GRAFANA_PASSWORD}" \
        "${GRAFANA_URL}/api/dashboards/uid/tastekart-platform-health" \
        | grep -q 'TasteKart Platform Health'; then
        GRAFANA_DASHBOARD_OK=true
        break
    fi
    log_info "Waiting for the TasteKart Platform Health dashboard (attempt ${attempt}/60)"
    sleep 5
done

test "$GRAFANA_DASHBOARD_OK" = true

GRAFANA_APPLICATION_DASHBOARD_OK=false
for attempt in $(seq 1 60); do
    if curl --fail --silent --show-error \
        --connect-timeout 5 --max-time 15 \
        --user "admin:${GRAFANA_PASSWORD}" \
        "${GRAFANA_URL}/api/dashboards/uid/tastekart-application" \
        | grep -q 'TasteKart Application Monitoring'; then
        GRAFANA_APPLICATION_DASHBOARD_OK=true
        break
    fi
    log_info "Waiting for the TasteKart Application Monitoring dashboard (attempt ${attempt}/60)"
    sleep 5
done

test "$GRAFANA_APPLICATION_DASHBOARD_OK" = true

PROMETHEUS_SERVICE="${RELEASE}-kube-prometheus"
if ! kubectl -n "$NAMESPACE" get svc "$PROMETHEUS_SERVICE" >/dev/null 2>&1; then
    log_info "Prometheus Service ${PROMETHEUS_SERVICE} was not found"
    log_info "Services currently present in ${NAMESPACE}:"
    kubectl -n "$NAMESPACE" get svc -o wide | sed 's/^/  /'
    exit 1
fi
PROMETHEUS_URL="http://${PUBLIC_HOST}/prometheus/"

# Validate Prometheus through the Kubernetes API instead of its public ALB.
# Jenkins can reach the EKS API, while the ALB may not be reachable from the
# Jenkins subnet or may still be converging its target health. This check
# verifies the actual Prometheus Service and pod without making the pipeline
# depend on external load-balancer routing.
PROMETHEUS_LOCAL_PORT=19090
PROMETHEUS_READINESS_PATH="/prometheus/-/ready"
PROMETHEUS_PORT_FORWARD_LOG="$(mktemp)"
PROMETHEUS_PORT_FORWARD_PID=""
cleanup_prometheus_port_forward() {
    if [[ -n "$PROMETHEUS_PORT_FORWARD_PID" ]]; then
        kill "$PROMETHEUS_PORT_FORWARD_PID" >/dev/null 2>&1 || true
        wait "$PROMETHEUS_PORT_FORWARD_PID" >/dev/null 2>&1 || true
    fi
    rm -f "$PROMETHEUS_PORT_FORWARD_LOG"
}
trap cleanup_prometheus_port_forward EXIT

kubectl -n "$NAMESPACE" port-forward "svc/${PROMETHEUS_SERVICE}" \
    "${PROMETHEUS_LOCAL_PORT}:9090" >"$PROMETHEUS_PORT_FORWARD_LOG" 2>&1 &
PROMETHEUS_PORT_FORWARD_PID=$!

PROMETHEUS_READY=false
for attempt in $(seq 1 60); do
    if curl --fail --silent --show-error \
        --connect-timeout 5 --max-time 15 \
        "http://127.0.0.1:${PROMETHEUS_LOCAL_PORT}${PROMETHEUS_READINESS_PATH}" >/dev/null; then
        PROMETHEUS_READY=true
        break
    fi
    log_info "Waiting for Prometheus HTTP readiness through Kubernetes (attempt ${attempt}/60)"
    sleep 10
done

if [[ "$PROMETHEUS_READY" != true ]]; then
    log_info "Prometheus port-forward output:"
    sed 's/^/  /' "$PROMETHEUS_PORT_FORWARD_LOG" || true
    exit 1
fi

cleanup_prometheus_port_forward
trap - EXIT

log_section "Monitoring access"
log_success "Prometheus and Grafana are ready in namespace ${NAMESPACE}"
printf '  Shared ALB host: %s\n' "$PUBLIC_HOST"
printf '  Grafana URL: %s\n' "$GRAFANA_URL"
printf '  Application dashboard: %s/d/tastekart-application/tastekart-application\n' "$GRAFANA_URL"
printf '  Platform health dashboard: %s/d/tastekart-platform-health/tastekart-platform-health\n' "$GRAFANA_URL"
printf '  Grafana username: admin\n'
printf '  Grafana password: %s\n' "$GRAFANA_PASSWORD"
printf '  Prometheus URL: %s\n' "$PROMETHEUS_URL"
printf '  Prometheus credentials: none configured\n'
