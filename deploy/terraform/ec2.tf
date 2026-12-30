resource "aws_instance" "jenkins" {
  count = var.enable_jenkins ? 1 : 0

  ami                         = data.aws_ssm_parameter.amazon_linux_ami.value
  instance_type               = var.jenkins_instance_type
  subnet_id                   = aws_subnet.public[0].id
  vpc_security_group_ids      = [aws_security_group.jenkins[0].id]
  iam_instance_profile        = aws_iam_instance_profile.jenkins[0].name
  key_name                    = var.key_pair_name == "" ? null : var.key_pair_name
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/user_data/jenkins.sh.tftpl", {
    jenkins_admin_secret_arn = aws_secretsmanager_secret.jenkins_admin[0].arn
    jenkins_admin_username   = var.jenkins_admin_username
    jenkins_plugins          = file("${path.module}/jenkins/plugins.txt")
    aws_region               = var.aws_region
    eks_cluster_name         = aws_eks_cluster.this.name
  })

  depends_on = [
    aws_iam_role_policy.jenkins,
    aws_eks_cluster.this,
    aws_eks_access_entry.jenkins,
    aws_eks_access_policy_association.jenkins,
  ]

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  tags = { Name = "${local.name}-jenkins" }
}

resource "aws_instance" "mongodb" {
  count = var.enable_mongodb ? 1 : 0

  ami                    = data.aws_ssm_parameter.amazon_linux_ami.value
  instance_type          = var.mongodb_instance_type
  subnet_id              = aws_subnet.private[0].id
  vpc_security_group_ids = [aws_security_group.mongodb[0].id]
  key_name               = var.key_pair_name == "" ? null : var.key_pair_name

  user_data = templatefile("${path.module}/user_data/mongodb.sh.tftpl", {
    mongodb_root_username = var.mongodb_root_username
    mongodb_root_password = random_password.mongodb_root.result
  })

  root_block_device {
    volume_type = "gp3"
    volume_size = 50
    encrypted   = true
  }

  tags = { Name = "${local.name}-mongodb" }
}
