variable "bucket_name" {
  description = "Name of the bucket that holds uploaded files (S3_BUCKET in Blob_storage)."
  type        = string
}

variable "cors_origins" {
  description = "Origins of the web app. Browsers PUT multipart parts straight to the bucket from these (ADR 0012)."
  type        = list(string)

  validation {
    condition     = length(var.cors_origins) > 0 && alltrue([for o in var.cors_origins : can(regex("^https://[^/*]+$", o))])
    error_message = "List at least one origin, each https://host[:port] with no path and no wildcard."
  }
}

variable "incomplete_upload_days" {
  description = "Days after which S3 aborts a multipart upload that was never completed. A backstop for the storage service's own sweeper."
  type        = number
  default     = 2

  validation {
    condition     = var.incomplete_upload_days >= 1
    error_message = "Use at least 1 day."
  }
}
