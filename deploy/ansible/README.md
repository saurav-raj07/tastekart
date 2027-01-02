# Ansible configuration management

Ansible configures the EC2 hosts created by Terraform. Terraform remains responsible for AWS resources and initial EC2 bootstrap; Ansible provides repeatable post-provision configuration and validation.

## What Ansible manages

- Common Amazon Linux packages and Docker service state
- Docker group membership for `ec2-user` and `jenkins`
- Jenkins runtime dependencies, `kubectl`, Helm, and Jenkins service state
- MongoDB Docker volume, container state, and database ping validation

The playbook does not create AWS infrastructure and does not deploy the application to EKS. The Jenkins Pipeline and Helm charts remain responsible for application deployment and monitoring.

## Prerequisites

Ensure the EC2 SSH key is available locally:

~~~bash
chmod 400 /path/to/tastekart-admin.pem
cd deploy/ansible
~~~

The MongoDB host is private, so local execution connects through Jenkins as the SSH bastion.

## Generate inventory from Terraform

Run this after Terraform has created Jenkins and MongoDB:

~~~bash
./scripts/inventory-from-terraform.sh \
  ../terraform \
  /absolute/path/to/tastekart-admin.pem
~~~

The generated `inventory/hosts.yml` is ignored and contains host addresses and the local key path. Never commit it if it contains environment-specific details.

## Validate and apply

~~~bash
ansible-playbook -i inventory/hosts.yml playbooks/site.yml --syntax-check
ansible-playbook -i inventory/hosts.yml playbooks/site.yml --check --diff
ansible-playbook -i inventory/hosts.yml playbooks/site.yml
~~~

Use `--limit jenkins` or `--limit mongodb` when applying one host group. A new SSH session may be required after Docker group membership changes.

## Jenkins integration

The generated inventory and playbook can be run from the Jenkins controller after Terraform completes. The application Jenkinsfile includes an optional `Configuration Management (Ansible)` stage and automatically creates an Ansible virtual environment in the workspace. Store the EC2 private key as a protected Jenkins file/SSH credential and materialize it only for that stage; do not commit the key or inventory. Enable the `RUN_ANSIBLE` build parameter and set the two path parameters to the prepared inventory and key on the Jenkins agent.
