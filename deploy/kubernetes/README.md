# TasteKart Kubernetes deployment

These plain Kubernetes manifests deploy the gateway and four internal services into the tastekart namespace. The Jenkins Pipeline is the normal deployment path. MongoDB runs on the private MongoDB EC2 instance created by Terraform.

## Resources

- namespace.yaml creates the tastekart namespace
- configmap.yaml contains non-secret configuration
- services.yaml creates five ClusterIP Services
- app-ingress.yaml routes public application traffic through the shared AWS ALB
- deployments.yaml creates the gateway and four microservices
- hpa.yaml creates the gateway autoscaler
- pdb.yaml creates the gateway disruption budget

The AWS Load Balancer Controller creates one internet-facing ALB from the Ingress resources. The application Ingress uses the group name `tastekart-public`; the monitoring Ingress in `deploy/monitoring/monitoring-ingress.yaml` uses the same group, so both Ingress resources share the same ALB.

## Configure kubectl

Local computer:

~~~bash
aws eks update-kubeconfig --region ap-southeast-2 --name tastekart-prod --kubeconfig ~/.kube/tastekart-prod
export KUBECONFIG=~/.kube/tastekart-prod
kubectl get nodes
~~~

Jenkins VM:

~~~bash
export KUBECONFIG=/etc/kubernetes/tastekart-kubeconfig
kubectl get nodes
~~~

## Preferred deployment

From the repository root:

~~~bash
chmod +x deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
~~~

Then open the Jenkins job tastekart-deployment-pipeline and select Build Now.

## Manual deployment

The Pipeline normally creates tastekart-secrets from AWS Secrets Manager. For a manual run, retrieve the values:

~~~bash
export AWS_REGION=ap-southeast-2
export SECRET_JSON=$(aws secretsmanager get-secret-value --region "$AWS_REGION" --secret-id tastekart-prod/application --query SecretString --output text)
secret_value() { python3 -c 'import json, sys; print(json.load(sys.stdin)[sys.argv[1]])' "$1" <<< "$SECRET_JSON"; }
MONGO_URL=$(secret_value MONGO_URL)
JWT_SECRET=$(secret_value JWT_SECRET)
SERVICE_TOKEN=$(secret_value SERVICE_TOKEN)
TASTEKART_ADMIN_EMAIL=$(secret_value TASTEKART_ADMIN_EMAIL)
TASTEKART_ADMIN_PASSWORD=$(secret_value TASTEKART_ADMIN_PASSWORD)
~~~

Create the namespace and secret:

~~~bash
kubectl apply -f namespace.yaml
kubectl -n tastekart create secret generic tastekart-secrets --from-literal=MONGO_URL="$MONGO_URL" --from-literal=JWT_SECRET="$JWT_SECRET" --from-literal=SERVICE_TOKEN="$SERVICE_TOKEN" --from-literal=TASTEKART_ADMIN_EMAIL="$TASTEKART_ADMIN_EMAIL" --from-literal=TASTEKART_ADMIN_PASSWORD="$TASTEKART_ADMIN_PASSWORD" --dry-run=client -o yaml | kubectl apply -f -
~~~

Build and push images from the repository root:

~~~bash
export AWS_REGION=ap-southeast-2
export IMAGE_TAG=v1
./scripts/aws-ecr-scripts.sh
~~~

Set the registry and image tag in deployments.yaml:

~~~bash
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export ECR_REGISTRY=${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com
sed -i.bak "s#REPLACE_WITH_ECR_REGISTRY#${ECR_REGISTRY}#g; s#:v1#:${IMAGE_TAG}#g" deployments.yaml
~~~

Apply the manifests:

~~~bash
kubectl apply -f namespace.yaml
kubectl apply -n tastekart -f configmap.yaml
kubectl apply -n tastekart -f services.yaml
kubectl apply -n tastekart -f deployments.yaml
kubectl apply -n tastekart -f hpa.yaml
kubectl apply -n tastekart -f pdb.yaml
~~~

Wait for all deployments:

~~~bash
for deployment in user-service catalog-service order-service partner-service app; do kubectl -n tastekart rollout status deployment/$deployment --timeout=5m; done
~~~

## Verify

~~~bash
kubectl -n tastekart get pods -o wide
kubectl -n tastekart get deployments
kubectl -n tastekart get svc
kubectl -n tastekart get hpa
export ALB_HOST=$(kubectl -n tastekart get ingress tastekart-public -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
curl -f http://${ALB_HOST}/api/health
~~~

Expected health output:

~~~json
{"ok":true,"services":{"user-service":true,"catalog-service":true,"order-service":true,"partner-service":true},"database":"mongodb"}
~~~

Observed response from the deployed application:

~~~text
{"ok": true, "services": {"user-service": true, "catalog-service": true, "order-service": true, "partner-service": true}, "database": "mongodb"}
~~~

The final application is accessed through the shared ALB:

~~~text
http://<ALB_HOST>/
http://<ALB_HOST>/monitoring/
http://<ALB_HOST>/prometheus/
~~~

If the ALB hostname is pending:

~~~bash
kubectl -n tastekart describe ingress tastekart-public
kubectl -n tastekart get events --sort-by=.lastTimestamp
~~~

## Private health test

~~~bash
kubectl -n tastekart port-forward svc/tastekart 8081:80
~~~

In another terminal:

~~~bash
curl http://127.0.0.1:8081/api/health
~~~

Port 8080 is normally occupied by Jenkins, so use 8081 or another free local port.

## Inspect workloads

~~~bash
kubectl -n tastekart describe pod <POD_NAME>
kubectl -n tastekart logs <POD_NAME>
kubectl -n tastekart logs <POD_NAME> --previous
~~~

Test MongoDB from inside the cluster:

~~~bash
kubectl -n tastekart run mongo-network-check --rm -i --restart=Never --image=busybox:1.36 -- sh -c 'nc -zvw 5 <MONGODB_PRIVATE_IP> 27017'
~~~
