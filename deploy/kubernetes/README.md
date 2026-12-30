# TasteKart Kubernetes deployment

These manifests deploy the five TasteKart containers to the `tastekart` namespace. MongoDB remains on the private MongoDB EC2 host created by Terraform; it is not deployed inside EKS.

## Application Secret

The Jenkins deployment stage automatically reads the `tastekart-prod/application` secret from AWS Secrets Manager and creates/updates the Kubernetes Secret named `tastekart-secrets`. It contains `MONGO_URL`, `JWT_SECRET`, `SERVICE_TOKEN`, `TASTEKART_ADMIN_EMAIL`, and `TASTEKART_ADMIN_PASSWORD`. These values are never committed to Git.

For a manual deployment only, create the Secret from the Terraform output and your application credentials:

```bash
kubectl create namespace tastekart --dry-run=client -o yaml | kubectl apply -f -

kubectl -n tastekart create secret generic tastekart-secrets \
  --from-literal=MONGO_URL="$(cd ../terraform && terraform output -raw mongodb_connection_string)" \
  --from-literal=JWT_SECRET='replace-with-a-long-random-secret' \
  --from-literal=SERVICE_TOKEN='replace-with-a-long-random-service-token' \
  --from-literal=TASTEKART_ADMIN_EMAIL='admin@example.com' \
  --from-literal=TASTEKART_ADMIN_PASSWORD='replace-with-a-strong-password' \
  --dry-run=client -o yaml | kubectl apply -f -
```

## Set the ECR images

The Deployment manifest contains a placeholder registry. Replace it with the registry used by your ECR repositories:

```bash
export AWS_REGION=ap-southeast-2
export AWS_ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
export ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
export IMAGE_TAG=v1

sed -i.bak "s#REPLACE_WITH_ECR_REGISTRY#${ECR_REGISTRY}#g; s#:v1#:${IMAGE_TAG}#g" deployments.yaml
```

Build and push the images from the repository root before deploying:

```bash
AWS_REGION=ap-southeast-2 IMAGE_TAG="$IMAGE_TAG" ./scripts/aws-ecr-scripts.sh
```

## Deploy and verify

```bash
kubectl apply -f namespace.yaml
kubectl apply -n tastekart -f configmap.yaml -f services.yaml -f deployments.yaml -f hpa.yaml -f pdb.yaml
kubectl -n tastekart rollout status deployment/user-service
kubectl -n tastekart rollout status deployment/catalog-service
kubectl -n tastekart rollout status deployment/order-service
kubectl -n tastekart rollout status deployment/partner-service
kubectl -n tastekart rollout status deployment/app
kubectl -n tastekart get pods,svc,hpa
```

Get the AWS LoadBalancer address and test the gateway:

```bash
kubectl -n tastekart get svc tastekart
curl http://<load-balancer-address>/api/health
```

The HPA requires metrics-server. If `kubectl get hpa -n tastekart` shows unknown metrics, install/configure metrics-server before evaluating autoscaling.
