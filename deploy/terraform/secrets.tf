resource "aws_secretsmanager_secret" "jenkins_admin" {
  count = var.enable_jenkins ? 1 : 0
  name  = "${local.name}/jenkins/admin-password"
}

resource "aws_secretsmanager_secret_version" "jenkins_admin" {
  count         = var.enable_jenkins ? 1 : 0
  secret_id     = aws_secretsmanager_secret.jenkins_admin[0].id
  secret_string = random_password.jenkins_admin[0].result
}

resource "aws_secretsmanager_secret" "tastekart_application" {
  count = var.enable_jenkins ? 1 : 0
  name  = "${local.name}/application"
}

resource "aws_secretsmanager_secret_version" "tastekart_application" {
  count     = var.enable_jenkins ? 1 : 0
  secret_id = aws_secretsmanager_secret.tastekart_application[0].id

  secret_string = jsonencode({
    MONGO_URL                = "mongodb://${var.mongodb_root_username}:${urlencode(random_password.mongodb_root.result)}@${aws_instance.mongodb[0].private_ip}:27017/tastekart?authSource=admin"
    JWT_SECRET               = random_password.tastekart_jwt[0].result
    SERVICE_TOKEN            = random_password.tastekart_service_token[0].result
    TASTEKART_ADMIN_EMAIL    = var.tastekart_admin_email
    TASTEKART_ADMIN_PASSWORD = random_password.tastekart_admin[0].result
  })
}
