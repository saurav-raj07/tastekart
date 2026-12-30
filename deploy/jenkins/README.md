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

The application pipeline itself is in [`Jenkinsfile`](Jenkinsfile). Add Docker, ECR, Kubernetes, and post-deployment stages there as the capstone implementation progresses.
