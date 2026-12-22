output "role_arns" {
  description = "IAM role ARN of each workload (storage, checksum, auth)."
  value       = { for key, role in aws_iam_role.workload : key => role.arn }
}
