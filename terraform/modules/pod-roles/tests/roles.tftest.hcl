# Plans only: fake credentials, no AWS calls. Data sources that would call
# AWS are overridden.
provider "aws" {
  region                      = "eu-central-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
}

override_data {
  target = data.aws_caller_identity.current
  values = {
    account_id = "123456789012"
  }
}

variables {
  name_prefix               = "blob-test"
  bucket_arn                = "arn:aws:s3:::blob-files-test"
  ses_identity_arn          = "arn:aws:ses:eu-central-1:123456789012:identity/example.com"
  ses_configuration_set_arn = "arn:aws:ses:eu-central-1:123456789012:configuration-set/blob-auth"
  mail_from_address         = "no-reply@example.com"
}

run "storage_policy_matches_readme" {
  command = plan

  assert {
    condition = toset(flatten([
      for s in jsondecode(aws_iam_role_policy.workload["storage"].policy).Statement : s.Action
      ])) == toset([
      "s3:PutObject", "s3:GetObject", "s3:DeleteObject", "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts", "s3:ListBucket", "s3:ListBucketMultipartUploads",
    ])
    error_message = "Storage gets exactly the S3 actions listed in the Blob_storage README."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.workload["storage"].policy).Statement :
      s.Resource == "arn:aws:s3:::blob-files-test" || s.Resource == "arn:aws:s3:::blob-files-test/files/*"
    ])
    error_message = "Storage may touch only its bucket and objects under files/."
  }
}

run "checksum_reads_only" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_role_policy.workload["checksum"].policy).Statement[0].Action == "s3:GetObject"
    error_message = "The checksum consumer only reads objects."
  }
}

run "auth_sends_only_as_mail_from" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_role_policy.workload["auth"].policy).Statement[0].Condition.StringEquals["ses:FromAddress"] == "no-reply@example.com"
    error_message = "Auth may send only as MAIL_FROM."
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.workload["auth"].policy).Statement[0].Action == "ses:SendEmail"
    error_message = "Auth may only send mail."
  }
}

run "trusts_pod_identity_in_own_account" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_role.workload["storage"].assume_role_policy).Statement[0].Principal.Service == "pods.eks.amazonaws.com"
    error_message = "Roles are assumed through EKS Pod Identity."
  }

  assert {
    condition     = jsondecode(aws_iam_role.workload["storage"].assume_role_policy).Statement[0].Condition.StringEquals["aws:SourceAccount"] == "123456789012"
    error_message = "Only this account's clusters may assume the roles."
  }
}

run "no_associations_without_cluster" {
  command = plan

  assert {
    condition     = length(aws_eks_pod_identity_association.workload) == 0
    error_message = "Without a cluster, no associations are created."
  }
}

run "associations_with_cluster" {
  command = plan

  variables {
    cluster_name = "blob-test"
  }

  assert {
    condition     = aws_eks_pod_identity_association.workload["checksum"].service_account == "storage-checksum" && aws_eks_pod_identity_association.workload["auth"].namespace == "blob"
    error_message = "Each workload is bound to its service account in the blob namespace."
  }
}
