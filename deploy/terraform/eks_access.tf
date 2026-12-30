resource "aws_eks_access_entry" "jenkins" {
  count = var.enable_jenkins ? 1 : 0

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = aws_iam_role.jenkins[0].arn
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "jenkins" {
  count = var.enable_jenkins ? 1 : 0

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = aws_iam_role.jenkins[0].arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }

  depends_on = [aws_eks_access_entry.jenkins]
}
