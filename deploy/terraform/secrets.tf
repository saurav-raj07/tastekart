resource "aws_secretsmanager_secret" "jenkins_admin" {
  count = var.enable_jenkins ? 1 : 0
  name  = "${local.name}/jenkins/admin-password"
}

resource "aws_secretsmanager_secret_version" "jenkins_admin" {
  count         = var.enable_jenkins ? 1 : 0
  secret_id     = aws_secretsmanager_secret.jenkins_admin[0].id
  secret_string = random_password.jenkins_admin[0].result
}
