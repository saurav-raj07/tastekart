# TasteKart AWS infrastructure

I use Terraform to provision the AWS infrastructure required to run TasteKart:

- VPC with public and private subnets across two availability zones
- Internet gateway and a single NAT gateway for cost control
- EKS control plane, managed node group, and core EKS add-ons
- ECR repositories for the gateway and four backend services
- Versioned, encrypted, private S3 bucket for Terraform state
- Optional Amazon Linux 2023 Jenkins controller EC2 instance (`m7i-flex.large` by default) with Docker, kubectl, and Jenkins
- Optional Amazon Linux 2023 private MongoDB EC2 instance (`c7i-flex.large` by default) reachable from EKS nodes
- Jenkins Configuration as Code with an automatically generated administrator
- Automated Jenkins plugin installation from `jenkins/plugins.txt`
- Terraform installed on the Jenkins VM for pipeline-driven infrastructure changes
- EKS access entry and cluster-admin access for the Jenkins IAM role
- Shared EKS kubeconfig access for both `ec2-user` and `jenkins`

The stack provisions the AWS foundation and the application Secret. The Jenkins pipeline consumes these resources to build/push ECR images, deploy the Kubernetes manifests, and run a post-deployment health check. Prometheus and Grafana remain follow-up monitoring deliverables.

## Setup and deployment

### 1. Set up the AWS CLI profile used by Terraform

Before running Terraform, I create a local AWS CLI profile named `srmitra` and set its default region to `ap-southeast-2`. I run this command on my local computer, not on the Jenkins VM:

```bash
aws configure --profile srmitra
```

When prompted, I enter:

```text
AWS Access Key ID: <my-access-key-id>
AWS Secret Access Key: <my-secret-access-key>
Default region name: ap-southeast-2
Default output format: json
```

I activate the profile and set the region for the current terminal session:

```bash
export AWS_PROFILE=srmitra
export AWS_REGION=ap-southeast-2
export AWS_DEFAULT_REGION=ap-southeast-2
```

I verify that the CLI is using the intended AWS account and identity:

```bash
aws sts get-caller-identity
aws configure get region --profile srmitra
```

The first command must show the AWS account where I want to create TasteKart. I do not put access keys in this repository, Terraform files, Jenkinsfiles, or logs.

### 2. Configure Terraform variables

From the Terraform directory, I create the local variables file:

```bash
cd /Users/sauriyanka/Documents/codeBase/tastekart/deploy/terraform
cp terraform.tfvars.example terraform.tfvars
```

I edit `terraform.tfvars`:

```bash
nano terraform.tfvars
```

The important settings are:

```hcl
aws_region    = "ap-southeast-2"
environment   = "prod"
key_pair_name = "tastekart-admin"

jenkins_ssh_cidr = "MY_PUBLIC_IP/32"
jenkins_web_cidr = "MY_PUBLIC_IP/32"
```

I find my current public IP with:

```bash
curl -4 https://checkip.amazonaws.com
```

I replace `MY_PUBLIC_IP` with that address. I confirm that the EC2 key pair exists in the same region:

```bash
aws ec2 describe-key-pairs \
  --region ap-southeast-2 \
  --key-names tastekart-admin
```

### 3. Initialize the Terraform backend

After the first deployment, I keep the backend settings in a local `backend.hcl` file that is not committed to Git:

```hcl
bucket       = "MY_TERRAFORM_STATE_BUCKET"
key          = "tastekart/prod/terraform.tfstate"
region       = "ap-southeast-2"
encrypt      = true
use_lockfile = true
```

I replace `MY_TERRAFORM_STATE_BUCKET` with the value returned by:

```bash
terraform output -raw terraform_state_bucket
```

I initialize Terraform with that backend configuration:

```bash
terraform init -backend-config=backend.hcl
```

For a completely new AWS account where the state bucket has not been created yet, I temporarily comment out `backend "s3" {}` in `versions.tf`, run the first `terraform init`, `terraform plan`, and `terraform apply` with local state, then create `backend.hcl`, uncomment the S3 backend, and migrate the state:

```bash
terraform init -migrate-state -backend-config=backend.hcl
```

After migration, I use the S3 backend for all future Terraform operations.

### 4. Validate Terraform

```bash
terraform init
terraform plan -var-file=terraform.tfvars
terraform fmt -check
terraform validate
```

### 5. Review and apply the infrastructure

I create a saved plan so I can review exactly what Terraform will change:

```bash
terraform plan \
  -var-file=terraform.tfvars \
  -out=tastekart-prod.tfplan \
  2>&1 | tee tastekart-prod-plan.log
```

After reviewing the plan, I apply that exact plan:

```bash
terraform apply tastekart-prod.tfplan \
  2>&1 | tee tastekart-prod-apply.log
```

### 6. Configure kubectl for EKS

```bash
aws eks update-kubeconfig --region ap-southeast-2 --name tastekart-prod
kubectl config current-context
kubectl get nodes
```

### 7. Retrieve the Jenkins login details

```bash
terraform output -raw jenkins_admin_username
terraform output -raw jenkins_admin_password
terraform output -raw jenkins_url
```

### 8. Retrieve the MongoDB connection string only when needed

```bash
terraform output -raw mongodb_connection_string
```

## Important notes

- `terraform apply` creates billable AWS resources. Run `terraform plan` first and destroy the stack when it is no longer needed.
- Restrict `jenkins_ssh_cidr` and `jenkins_web_cidr`; the example values are documentation placeholders.
- MongoDB is provisioned as a single EC2 host for this deployment. It is not a production HA database.
- Jenkins administrator credentials are generated by Terraform, stored in AWS Secrets Manager, and exposed only through sensitive Terraform output.
- Replacing the Jenkins instance reruns the complete user-data bootstrap. Replacing MongoDB deletes its local EC2 data volume unless you back it up first.
