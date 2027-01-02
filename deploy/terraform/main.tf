data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

data "tls_certificate" "eks_oidc" {
  url = aws_eks_cluster.this.identity[0].oidc[0].issuer
}

data "aws_ssm_parameter" "amazon_linux_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "random_password" "mongodb_root" {
  length  = 32
  special = true
}

resource "random_password" "jenkins_admin" {
  count   = var.enable_jenkins ? 1 : 0
  length  = 32
  special = false
}

resource "random_password" "tastekart_jwt" {
  count   = var.enable_jenkins ? 1 : 0
  length  = 64
  special = false
}

resource "random_password" "tastekart_service_token" {
  count   = var.enable_jenkins ? 1 : 0
  length  = 48
  special = false
}

resource "random_password" "tastekart_admin" {
  count   = var.enable_jenkins ? 1 : 0
  length  = 32
  special = false
}

locals {
  name = "${var.project_name}-${var.environment}"

  azs = length(var.availability_zones) > 0 ? var.availability_zones : slice(data.aws_availability_zones.available.names, 0, 2)

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "SauravViaTerraform"
  }

  ecr_services = toset([
    "app",
    "user-service",
    "catalog-service",
    "order-service",
    "partner-service",
  ])
}
