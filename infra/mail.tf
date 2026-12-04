data "cloudflare_zone" "mail" {
  filter = {
    name = var.zone_name
  }
}

locals {
  zone_id = data.cloudflare_zone.mail.id
  comment = "Managed by Terraform in Quiet-Robot/mail"

  dkim_records = merge(
    { (var.mail.dkim.selector) = var.mail.dkim.record },
    { for sender in values(var.mail.senders) : sender.dkim.selector => sender.dkim.record },
  )

  # Keyed by name, so two senders that claim the same one fail the plan as a duplicate key.
  sender_return_paths = {
    for path in flatten([
      for sender in values(var.mail.senders) : [for name, target in sender.return_paths : { name = name, target = target }]
    ]) : path.name => path.target
  }

  # A TXT string holds at most 255 bytes (RFC 1035 §3.3).
  dkim_content = {
    for selector, record in local.dkim_records :
    selector => join(" ", [for s in regexall(".{1,255}", record) : "\"${s}\""])
  }
}

resource "cloudflare_dns_record" "mx" {
  for_each = toset(var.mail.mx)

  zone_id  = local.zone_id
  name     = var.zone_name
  type     = "MX"
  content  = each.value
  priority = 10
  ttl      = 300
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
  content = local.dkim_content[var.mail.dkim.selector]
  ttl     = 3600
  comment = local.comment
}

# A sender signs as the zone itself with its own key, which is what adkim=s asks for.
resource "cloudflare_dns_record" "sender_dkim" {
  for_each = var.mail.senders

  zone_id = local.zone_id
  name    = "${each.value.dkim.selector}._domainkey.${var.zone_name}"
  type    = "TXT"
  content = local.dkim_content[each.value.dkim.selector]
  ttl     = 3600
  comment = local.comment
}

# The envelope-from name is an alias, so the sender keeps its MX and SPF current itself.
resource "cloudflare_dns_record" "sender_return_path" {
  for_each = local.sender_return_paths

  zone_id = local.zone_id
  name    = "${each.key}.${var.zone_name}"
  type    = "CNAME"
  content = each.value
  proxied = false
  ttl     = 3600
  comment = local.comment
}

# The key was the sender while a sender had one return path; without this the record is deleted and made again.
moved {
  from = cloudflare_dns_record.sender_return_path["resend"]
  to   = cloudflare_dns_record.sender_return_path["rsend"]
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
