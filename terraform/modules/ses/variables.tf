variable "domain" {
  description = "Domain that auth sends mail from. MAIL_FROM in Blob_auth must be an address at this domain."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.domain))
    error_message = "Give a lowercase domain name such as example.com."
  }
}

variable "mail_from_subdomain" {
  description = "Subdomain used as the custom MAIL FROM (bounce) domain, so SPF aligns with the sending domain."
  type        = string
  default     = "mail"
}

variable "configuration_set_name" {
  description = "Name of the SES configuration set applied to every message from the domain."
  type        = string
  default     = "blob-auth"
}

variable "route53_zone_id" {
  description = "Route 53 hosted zone of the domain. When set, the DKIM and MAIL FROM records are created there. Leave null to publish them yourself from the dns_records output."
  type        = string
  default     = null
}
