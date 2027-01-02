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
4. Calculate the application content hash and build/push images to ECR only when that tag is missing
5. Deploy to Kubernetes
6. Post-Deploy Health Check

The final health-check stage waits for the AWS LoadBalancer hostname, calls `/api/health`, prints the response, and fails the build unless the gateway reports `ok: true`, MongoDB reports healthy, and all four internal services report healthy.

Image tags are deterministic content tags. The hash covers `backend`, `frontend`, `deploy/docker`, `Dockerfile`, `docker-compose.yml`, and `scripts`. If all five matching tags already exist in ECR, Jenkins skips Docker build and push and deploys the existing images.
