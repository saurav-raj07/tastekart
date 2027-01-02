# Jenkins pipeline job

`tastekart-deployment-end-to-end-pipeline.sh` creates or updates one regular Jenkins Pipeline job named `tastekart-deployment-pipeline` through the Jenkins REST API. It is intentionally separate from the EC2/Jenkins user-data bootstrap.

Run it from the repository root:

```bash
export JENKINS_URL="http://<JENKINS_PUBLIC_IP>:8080"
export JENKINS_USER="sauravadmin"
export JENKINS_API_TOKEN="<YOUR_JENKINS_API_TOKEN>"

./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
```

The script configures Jenkins to clone the repository, build the `srmitra/microservice_feature_v0.2` branch, read `deploy/jenkins/Jenkinsfile`, and poll for new commits every five minutes. It creates the job if it does not exist and updates it if it already exists.

For a private repository, create a Jenkins Git credential and pass its ID:

```bash
export GIT_CREDENTIALS_ID="tastekart-git"
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
```

The application pipeline itself is in [`Jenkinsfile`](Jenkinsfile). Its stages are:

1. Checkout repository
2. Verify checkout
3. Application checks
4. Reuse the existing application image tag or create a build/date/hash tag, then build/push only missing images
5. Deploy to Kubernetes
6. Install or update monitoring
7. Post-Deploy Health Check

The final health-check stage waits for the AWS LoadBalancer hostname, calls `/api/health`, prints the response, and fails the build unless the gateway reports `ok: true`, MongoDB reports healthy, and all four internal services report healthy.

Image tags use `build-<jenkins-build>-<utc-date-time>-<content-hash>`. The hash covers `backend`, `frontend`, `deploy/docker`, `Dockerfile`, `docker-compose.yml`, and `scripts`. If application content is unchanged, Jenkins finds and reuses the latest tag for that hash. If a tag is only partially present, it skips existing repositories and builds/pushes only the missing images. Kubernetes-only changes therefore continue through deployment without duplicate image creation.

The monitoring stage runs `deploy/helm/tastekart-monitoring/install.sh`, which installs or upgrades the Prometheus/Grafana Helm release, applies the TasteKart alert rules, ServiceMonitor, application instrumentation dashboard, and infrastructure dashboard, serves Grafana through the shared ALB, waits for Grafana to respond, validates both dashboards, and prints the access URL and generated credentials automatically.

The optional `Configuration Management (Ansible)` stage runs when the `RUN_ANSIBLE` build parameter is enabled. It automatically bootstraps an Ansible virtual environment in the Jenkins workspace, so no manual Ansible installation is required. Before enabling it, place the generated Ansible inventory and the EC2 SSH private key on the Jenkins agent at the paths configured by `ANSIBLE_INVENTORY_FILE` and `ANSIBLE_PRIVATE_KEY_FILE`. The stage runs `deploy/ansible/playbooks/site.yml` after checkout and before the application image build.
