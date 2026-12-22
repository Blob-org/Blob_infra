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

variables {
  bucket_name  = "blob-files-test"
  cors_origins = ["https://files.example.com"]
}

run "secure_defaults" {
  command = plan

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.files.block_public_acls,
      aws_s3_bucket_public_access_block.files.block_public_policy,
      aws_s3_bucket_public_access_block.files.ignore_public_acls,
      aws_s3_bucket_public_access_block.files.restrict_public_buckets,
    ])
    error_message = "All public access must be blocked."
  }

  assert {
    condition     = one(aws_s3_bucket_ownership_controls.files.rule).object_ownership == "BucketOwnerEnforced"
    error_message = "ACLs must be disabled."
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.files.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256"
    error_message = "Objects must be encrypted at rest."
  }
}

run "cors_matches_configure_bucket_script" {
  command = plan

  assert {
    condition     = one(aws_s3_bucket_cors_configuration.files.cors_rule).allowed_methods == toset(["PUT"])
    error_message = "Browsers only PUT parts."
  }

  assert {
    condition     = one(aws_s3_bucket_cors_configuration.files.cors_rule).expose_headers == toset(["ETag"])
    error_message = "The browser must read the ETag of each part."
  }

  assert {
    condition     = one(aws_s3_bucket_cors_configuration.files.cors_rule).allowed_origins == toset(["https://files.example.com"])
    error_message = "Only the app's origins may upload."
  }
}

run "aborts_incomplete_uploads" {
  command = plan

  assert {
    condition     = one(one(aws_s3_bucket_lifecycle_configuration.files.rule).abort_incomplete_multipart_upload).days_after_initiation == 2
    error_message = "Incomplete multipart uploads are aborted after 2 days."
  }

  assert {
    condition     = one(one(aws_s3_bucket_lifecycle_configuration.files.rule).filter).prefix == "files/"
    error_message = "The rule covers files/ only."
  }
}

run "rejects_wildcard_origin" {
  command = plan

  variables {
    cors_origins = ["*"]
  }

  expect_failures = [var.cors_origins]
}

run "rejects_http_origin" {
  command = plan

  variables {
    cors_origins = ["http://files.example.com"]
  }

  expect_failures = [var.cors_origins]
}

run "rejects_no_origin" {
  command = plan

  variables {
    cors_origins = []
  }

  expect_failures = [var.cors_origins]
}
