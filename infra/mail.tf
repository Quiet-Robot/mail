data "cloudflare_zone" "mail" {
  filter = {
    name = var.zone_name
  }
}

locals {
  zone_id = data.cloudflare_zone.mail.id
  comment = "Managed by Terraform in Quiet-Robot/mail"

  # A TXT string holds at most 255 bytes (RFC 1035 §3.3).
  dkim_content = join(" ", [for s in regexall(".{1,255}", var.mail.dkim.record) : "\"${s}\""])
}

resource "cloudflare_dns_record" "mx" {
  for_each = toset(var.mail.mx)

  zone_id  = local.zone_id
  name     = var.zone_name
  type     = "MX"
  content  = each.value
  priority = 10
  ttl      = 3600
  comment  = local.comment
}

resource "cloudflare_dns_record" "spf" {
  zone_id = local.zone_id
  name    = var.zone_name
  type    = "TXT"
  content = "\"${var.mail.spf}\""
  ttl     = 3600
  comment = local.comment
}

resource "cloudflare_dns_record" "dkim" {
  zone_id = local.zone_id
  name    = "${var.mail.dkim.selector}._domainkey.${var.zone_name}"
  type    = "TXT"
  content = local.dkim_content
  ttl     = 3600
  comment = local.comment
}

# Short TTL while the policy moves toward reject.
resource "cloudflare_dns_record" "dmarc" {
  zone_id = local.zone_id
  name    = "_dmarc.${var.zone_name}"
  type    = "TXT"
  content = "\"v=DMARC1; p=${var.mail.dmarc.p}; sp=${var.mail.dmarc.sp}; rua=${var.mail.dmarc.rua}; adkim=${var.mail.dmarc.adkim}; aspf=${var.mail.dmarc.aspf}\""
  ttl     = 1
  comment = local.comment
}

resource "cloudflare_dns_record" "tls_rpt" {
  zone_id = local.zone_id
  name    = "_smtp._tls.${var.zone_name}"
  type    = "TXT"
  content = "\"v=TLSRPTv1; rua=${var.mail.tls_rpt.rua}\""
  ttl     = 1
  comment = local.comment
}
