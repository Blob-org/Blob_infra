# Plans only: fake credentials, no AWS calls. Data sources that would call
# AWS are overridden.
provider "aws" {
  region                      = "eu-central-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
}

variables {
  domain = "example.com"
}

run "identity_and_mail_from" {
  command = plan

  assert {
    condition     = aws_sesv2_email_identity.domain.email_identity == "example.com"
    error_message = "The identity is the domain."
  }

  assert {
    condition     = aws_sesv2_email_identity_mail_from_attributes.domain.mail_from_domain == "mail.example.com"
    error_message = "MAIL FROM is mail.<domain>."
  }

  assert {
    condition     = one(aws_sesv2_configuration_set.auth.delivery_options).tls_policy == "REQUIRE"
    error_message = "Mail is only delivered over TLS."
  }
}

run "no_dns_records_without_zone" {
  command = plan

  assert {
    condition     = length(aws_route53_record.ses) == 0
    error_message = "Records are created only when a zone is given."
  }
}

run "dns_records_with_zone" {
  command = plan

  variables {
    route53_zone_id = "Z0123456789ABCDEFGHIJ"
  }

  assert {
    condition     = length(aws_route53_record.ses) == 5
    error_message = "Three DKIM CNAMEs plus the MAIL FROM MX and SPF records."
  }

  assert {
    condition     = aws_route53_record.ses["mail_from_mx"].records == toset(["10 feedback-smtp.eu-central-1.amazonses.com"])
    error_message = "The MAIL FROM MX points at SES feedback in the region."
  }
}

run "rejects_bad_domain" {
  command = plan

  variables {
    domain = "https://example.com"
  }

  expect_failures = [var.domain]
}
