module "files_bucket" {
  source = "../../modules/storage-bucket"

  bucket_name  = var.bucket_name
  cors_origins = var.app_origins
}

module "ses" {
  source = "../../modules/ses"

  domain          = var.mail_domain
  route53_zone_id = var.route53_zone_id
}

module "pod_roles" {
  source = "../../modules/pod-roles"

  name_prefix               = "blob-prod"
  bucket_arn                = module.files_bucket.bucket_arn
  ses_identity_arn          = module.ses.identity_arn
  ses_configuration_set_arn = module.ses.configuration_set_arn
  mail_from_address         = var.mail_from_address
  cluster_name              = var.eks_cluster_name
  namespace                 = var.namespace
}
