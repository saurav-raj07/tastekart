#!/usr/bin/env bash

set -euo pipefail

NAMESPACE="monitoring"
RELEASE="tastekart-monitoring"
CHART="prometheus-community/kube-prometheus-stack"

test -f deploy/monitoring/kube-prometheus-stack-values.yaml
test -f deploy/monitoring/prometheus-rules.yaml
test -f deploy/monitoring/tastekart-dashboard-configmap.yaml
test -f deploy/monitoring/tastekart-application-dashboard-configmap.yaml
test -f deploy/monitoring/tastekart-service-monitor.yaml

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo update >/dev/null

helm upgrade --install "$RELEASE" "$CHART" \
    --namespace "$NAMESPACE" \
    --create-namespace \
    --values deploy/monitoring/kube-prometheus-stack-values.yaml \
    --wait \
    --timeout 10m

kubectl wait --for=condition=Established \
    crd/prometheusrules.monitoring.coreos.com \
    --timeout=180s

kubectl apply -f deploy/monitoring/prometheus-rules.yaml
kubectl apply -f deploy/monitoring/tastekart-dashboard-configmap.yaml
kubectl apply -f deploy/monitoring/tastekart-application-dashboard-configmap.yaml
kubectl apply -f deploy/monitoring/tastekart-service-monitor.yaml

kubectl -n "$NAMESPACE" rollout status deployment/"$RELEASE"-grafana --timeout=5m
kubectl -n "$NAMESPACE" get pods
kubectl -n "$NAMESPACE" get prometheusrule tastekart-application-alerts

GRAFANA_SERVICE="${RELEASE}-grafana"
GRAFANA_HOST=""
for attempt in $(seq 1 60); do
    GRAFANA_HOST="$(kubectl -n "$NAMESPACE" get svc "$GRAFANA_SERVICE" \
        -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)"
    if [[ -n "$GRAFANA_HOST" ]]; then
        break
    fi
    echo "Waiting for the Grafana LoadBalancer address (attempt ${attempt}/60)"
    sleep 10
done

test -n "$GRAFANA_HOST"
GRAFANA_URL="http://${GRAFANA_HOST}/monitoring"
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
    echo "Waiting for Grafana DNS and HTTP health (attempt ${attempt}/60)"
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
    echo "Waiting for the Prometheus Grafana datasource (attempt ${attempt}/30)"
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
    echo "Waiting for the TasteKart Platform Health dashboard (attempt ${attempt}/60)"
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
    echo "Waiting for the TasteKart Application Monitoring dashboard (attempt ${attempt}/60)"
    sleep 5
done

test "$GRAFANA_APPLICATION_DASHBOARD_OK" = true

echo "✅ Release ${RELEASE} has been upgraded. Prometheus and Grafana are ready in namespace ${NAMESPACE}."
echo "GRAFANA_URL=${GRAFANA_URL}"
echo "GRAFANA_DASHBOARD_URL=${GRAFANA_URL}/d/tastekart-application/tastekart-application"
echo "GRAFANA_PLATFORM_HEALTH_URL=${GRAFANA_URL}/d/tastekart-platform-health/tastekart-platform-health"
echo "GRAFANA_USERNAME=admin"
echo "GRAFANA_PASSWORD=${GRAFANA_PASSWORD}"
