# ---------- Domain and HTTPS certificate (phase 5) ----------
#
# LibreChat is served at https://llm.infrahive.in. The infrahive.in hosted
# zone already exists in this AWS account and is shared with another project:
# its apex (infrahive.in itself) points at CloudFront. So this stack only ever
# writes records whose names end in llm.infrahive.in, and never takes over
# records it didn't create (allow_overwrite = false everywhere).
#
# Everything in this file is ALWAYS ON (no cluster_enabled switch): an ACM
# certificate and its DNS validation record cost nothing, and keeping them
# means switch-on doesn't wait for a new certificate every time.
#
# Why a certificate for llm.infrahive.in and not a wildcard *.infrahive.in?
# ACM proves you own a name with a CNAME record whose name depends only on the
# domain. infrahive.in and *.infrahive.in share the SAME validation record, so
# if the CloudFront project already validated infrahive.in, that record exists
# and belongs to it. Creating it here would either fail ("already exists") or,
# with allow_overwrite, quietly adopt it and delete it on destroy, breaking the
# other project's certificate renewals. llm.infrahive.in has its own record.

data "aws_route53_zone" "main" {
  zone_id = var.hosted_zone_id
}

# Fail the plan early if the zone ID and the hostname don't belong together,
# e.g. a typo that would put llm.infrahive.in records in some other zone.
check "hostname_in_zone" {
  assert {
    condition     = endswith(var.app_hostname, ".${trimsuffix(data.aws_route53_zone.main.name, ".")}")
    error_message = "app_hostname ${var.app_hostname} is not inside the hosted zone ${data.aws_route53_zone.main.name}."
  }
}

resource "aws_acm_certificate" "app" {
  domain_name       = var.app_hostname
  validation_method = "DNS"

  tags = {
    Name = var.app_hostname
  }

  # If the certificate ever has to be replaced (e.g. another name is added),
  # make the new one before deleting the old one, so the load balancer is
  # never left without a certificate.
  lifecycle {
    create_before_destroy = true
  }
}

# The CNAME record ACM asks for. ACM checks it, issues the certificate, and
# keeps checking it to renew automatically every year, so it stays forever.
resource "aws_route53_record" "app_cert_validation" {
  for_each = {
    for o in aws_acm_certificate.app.domain_validation_options : o.domain_name => {
      name   = o.resource_record_name
      type   = o.resource_record_type
      record = o.resource_record_value
    }
  }

  zone_id         = data.aws_route53_zone.main.zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 300
  allow_overwrite = false
}

# Not a real AWS object: it makes Terraform wait (usually 1-5 minutes) until
# ACM says the certificate is ISSUED. The HTTPS listener uses this ARN, so it
# is never created with a certificate that isn't ready.
resource "aws_acm_certificate_validation" "app" {
  certificate_arn         = aws_acm_certificate.app.arn
  validation_record_fqdns = [for r in aws_route53_record.app_cert_validation : r.fqdn]
}
