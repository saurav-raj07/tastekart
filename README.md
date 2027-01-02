# TasteKart

TasteKart is a food-delivery web application with a customer storefront, partner workspace, admin view, and FastAPI microservice backend. It runs locally with Docker Compose or as an automated AWS deployment using Terraform, Jenkins, Amazon ECR, Amazon EKS, and a private MongoDB EC2 instance.

## Architecture

~~~text
Browser
   |
   v
One internet-facing AWS Application Load Balancer
   |
   v
Ingress paths: /, /monitoring/, /prometheus/
   |
   v
EKS ClusterIP Services
   |
   +-- app / API gateway        :3001
   +-- user-service             :3002
   +-- catalog-service          :3005
   +-- order-service            :3003
   +-- partner-service          :3004
                                  |
                                  v
                         Private MongoDB EC2 :27017
~~~

Jenkins checks out the configured Git branch, validates the code, builds five images, pushes immutable tags to ECR, deploys the TasteKart Helm chart, waits for rollouts, and tests the public /api/health endpoint.

## Features

- Customer registration, login, profile, addresses, cart, checkout, and orders
- Restaurant and menu browsing
- Simulated UPI payment confirmation
- Partner registration, restaurant onboarding, menu management, and order status updates
- Admin restaurant overview
- Shared authentication and MongoDB persistence across the services

## Repository layout

~~~text
backend/                    FastAPI gateway, services, database, shared code
frontend/                   Customer, partner, and admin pages
deploy/docker/              Service-specific Dockerfiles
deploy/jenkins/             Jenkinsfile and Pipeline creation script
deploy/helm/                 TasteKart application and monitoring deployment configuration
  tastekart-application/     TasteKart application Helm chart
  tastekart-monitoring/      Prometheus/Grafana values, installer, and manifests
deploy/terraform/           AWS infrastructure and EC2 user-data
backups/                    MongoDB archive backups, when present
evidence/                   Deployment evidence and screenshots
~~~

## Prerequisites

Install Git, Docker Desktop with Docker Compose v2, AWS CLI v2, Terraform >= 1.6, kubectl, and an EC2 key pair in ap-southeast-2.

~~~bash
git clone https://github.com/saurav-raj07/tastekart.git
cd tastekart
git checkout srmitra/microservice_feature_v0.2
~~~

## Run locally

~~~bash
docker compose up --build -d
docker compose ps
curl http://localhost:3001/api/health
~~~

Open http://localhost:3001/ for the customer application. Customer login is /login, partner workspace is /partner, admin workspace is /admin, and the health endpoint is /api/health.

Expected health output:

~~~json
{"ok":true,"services":{"user-service":true,"catalog-service":true,"order-service":true,"partner-service":true},"database":"mongodb"}
~~~

~~~bash
docker compose down
~~~

Use docker compose down -v only when you intentionally want to delete local MongoDB data.

## Provision AWS

See the complete infrastructure runbook in deploy/terraform/README.md.

~~~bash
aws configure --profile srmitra
export AWS_PROFILE=srmitra
export AWS_REGION=ap-southeast-2
export AWS_DEFAULT_REGION=ap-southeast-2
aws sts get-caller-identity

cd deploy/terraform
cp terraform.tfvars.example terraform.tfvars
curl -4 https://checkip.amazonaws.com
~~~

Set the current public IP and key pair in terraform.tfvars:

~~~hcl
aws_region  = "ap-southeast-2"
environment = "prod"
jenkins_ssh_cidr = "<CURRENT_PUBLIC_IP>/32"
jenkins_web_cidr = "<CURRENT_PUBLIC_IP>/32"
key_pair_name = "tastekart-admin"
eks_node_instance_types = ["c7i-flex.large"]
eks_node_desired_size = 2
eks_node_min_size = 2
eks_node_max_size = 4
~~~

~~~bash
terraform init
terraform fmt -check
terraform validate
terraform plan -var-file=terraform.tfvars -out=tastekart-prod.tfplan
terraform apply tastekart-prod.tfplan
~~~

The stack creates the VPC, EKS cluster tastekart-prod, managed EKS nodes, Jenkins on Amazon Linux 2023 m7i-flex.large, MongoDB on private Amazon Linux 2023 c7i-flex.large, ECR repositories, Secrets Manager configuration, IAM/security groups, and the IAM role required by the AWS Load Balancer Controller.

Terraform evidence:

![Terraform initialization output](evidence/terraform/tf_init_output.png)

![Terraform plan output](evidence/terraform/tf_plan_output.png)

![Terraform apply output](evidence/terraform/tf_apply_output.png)

Useful outputs:

~~~bash
terraform output -raw jenkins_url
terraform output -raw jenkins_public_ip
terraform output -raw jenkins_admin_username
terraform output -raw jenkins_admin_password
terraform output -raw mongodb_private_ip
terraform output -raw tastekart_application_secret_arn
~~~

Do not commit terraform.tfvars, backend.hcl, PEM files, Terraform state, plans, or logs.

## Access Jenkins

~~~bash
ssh -i tastekart-admin.pem ec2-user@<JENKINS_PUBLIC_IP>
~~~

Open http://<JENKINS_PUBLIC_IP>:8080. Jenkins is provisioned by Terraform user-data with Java, Jenkins, Git, Docker, Docker Compose, AWS CLI, Terraform, Ansible, kubectl, Helm, Node.js, and npm. Both ec2-user and jenkins can use /etc/kubernetes/tastekart-kubeconfig.

## Create the Jenkins Pipeline

This project uses one regular Pipeline job, not a Multibranch Pipeline and not a seed job.

~~~bash
chmod +x deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
~~~

The script creates or updates job tastekart-deployment-pipeline using repository https://github.com/saurav-raj07/tastekart.git, branch srmitra/microservice_feature_v0.2, and Jenkinsfile deploy/jenkins/Jenkinsfile.

If Terraform outputs are unavailable locally:

~~~bash
export JENKINS_URL="http://<JENKINS_PUBLIC_IP>:8080"
export JENKINS_USER="sauravadmin"
export JENKINS_API_TOKEN="<JENKINS_API_TOKEN>"
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
~~~

## Pipeline stages

1. Checkout repository.
2. Verify the expected application and deployment files.
3. Compile Python, check frontend JavaScript syntax, and validate Docker Compose.
4. Optionally run Ansible configuration management when `RUN_ANSIBLE` is enabled and a prepared inventory/key are supplied.
5. Calculate a content hash for the application build inputs. Reuse the existing ECR tag when application code is unchanged; otherwise create a tag containing the Jenkins build number, UTC creation time, and content hash, then build/push only missing images.
6. Read tastekart-prod/application from Secrets Manager, create tastekart-secrets, deploy the TasteKart Helm chart, and wait for all five deployments.
7. During the Deploy to Kubernetes stage, install the AWS Load Balancer Controller only if it is not already present, apply the shared ALB Ingress resources, run the Post-Deploy Health Check, and verify all four services plus MongoDB report healthy.

Image tags use the format `build-<jenkins-build>-<utc-date-time>-<content-hash>`, for example `build-12-20270102-143015-8ade6b536d01abcd`. Rebuilding the same application content reuses the existing ECR images and skips Docker build and push, so README, Terraform, or Kubernetes-only changes do not create duplicate images.

Jenkins evidence:

![Jenkins Pipeline creation](evidence/jenkins/Pipeline-created-in-jenkins.png)

![Jenkins Pipeline Stage View](evidence/jenkins/pipeline-created-stage-view.png)

An observed successful deployment completed with these results:

~~~text
Built and pushed 5 TasteKart image(s) with tag build-12-20270102-143015-8ade6b536d01abcd
deployment "user-service" successfully rolled out
deployment "catalog-service" successfully rolled out
deployment "order-service" successfully rolled out
deployment "partner-service" successfully rolled out
deployment "app" successfully rolled out
~~~

Pipeline and infrastructure evidence is available in:

- [Jenkins Pipeline Stage View](evidence/jenkins/pipeline-created-stage-view.png)
- [Jenkins Pipeline creation](evidence/jenkins/Pipeline-created-in-jenkins.png)
- [Terraform initialization](evidence/terraform/tf_init_output.png)
- [Terraform plan](evidence/terraform/tf_plan_output.png)
- [Terraform apply](evidence/terraform/tf_apply_output.png)

## Access EKS

From the Jenkins VM:

~~~bash
export KUBECONFIG=/etc/kubernetes/tastekart-kubeconfig
kubectl config current-context
kubectl get nodes
kubectl -n tastekart get pods
~~~

From a local computer:

~~~bash
aws eks update-kubeconfig --region ap-southeast-2 --name tastekart-prod --kubeconfig ~/.kube/tastekart-prod
export KUBECONFIG=~/.kube/tastekart-prod
kubectl config current-context
kubectl get nodes
~~~

## Access the deployed application

~~~bash
export ALB_HOST=$(kubectl -n tastekart get ingress tastekart-public -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "$ALB_HOST"
curl -f "http://${ALB_HOST}/api/health"
~~~

Open http://<ALB_HOST>/ in a browser. Customer login is http://<ALB_HOST>/login and admin login is http://<ALB_HOST>/admin. Use TASTEKART_ADMIN_EMAIL and TASTEKART_ADMIN_PASSWORD from the Secrets Manager secret on /admin. Create a customer account through /login.

~~~bash
aws secretsmanager get-secret-value --region ap-southeast-2 --secret-id tastekart-prod/application --query SecretString --output text | jq
~~~

## Monitoring with Prometheus and Grafana

Monitoring is installed automatically by the Jenkins Pipeline after the Kubernetes deployment. The pipeline installs or upgrades the `kube-prometheus-stack` Helm release, applies TasteKart alert rules, and loads the TasteKart Grafana dashboard.

The monitoring stack includes Prometheus, Grafana, Alertmanager, kube-state-metrics, node-exporter, Kubernetes dashboards, application metrics, and alerts for unavailable deployments, pod restarts, no ready TasteKart pods, and high CPU usage. All five FastAPI applications expose Prometheus metrics at `/metrics`; the pipeline creates a `ServiceMonitor` that scrapes those endpoints automatically.

The monitoring stage uses the AWS Load Balancer Controller and shares one internet-facing ALB with the application. It uses the configuration under `deploy/helm/tastekart-monitoring`, serves Grafana under the `/monitoring/` path, waits for the endpoint to become reachable, verifies that both dashboards are provisioned, and prints the dashboard URL and generated credentials in the successful Jenkins console output. Grafana opens the detailed `TasteKart Application Monitoring` dashboard automatically after login. No manual Helm installation, `kubectl` verification, dashboard import, or port-forward is required.

Open the `TasteKart Application Monitoring` dashboard from the `GRAFANA_DASHBOARD_URL` printed by Jenkins. Its top filters select cluster, namespace, deployment, service, and pod. It shows request rate, successful and failed response percentages, p95 latency, request rate by service, HTTP status distribution, latency by service, CPU, memory, and container restarts.

The infrastructure dashboard is named `TasteKart Platform Health`. Its filters select cluster, namespace, deployment, pod, and node. It shows ready pods, available replicas, desired versus available deployment replicas, CPU and memory by pod, container restarts, pod lifecycle phases, HPA current versus desired replicas, unavailable replicas, ready nodes, total nodes, pending or failed pods, Prometheus targets down, node CPU and memory utilization, pod network receive/transmit rates, CPU and memory requests versus usage, Kubernetes API request rate and p95 latency, deployment replica mismatch, pod readiness by deployment, and a pod inventory table showing each pod and its node. Jenkins prints its URL as `GRAFANA_PLATFORM_HEALTH_URL`.

Prometheus is exposed through the same ALB under `/prometheus/` on its default internal HTTP port `9090`. Jenkins prints the URL and confirms that no Prometheus username or password is configured. During the pipeline, Prometheus readiness is checked through a temporary Kubernetes port-forward from Jenkins, while the ALB provides the browser route. Prometheus should be protected with an authenticated reverse proxy or restricted security group before using this setup beyond a demonstration environment.

The application, Grafana, and Prometheus share one internet-facing ALB:

~~~text
Application: http://<ALB_HOST>/
Grafana:     http://<ALB_HOST>/monitoring/
Prometheus:  http://<ALB_HOST>/prometheus/
~~~

## MongoDB

MongoDB is private and runs in the tastekart-mongo Docker container on the MongoDB EC2 instance.

~~~bash
nc -zvw 5 <MONGODB_PRIVATE_IP> 27017
kubectl -n tastekart run mongo-network-check --rm -i --restart=Never --image=busybox:1.36 -- sh -c 'nc -zvw 5 <MONGODB_PRIVATE_IP> 27017'
~~~

Connect through Jenkins:

~~~bash
ssh -i tastekart-admin.pem -o IdentitiesOnly=yes -o ProxyCommand="ssh -i tastekart-admin.pem -o IdentitiesOnly=yes -W %h:%p ec2-user@<JENKINS_PUBLIC_IP>" ec2-user@<MONGODB_PRIVATE_IP>
~~~

On the MongoDB host:

~~~bash
sudo docker ps --filter name=tastekart-mongo
sudo ss -lntp | grep 27017
sudo docker exec tastekart-mongo mongosh --quiet --eval 'db.adminCommand({ ping: 1 })'
~~~

## Restore a MongoDB archive

If backups/tastekart-20260912-152216.archive.gz is present, upload it through Jenkins:

~~~bash
scp -i tastekart-admin.pem -o ProxyCommand="ssh -i tastekart-admin.pem -o IdentitiesOnly=yes -W %h:%p ec2-user@<JENKINS_PUBLIC_IP>" backups/tastekart-20260912-152216.archive.gz ec2-user@<MONGODB_PRIVATE_IP>:/tmp/
~~~

On MongoDB:

~~~bash
sudo docker cp /tmp/tastekart-20260912-152216.archive.gz tastekart-mongo:/tmp/tastekart-backup.archive.gz
export KUBECONFIG=/etc/kubernetes/tastekart-kubeconfig
MONGO_URL=$(kubectl -n tastekart get secret tastekart-secrets -o jsonpath='{.data.MONGO_URL}' | base64 --decode)
sudo docker exec tastekart-mongo mongodump --uri="$MONGO_URL" --archive=/tmp/tastekart-before-restore.archive
sudo docker exec tastekart-mongo mongorestore --uri="$MONGO_URL" --gzip --archive=/tmp/tastekart-backup.archive.gz --nsInclude='tastekart.*'
~~~

Do not use --drop unless the intention is to replace the production database completely.

The restored archive produced the following result:

~~~text
finished restoring tastekart.menu_items (70 documents, 0 failures)
finished restoring tastekart.restaurants (5 documents, 0 failures)
finished restoring tastekart.orders (23 documents, 0 failures)
finished restoring tastekart.partners (5 documents, 0 failures)
finished restoring tastekart.users (2 documents, 0 failures)
133 document(s) restored successfully. 1 document(s) failed to restore.
~~~

The single failed document was the existing `admin@tastekart.local` record rejected by the unique email index. The restore was run without `--drop`, so existing production data and the current admin account were preserved.

## Troubleshooting

~~~bash
kubectl -n tastekart get pods -o wide
kubectl -n tastekart get deployments
kubectl -n tastekart get svc
kubectl -n tastekart get events --sort-by=.lastTimestamp
kubectl -n tastekart describe pod <POD_NAME>
kubectl -n tastekart logs <POD_NAME> --previous
kubectl -n tastekart describe svc tastekart
~~~

Private health test:

~~~bash
kubectl -n tastekart port-forward svc/tastekart 8081:80
~~~

In another terminal:

~~~bash
curl http://127.0.0.1:8081/api/health
~~~

Port 8080 is normally occupied by Jenkins, so use 8081 or another free local port.

## Development checks

~~~bash
python3 -m compileall -q backend
for file in $(rg --files frontend/scripts -g '*.js'); do node --check "$file" || exit 1; done
docker compose config --quiet
git diff --check
~~~

## Operational notes

- The UPI payment flow is simulated.
- Authentication tokens are stored in browser localStorage.
- MongoDB is a single EC2 instance and is not configured as a high-availability replica set.
- Jenkins, EKS, ECR, NAT Gateway, Load Balancer, EC2, S3, and Secrets Manager resources incur AWS charges.
- Rotate credentials if they appear in a terminal, screenshot, log, or chat.

~~~bash
cd deploy/terraform
terraform destroy -var-file=terraform.tfvars
~~~
