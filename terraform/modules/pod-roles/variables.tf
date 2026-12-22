variable "name_prefix" {
  description = "Prefix for the IAM role names, e.g. blob-prod."
  type        = string
}

variable "bucket_arn" {
  description = "ARN of the files bucket."
  type        = string
}

variable "ses_identity_arn" {
  description = "ARN of the SES domain identity auth sends from."
  type        = string
}

variable "ses_configuration_set_arn" {
  description = "ARN of the SES configuration set applied to that identity."
  type        = string
}

variable "mail_from_address" {
  description = "The only From address auth may send as: the address in MAIL_FROM, without a display name. Null allows any address at the identity's domain."
  type        = string
  default     = null
}

variable "cluster_name" {
  description = "EKS cluster to bind the roles to with Pod Identity. Null creates the roles without associations (the cluster comes in a later phase)."
  type        = string
  default     = null
}

variable "namespace" {
  description = "Kubernetes namespace the services run in."
  type        = string
  default     = "blob"
}

variable "service_accounts" {
  description = "Kubernetes service account of each workload."
  type = object({
    storage  = string
    checksum = string
    auth     = string
  })
  default = {
    storage  = "storage"
    checksum = "storage-checksum"
    auth     = "auth"
  }
}
