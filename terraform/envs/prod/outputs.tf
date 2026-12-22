output "bucket_name" {
  description = "S3_BUCKET for Blob_storage."
  value       = module.files_bucket.bucket_name
}

output "role_arns" {
  description = "IAM role of each workload, bound through EKS Pod Identity."
  value       = module.pod_roles.role_arns
}

output "ses_dns_records" {
  description = "DNS records to publish for SES, if route53_zone_id is null."
  value       = module.ses.dns_records
}
