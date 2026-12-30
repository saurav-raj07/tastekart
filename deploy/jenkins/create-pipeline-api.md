# Create the Jenkins Pipeline through the API

`tastekart-deployment-end-to-end-pipeline.sh` creates or updates a regular Jenkins Pipeline job using the Jenkins REST API. It does not create a seed job, does not use Multibranch Pipeline, and does not modify Jenkins EC2 user-data.

The job reads `deploy/jenkins/Jenkinsfile` from the configured Git repository and polls the configured branch every five minutes.

## Run it

From the repository root, make the script executable:

```bash
chmod +x deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
```

The script automatically reads the Jenkins URL, administrator username, and generated administrator password from the Terraform state in `deploy/terraform`. Make sure Terraform is installed, AWS credentials are available, and the state backend is configured.

You can verify the values manually:

```bash
cd deploy/terraform
terraform output -raw jenkins_url
terraform output -raw jenkins_admin_username
```

Run from the repository root without exporting credentials:

```bash
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
```

The script uses the Terraform-generated administrator password for this API request without printing it. Alternatively, you can provide a Jenkins API token explicitly:

```bash
export JENKINS_URL="http://<JENKINS_PUBLIC_IP>:8080"
export JENKINS_USER="sauravadmin"
export JENKINS_API_TOKEN="<YOUR_JENKINS_API_TOKEN>"
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
```

The default values target this repository and branch:

```text
Repository: https://github.com/saurav-raj07/tastekart.git
Branch: srmitra/microservice_feature_v0.2
Job: tastekart-deployment-pipeline
Jenkinsfile: deploy/jenkins/Jenkinsfile
```

You can override them without editing the script:

```bash
export GIT_BRANCH="srmitra/microservice_feature_v0.2"
export JOB_NAME="tastekart-deployment-pipeline"
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
```

For a private Git repository, create a Jenkins Git credential first and pass its ID:

```bash
export GIT_CREDENTIALS_ID="tastekart-git"
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
```

Jenkins administrator authentication is always required to create/update the job. An existing API token cannot be retrieved in plaintext from Jenkins; use the Terraform-generated administrator password automatically or supply an API token. A Git credential is required only when the repository is private.
