# Amazon SES for the mail Blob_auth sends: sign-up verification and password
# reset links. A new SES account starts in the sandbox, where it can only
# send to verified addresses; request production access once (see README).

data "aws_region" "current" {}

locals {
  mail_from_domain = "${var.mail_from_subdomain}.${var.domain}"
  dkim_tokens      = aws_sesv2_email_identity.domain.dkim_signing_attributes[0].tokens

  # SES Easy DKIM always issues three tokens. Static keys keep for_each
  # plannable before the tokens are known.
  dkim_records = {
    for i in range(3) : "dkim${i}" => {
      name  = "${local.dkim_tokens[i]}._domainkey.${var.domain}"
      type  = "CNAME"
      value = "${local.dkim_tokens[i]}.dkim.amazonses.com"
    }
  }

  mail_from_records = {
    mail_from_mx = {
      name  = local.mail_from_domain
      type  = "MX"
      value = "10 feedback-smtp.${data.aws_region.current.region}.amazonses.com"
    }
    mail_from_spf = {
      name  = local.mail_from_domain
      type  = "TXT"
      value = "v=spf1 include:amazonses.com ~all"
    }
  }

  dns_records = merge(local.dkim_records, local.mail_from_records)
}

resource "aws_sesv2_configuration_set" "auth" {
  configuration_set_name = var.configuration_set_name

  delivery_options {
    tls_policy = "REQUIRE"
  }

  reputation_options {
    reputation_metrics_enabled = true
  }

  sending_options {
    sending_enabled = true
  }

  suppression_options {
    suppressed_reasons = ["BOUNCE", "COMPLAINT"]
  }
}

resource "aws_sesv2_email_identity" "domain" {
  email_identity         = var.domain
  configuration_set_name = aws_sesv2_configuration_set.auth.configuration_set_name

  dkim_signing_attributes {
    next_signing_key_length = "RSA_2048_BIT"
  }
}

resource "aws_sesv2_email_identity_mail_from_attributes" "domain" {
  email_identity         = aws_sesv2_email_identity.domain.email_identity
  mail_from_domain       = local.mail_from_domain
  behavior_on_mx_failure = "USE_DEFAULT_VALUE"
}

resource "aws_route53_record" "ses" {
  for_each = var.route53_zone_id == null ? {} : {
    for key in ["dkim0", "dkim1", "dkim2", "mail_from_mx", "mail_from_spf"] : key => key
  }

  zone_id = var.route53_zone_id
  name    = local.dns_records[each.key].name
  type    = local.dns_records[each.key].type
  ttl     = 1800
  records = [local.dns_records[each.key].value]
}
