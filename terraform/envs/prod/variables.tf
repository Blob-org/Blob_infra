variable "account_id" {
  description = "AWS account that production lives in. Terraform refuses to run against any other."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Give the 12-digit AWS account ID."
  }
}

variable "region" {
  description = "AWS region for the bucket and SES."
  type        = string
  default     = "eu-central-1"
}

variable "bucket_name" {
  description = "Name of the files bucket. To adopt an existing bucket, see the import block in imports.tf."
  type        = string
}

variable "app_origins" {
  description = "Origins the web app is served from, for the bucket's CORS rule."
  type        = list(string)
}

variable "mail_domain" {
  description = "Domain auth sends mail from."
  type        = string
}

variable "mail_from_address" {
  description = "Auth's MAIL_FROM address. The auth role may send only as this address."
  type        = string
}

variable "route53_zone_id" {
  description = "Route 53 zone of mail_domain, to create the SES DNS records. Null to publish them yourself."
  type        = string
  default     = null
}

variable "eks_cluster_name" {
  description = "EKS cluster for the Pod Identity associations. Null until the cluster exists."
  type        = string
  default     = null
}

variable "namespace" {
  description = "Kubernetes namespace of the services."
  type        = string
  default     = "blob"
}
