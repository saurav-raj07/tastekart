# TasteKart AWS infrastructure

This Terraform stack provisions the AWS foundation required by the capstone:

- VPC with public and private subnets across two availability zones
- Internet gateway and a single NAT gateway for cost control
- EKS control plane, managed node group, and core EKS add-ons
- ECR repositories for the gateway and four backend services
- Versioned, encrypted, private S3 bucket for Terraform state
- Optional Amazon Linux 2023 Jenkins controller EC2 instance (`m7i-flex.large` by default) with Docker, kubectl, and Jenkins
- Optional Amazon Linux 2023 private MongoDB EC2 instance (`c7i-flex.large` by default) reachable from EKS nodes

The stack does not deploy TasteKart to Kubernetes yet. The Jenkins pipeline, Kubernetes manifests, Prometheus, and Grafana should consume these outputs in the next delivery stage.

## Usage

1. Configure AWS credentials and choose the target account/region.
2. Copy `terraform.tfvars.example` to `terraform.tfvars` and restrict the Jenkins CIDRs.
3. The backend bucket is created by the stack, so initialize once with local state:

```bash
cd deploy/terraform
terraform init -backend=false
terraform plan -var-file=terraform.tfvars.example
terraform apply -var-file=terraform.tfvars.example
```

4. Copy the `terraform_state_bucket` output into `backend.hcl`, then migrate state into S3:

```bash
terraform init -migrate-state -backend-config=backend.hcl
```

5. Configure kubectl using the output command:

```bash
aws eks update-kubeconfig --region ap-southeast-2 --name tastekart-dev
```

6. Retrieve the MongoDB connection string only when needed:

```bash
terraform output -raw mongodb_connection_string
```

## Important notes

- `terraform apply` creates billable AWS resources. Run `terraform plan` first and destroy the stack when it is no longer needed.
- Restrict `jenkins_ssh_cidr` and `jenkins_web_cidr`; the example values are documentation placeholders.
- MongoDB is provisioned as a single EC2 host for this capstone. It is not a production HA database.
- The initial state migration is deliberately documented because Terraform cannot create the S3 backend bucket before reading that backend.
