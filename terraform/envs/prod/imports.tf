# The production bucket may already exist (created by hand from the
# Blob_storage README). To adopt it instead of creating a new one, uncomment
# this block before the first apply; `terraform plan` then shows the import
# and any settings Terraform will change on it. Remove the block afterwards.
#
# import {
#   to = module.files_bucket.aws_s3_bucket.files
#   id = "<existing bucket name>"
# }
