# One IAM role per workload, assumed through EKS Pod Identity. No access keys:
# pods get short-lived credentials from the EKS Pod Identity Agent.
#
#   storage   Blob_storage API server: the S3 actions in its README.
#   checksum  Blob_storage checksum consumer: reads objects only.
#   auth      Blob_auth: sends mail through SES.
#
# The outbox relay needs no AWS access, so it gets no role.

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "pod_identity_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

# Matches the policy and table in Blob_storage README ("Use AWS S3").
data "aws_iam_policy_document" "storage" {
  statement {
    sid = "Objects"
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:DeleteObject",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["${var.bucket_arn}/files/*"]
  }

  statement {
    sid       = "ListOwnPrefix"
    actions   = ["s3:ListBucket"]
    resources = [var.bucket_arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["files/*"]
    }
  }

  statement {
    sid       = "ListOpenUploads"
    actions   = ["s3:ListBucketMultipartUploads"]
    resources = [var.bucket_arn]
  }
}

data "aws_iam_policy_document" "checksum" {
  statement {
    sid       = "ReadObjects"
    actions   = ["s3:GetObject"]
    resources = ["${var.bucket_arn}/files/*"]
  }
}

data "aws_iam_policy_document" "auth" {
  statement {
    sid     = "SendMail"
    actions = ["ses:SendEmail"]
    resources = [
      var.ses_identity_arn,
      var.ses_configuration_set_arn,
    ]

    dynamic "condition" {
      for_each = var.mail_from_address == null ? [] : [var.mail_from_address]

      content {
        test     = "StringEquals"
        variable = "ses:FromAddress"
        values   = [condition.value]
      }
    }
  }
}

locals {
  workloads = {
    storage = {
      service_account = var.service_accounts.storage
      policy          = data.aws_iam_policy_document.storage.json
    }
    checksum = {
      service_account = var.service_accounts.checksum
      policy          = data.aws_iam_policy_document.checksum.json
    }
    auth = {
      service_account = var.service_accounts.auth
      policy          = data.aws_iam_policy_document.auth.json
    }
  }
}

resource "aws_iam_role" "workload" {
  for_each = local.workloads

  name               = "${var.name_prefix}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

resource "aws_iam_role_policy" "workload" {
  for_each = local.workloads

  name   = each.key
  role   = aws_iam_role.workload[each.key].id
  policy = each.value.policy
}

resource "aws_eks_pod_identity_association" "workload" {
  for_each = var.cluster_name == null ? {} : local.workloads

  cluster_name    = var.cluster_name
  namespace       = var.namespace
  service_account = each.value.service_account
  role_arn        = aws_iam_role.workload[each.key].arn
}
