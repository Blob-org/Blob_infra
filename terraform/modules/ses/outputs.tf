output "identity_arn" {
  description = "ARN of the domain identity, for the auth role's ses:SendEmail permission."
  value       = aws_sesv2_email_identity.domain.arn
}

output "configuration_set_arn" {
  description = "ARN of the configuration set. SendEmail is authorized against it too."
  value       = aws_sesv2_configuration_set.auth.arn
}

output "dns_records" {
  description = "DNS records that verify the domain (DKIM) and set the MAIL FROM domain. Publish them if route53_zone_id is null."
  value       = values(local.dns_records)
}
