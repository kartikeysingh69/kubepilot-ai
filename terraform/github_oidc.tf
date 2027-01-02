# Phase 12: GitHub Actions -> AWS via OIDC federation (ZERO static AWS access keys).
#
# How it works:
#   1. GitHub mints a short-lived OIDC token (JWT) for every workflow run.
#   2. The workflow swaps that token for temporary AWS credentials with
#      sts:AssumeRoleWithWebIdentity (aws-actions/configure-aws-credentials).
#   3. AWS trusts ONLY tokens whose `sub` claim is this repository + this branch.
# Result: nothing long-lived is ever stored in GitHub Secrets - no AWS_ACCESS_KEY_ID,
# no AWS_SECRET_ACCESS_KEY, and credentials expire on their own.

locals {
  github_oidc_url = "https://token.actions.githubusercontent.com"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = local.github_oidc_url
  client_id_list = ["sts.amazonaws.com"]

  # IAM still requires the field; these are GitHub's published OIDC CA thumbprints
  # (legacy DigiCert + the rotated CA). AWS no longer validates them for well-known CAs.
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
  ]

  tags = {
    Name = "${var.project_name}-github-oidc-provider"
  }
}

# Trust policy - the security core of this phase:
#   aud must be sts.amazonaws.com        (token was minted for AWS)
#   sub must be repo:<owner>/<repo>:ref:refs/heads/main
#     -> a pull request from a fork, another repo, or another branch CANNOT assume the role.
data "aws_iam_policy_document" "github_actions_assume_role" {
  statement {
    sid     = "GitHubActionsMainBranchOnly"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      # GitHub's immutable OIDC subject claim format embeds numeric owner/repo IDs
      # (prevents repo/username-rename impersonation). Verified via CloudTrail ap-south-1.
      values = [var.github_oidc_subject]
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name                 = "${var.project_name}-github-actions-deploy"
  description          = "Assumed by GitHub Actions via OIDC - short-lived credentials, main branch only"
  assume_role_policy   = data.aws_iam_policy_document.github_actions_assume_role.json
  max_session_duration = 3600

  tags = {
    Name = "${var.project_name}-github-actions-deploy"
  }
}

# Least privilege: CI may only LOOK UP the k3s node. It cannot create, change or delete
# infrastructure - Terraform is applied by a human, never by a workflow.
data "aws_iam_policy_document" "github_actions_read_only" {
  statement {
    sid    = "ReadOnlyLooksUpsForDeploys"
    effect = "Allow"
    actions = [
      "ec2:DescribeInstances",
      "ec2:DescribeInstanceStatus",
      "sts:GetCallerIdentity",
    ]

    # Describe/GetCallerIdentity actions do not support resource-level permissions.
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "github_actions_read_only" {
  name   = "${var.project_name}-github-actions-readonly"
  role   = aws_iam_role.github_actions.id
  policy = data.aws_iam_policy_document.github_actions_read_only.json
}
