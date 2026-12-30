resource "aws_instance" "jenkins" {
  count = var.enable_jenkins ? 1 : 0

  ami                         = data.aws_ssm_parameter.amazon_linux_ami.value
  instance_type               = var.jenkins_instance_type
  subnet_id                   = aws_subnet.public[0].id
  vpc_security_group_ids      = [aws_security_group.jenkins[0].id]
  iam_instance_profile        = aws_iam_instance_profile.jenkins[0].name
  key_name                    = var.key_pair_name == "" ? null : var.key_pair_name
  associate_public_ip_address = true

  user_data = <<-EOF
    #!/bin/bash
    set -eux
    dnf update -y
    dnf install -y ca-certificates curl wget git unzip java-17-amazon-corretto docker
    wget -O /etc/yum.repos.d/jenkins.repo https://pkg.jenkins.io/redhat-stable/jenkins.repo
    rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key
    dnf install -y jenkins
    usermod -aG docker jenkins
    systemctl enable --now docker
    systemctl enable --now jenkins
    curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
    install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
    rm kubectl
  EOF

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

  user_data = <<-EOF
    #!/bin/bash
    set -eux
    dnf update -y
    dnf install -y ca-certificates curl wget docker
    systemctl enable --now docker
    docker volume create tastekart-mongo-data
    docker run -d --restart unless-stopped --name tastekart-mongo \
      -p 27017:27017 \
      -e MONGO_INITDB_ROOT_USERNAME='${var.mongodb_root_username}' \
      -e MONGO_INITDB_ROOT_PASSWORD='${random_password.mongodb_root.result}' \
      -v tastekart-mongo-data:/data/db mongo:8.0
  EOF

  root_block_device {
    volume_type = "gp3"
    volume_size = 50
    encrypted   = true
  }

  tags = { Name = "${local.name}-mongodb" }
}
