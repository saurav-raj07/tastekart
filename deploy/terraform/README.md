# TasteKart Terraform runbook

This directory provisions the AWS infrastructure used by TasteKart.

## Resources

| Resource | Configuration |
| --- | --- |
| Region | ap-southeast-2 |
| VPC | 10.20.0.0/16 |
| EKS cluster | tastekart-prod |
| Jenkins | Amazon Linux 2023, m7i-flex.large |
| MongoDB | Amazon Linux 2023, private c7i-flex.large |
| EKS nodes | c7i-flex.large by default |
| State | Encrypted, versioned S3 bucket |
| ALB controller | IAM role for the AWS Load Balancer Controller |

MongoDB is private. EKS nodes and Jenkins can reach it; it is not exposed to the public internet. The Jenkins pipeline installs the AWS Load Balancer Controller and creates one shared ALB for the application, Grafana, and Prometheus.

After applying Terraform, the Deploy to Kubernetes stage installs the controller with Helm only during the first deployment when it is absent. The application and monitoring Ingress resources use the shared group name `tastekart-public`, so the controller provisions one ALB with these routes:

~~~text
/             -> TasteKart application
/monitoring/  -> Grafana
/prometheus/  -> Prometheus
~~~

## Configure AWS

~~~bash
aws configure --profile srmitra
export AWS_PROFILE=srmitra
export AWS_REGION=ap-southeast-2
export AWS_DEFAULT_REGION=ap-southeast-2
aws sts get-caller-identity
~~~

Confirm the EC2 key pair:

~~~bash
aws ec2 describe-key-pairs --region ap-southeast-2 --key-names tastekart-admin
chmod 400 tastekart-admin.pem
~~~

## Configure variables

~~~bash
cp terraform.tfvars.example terraform.tfvars
curl -4 https://checkip.amazonaws.com
~~~

Set the current public IP in terraform.tfvars:

~~~hcl
aws_region = "ap-southeast-2"
environment = "prod"
jenkins_ssh_cidr = "<CURRENT_PUBLIC_IP>/32"
jenkins_web_cidr = "<CURRENT_PUBLIC_IP>/32"
key_pair_name = "tastekart-admin"
eks_node_instance_types = ["c7i-flex.large"]
eks_node_desired_size = 2
eks_node_min_size = 2
eks_node_max_size = 4
~~~

Your Wi-Fi public IP can change after a reboot or network change. Update both CIDRs and re-apply Terraform when that happens. A static VPN or office IP is better for long-lived access.

## First deployment

The state bucket is created by this stack. For a new account, use local state for the first apply:

~~~bash
terraform init -backend=false
terraform fmt -check
terraform validate
terraform plan -var-file=terraform.tfvars -out=tastekart-prod.tfplan
terraform apply tastekart-prod.tfplan
~~~

Evidence from the infrastructure deployment:

![Terraform initialization output](../../evidence/terraform/tf_init_output.png)

![Terraform plan output](../../evidence/terraform/tf_plan_output.png)

![Terraform apply output](../../evidence/terraform/tf_apply_output.png)

Retrieve the state bucket name:

~~~bash
terraform output -raw terraform_state_bucket
~~~

Create an ignored backend.hcl:

~~~hcl
bucket = "<TERRAFORM_STATE_BUCKET>"
key = "tastekart/prod/terraform.tfstate"
region = "ap-southeast-2"
encrypt = true
use_lockfile = true
~~~

Migrate local state to S3:

~~~bash
terraform init -migrate-state -backend-config=backend.hcl
~~~

Future runs:

~~~bash
terraform init -backend-config=backend.hcl
terraform validate
terraform plan -var-file=terraform.tfvars -out=tastekart-prod.tfplan
terraform apply tastekart-prod.tfplan
~~~

## Outputs

~~~bash
terraform output -raw jenkins_url
terraform output -raw jenkins_public_ip
terraform output -raw jenkins_admin_username
terraform output -raw jenkins_admin_password
terraform output -raw mongodb_private_ip
terraform output -raw tastekart_application_secret_arn
terraform output -raw configure_kubectl
~~~

The application configuration is stored in Secrets Manager as tastekart-prod/application. It contains MONGO_URL, JWT_SECRET, SERVICE_TOKEN, TASTEKART_ADMIN_EMAIL, and TASTEKART_ADMIN_PASSWORD.

## Jenkins access

~~~bash
ssh -i tastekart-admin.pem ec2-user@<JENKINS_PUBLIC_IP>
~~~

The Jenkins user-data installs Java, Jenkins, Git, Docker, Docker Compose, AWS CLI, Terraform, kubectl, Helm, Node.js, and npm. It creates /etc/kubernetes/tastekart-kubeconfig for ec2-user and jenkins.

The Jenkins Pipeline evidence is available here:

![Jenkins Pipeline Stage View](../../evidence/jenkins/pipeline-created-stage-view.png)

## MongoDB access

MongoDB is private. Use Jenkins as a bastion:

~~~bash
ssh -i tastekart-admin.pem -o IdentitiesOnly=yes -o ProxyCommand="ssh -i tastekart-admin.pem -o IdentitiesOnly=yes -W %h:%p ec2-user@<JENKINS_PUBLIC_IP>" ec2-user@<MONGODB_PRIVATE_IP>
~~~

On the MongoDB host:

~~~bash
sudo docker ps --filter name=tastekart-mongo
sudo ss -lntp | grep 27017
sudo docker exec tastekart-mongo mongosh --quiet --eval 'db.adminCommand({ ping: 1 })'
~~~

## Destroy

Back up MongoDB first. Then review and destroy:

~~~bash
terraform plan -destroy -var-file=terraform.tfvars
terraform destroy -var-file=terraform.tfvars
~~~
