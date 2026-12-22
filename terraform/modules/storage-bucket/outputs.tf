output "bucket_name" {
  description = "Bucket name, for S3_BUCKET."
  value       = aws_s3_bucket.files.bucket
}

output "bucket_arn" {
  description = "Bucket ARN, for IAM policies."
  value       = aws_s3_bucket.files.arn
}
