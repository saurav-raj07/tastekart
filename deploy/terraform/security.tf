resource "aws_security_group" "eks_cluster" {
  name        = "${local.name}-eks-cluster"
  description = "EKS control plane access"
  vpc_id      = aws_vpc.this.id

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "eks_nodes" {
  name        = "${local.name}-eks-nodes"
  description = "EKS worker node traffic"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "Node-to-node traffic"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    self        = true
  }

  ingress {
    description     = "Control plane to kubelet and webhooks"
    protocol        = "tcp"
    from_port       = 1025
    to_port         = 65535
    security_groups = [aws_security_group.eks_cluster.id]
  }

  ingress {
    description     = "Control plane API traffic"
    protocol        = "tcp"
    from_port       = 443
    to_port         = 443
    security_groups = [aws_security_group.eks_cluster.id]
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group_rule" "cluster_to_nodes" {
  type                     = "ingress"
  security_group_id        = aws_security_group.eks_cluster.id
  source_security_group_id = aws_security_group.eks_nodes.id
  protocol                 = "tcp"
  from_port                = 443
  to_port                  = 443
  description              = "Worker nodes to EKS API"
}

resource "aws_security_group_rule" "jenkins_to_cluster" {
  count = var.enable_jenkins ? 1 : 0

  type                     = "ingress"
  security_group_id        = aws_security_group.eks_cluster.id
  source_security_group_id = aws_security_group.jenkins[0].id
  protocol                 = "tcp"
  from_port                = 443
  to_port                  = 443
  description              = "Jenkins to private EKS API endpoint"
}

resource "aws_security_group" "jenkins" {
  count       = var.enable_jenkins ? 1 : 0
  name        = "${local.name}-jenkins"
  description = "Jenkins controller access"
  vpc_id      = aws_vpc.this.id

  dynamic "ingress" {
    for_each = var.key_pair_name == "" ? [] : [1]
    content {
      description = "SSH administration"
      protocol    = "tcp"
      from_port   = 22
      to_port     = 22
      cidr_blocks = [var.jenkins_ssh_cidr]
    }
  }

  ingress {
    description = "Jenkins web UI"
    protocol    = "tcp"
    from_port   = 8080
    to_port     = 8080
    cidr_blocks = [var.jenkins_web_cidr]
  }

  ingress {
    description = "Jenkins inbound agents"
    protocol    = "tcp"
    from_port   = 50000
    to_port     = 50000
    cidr_blocks = [var.jenkins_web_cidr]
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "mongodb" {
  count       = var.enable_mongodb ? 1 : 0
  name        = "${local.name}-mongodb"
  description = "Private MongoDB host"
  vpc_id      = aws_vpc.this.id

  ingress {
    description     = "MongoDB from EKS nodes"
    protocol        = "tcp"
    from_port       = 27017
    to_port         = 27017
    security_groups = [aws_security_group.eks_nodes.id]
  }

  ingress {
    description = "MongoDB from EKS private subnets"
    protocol    = "tcp"
    from_port   = 27017
    to_port     = 27017
    cidr_blocks = var.private_subnet_cidrs
  }

  dynamic "ingress" {
    for_each = var.enable_jenkins ? [1] : []
    content {
      description     = "MongoDB from Jenkins for maintenance"
      protocol        = "tcp"
      from_port       = 27017
      to_port         = 27017
      security_groups = [aws_security_group.jenkins[0].id]
    }
  }

  dynamic "ingress" {
    for_each = var.enable_jenkins ? [1] : []
    content {
      description     = "SSH from Jenkins bastion"
      protocol        = "tcp"
      from_port       = 22
      to_port         = 22
      security_groups = [aws_security_group.jenkins[0].id]
    }
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}
