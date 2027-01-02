# Kubernetes deployment configuration

All Kubernetes deployment configuration is organized under this directory:

```text
helm/
├── tastekart-application/     Application Helm chart
└── tastekart-monitoring/      Prometheus/Grafana deployment configuration
    ├── values.yaml            kube-prometheus-stack values
    ├── install.sh             Monitoring install and verification script
    └── manifests/             TasteKart rules, dashboards, ServiceMonitor, and ALB Ingress
```

The Jenkins Pipeline deploys the application with `helm upgrade --install` from `tastekart-application/`, then runs `tastekart-monitoring/install.sh` for the monitoring stack and its related Kubernetes resources.
