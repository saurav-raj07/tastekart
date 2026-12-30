variable "aws_region" {
  description = "AWS region in which TasteKart is deployed."
  type        = string
  default     = "ap-southeast-2"
}

variable "project_name" {
  description = "Short name used in AWS resource names and tags."
  type        = string
  default     = "tastekart"
}

variable "environment" {
  description = "Deployment environment name."
  type        = string
  default     = "prod"
}

variable "vpc_cidr" {
  description = "CIDR range for the application VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "availability_zones" {
  description = "Two or more AZs used for the EKS and application subnets."
  type        = list(string)
  default     = []
}

variable "public_subnet_cidrs" {
  description = "CIDRs for public subnets, one per availability zone."
  type        = list(string)
  default     = ["10.20.0.0/20", "10.20.16.0/20"]
}

variable "private_subnet_cidrs" {
  description = "CIDRs for private subnets, one per availability zone."
  type        = list(string)
  default     = ["10.20.32.0/20", "10.20.48.0/20"]
}

variable "eks_version" {
  description = "Kubernetes version for the EKS control plane and managed node group."
  type        = string
  default     = "1.36"
}

variable "eks_node_instance_types" {
  description = "EC2 instance types for the EKS managed node group."
  type        = list(string)
  default     = ["t3.medium"]
}

variable "eks_node_desired_size" {
  type    = number
  default = 2
}

variable "eks_node_min_size" {
  type    = number
  default = 2
}

variable "eks_node_max_size" {
  type    = number
  default = 4
}

variable "jenkins_instance_type" {
  description = "Instance type for the Jenkins controller."
  type        = string
  default     = "m7i-flex.large"
}

variable "jenkins_admin_username" {
  description = "Initial Jenkins administrator username created by JCasC."
  type        = string
  default     = "sauravadmin"
}

variable "mongodb_instance_type" {
  description = "Instance type for the private MongoDB host."
  type        = string
  default     = "c7i-flex.large"
}

variable "jenkins_ssh_cidr" {
  description = "CIDR allowed to SSH to Jenkins. Restrict this to your office/VPN IP range."
  type        = string
  default     = "0.0.0.0/0"
}

variable "jenkins_web_cidr" {
  description = "CIDR allowed to access Jenkins HTTP. Restrict this to your office/VPN IP range."
  type        = string
  default     = "0.0.0.0/0"
}

variable "key_pair_name" {
  description = "Existing EC2 key pair name used for SSH access. Leave empty to disable SSH ingress."
  type        = string
  default     = ""
}

variable "enable_jenkins" {
  description = "Create a Jenkins EC2 controller. Set false if Jenkins is hosted elsewhere."
  type        = bool
  default     = true
}

variable "enable_mongodb" {
  description = "Create the private MongoDB EC2 host."
  type        = bool
  default     = true
}

variable "mongodb_root_username" {
  description = "MongoDB root username created by cloud-init."
  type        = string
  default     = "tastekart_admin"
}

variable "mappls_access_token" {
  description = "Optional Mappls token passed to the application deployment as a secret value."
  type        = string
  default     = ""
  sensitive   = true
}
