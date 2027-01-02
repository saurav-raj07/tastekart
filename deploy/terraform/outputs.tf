output "vpc_id" {
  value = aws_vpc.this.id
}

output "eks_cluster_name" {
  value = aws_eks_cluster.this.name
}

output "eks_region" {
  value = var.aws_region
}

output "ecr_repositories" {
  value = { for name, repository in aws_ecr_repository.services : name => repository.repository_url }
}

output "terraform_state_bucket" {
  value = aws_s3_bucket.terraform_state.bucket
}

output "jenkins_url" {
  value = var.enable_jenkins ? "http://${aws_instance.jenkins[0].public_ip}:8080" : null
}

output "jenkins_public_ip" {
  value = var.enable_jenkins ? aws_instance.jenkins[0].public_ip : null
}

output "jenkins_admin_username" {
  value = var.enable_jenkins ? var.jenkins_admin_username : null
}

output "jenkins_admin_password" {
  value     = var.enable_jenkins ? random_password.jenkins_admin[0].result : null
  sensitive = true
}

output "jenkins_admin_secret_arn" {
  value = var.enable_jenkins ? aws_secretsmanager_secret.jenkins_admin[0].arn : null
}

output "tastekart_application_secret_arn" {
  value = var.enable_jenkins ? aws_secretsmanager_secret.tastekart_application[0].arn : null
}

output "mongodb_private_ip" {
  value = var.enable_mongodb ? aws_instance.mongodb[0].private_ip : null
}

output "mongodb_connection_string" {
  value     = var.enable_mongodb ? "mongodb://${var.mongodb_root_username}:${random_password.mongodb_root.result}@${aws_instance.mongodb[0].private_ip}:27017/tastekart?authSource=admin" : null
  sensitive = true
}

output "configure_kubectl" {
  value = "aws eks update-kubeconfig --region ${var.aws_region} --name ${aws_eks_cluster.this.name}"
}

output "aws_load_balancer_controller_role_arn" {
  value = aws_iam_role.aws_load_balancer_controller.arn
}
