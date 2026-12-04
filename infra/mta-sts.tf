locals {
  # RFC 8461 requires CRLF line endings.
  mta_sts_policy = join("", [for line in concat(
    ["version: STSv1", "mode: ${var.mail.mta_sts.mode}"],
    [for mx in var.mail.mx : "mx: ${mx}"],
    ["max_age: ${var.mail.mta_sts.max_age}"]
  ) : "${line}\r\n"])

  mta_sts_id = substr(sha256(local.mta_sts_policy), 0, 32)
}

resource "cloudflare_workers_script" "mta_sts" {
  account_id         = var.account_id
  script_name        = "quietrobot-mail-mta-sts"
  main_module        = "mta-sts.js"
  content_file       = "${path.module}/../edge/mta-sts.js"
  content_sha256     = filesha256("${path.module}/../edge/mta-sts.js")
  compatibility_date = "2026-10-01"

  # A Worker has no comment field: this shows against the version in its deployment history.
  annotations = {
    workers_message = local.comment
  }

  # Declared off so a plan shows anyone turning request logs on in the dashboard.
  observability = {
    enabled = false
    logs    = { enabled = false, invocation_logs = false }
  }

  bindings = [{
    name = "POLICY"
    type = "plain_text"
    text = local.mta_sts_policy
  }]
}

resource "cloudflare_workers_script_subdomain" "mta_sts" {
  account_id       = var.account_id
  script_name      = cloudflare_workers_script.mta_sts.script_name
  enabled          = false
  previews_enabled = false
}

resource "cloudflare_workers_route" "mta_sts" {
  zone_id = local.zone_id
  pattern = "mta-sts.${var.zone_name}/*"
  script  = cloudflare_workers_script.mta_sts.script_name
}

# 100:: is the discard prefix: the host only has to exist, proxied, for the route to catch it.
resource "cloudflare_dns_record" "mta_sts_host" {
  zone_id = local.zone_id
  name    = "mta-sts.${var.zone_name}"
  type    = "AAAA"
  content = "100::"
  proxied = true
  ttl     = 1
  comment = local.comment
}

resource "cloudflare_dns_record" "mta_sts" {
  zone_id = local.zone_id
  name    = "_mta-sts.${var.zone_name}"
  type    = "TXT"
  content = "\"v=STSv1; id=${local.mta_sts_id}\""
  ttl     = 1
  comment = local.comment

  # Senders fetch the policy when they see a new id, so it must be served first.
  depends_on = [
    cloudflare_workers_script.mta_sts,
    cloudflare_workers_route.mta_sts,
    cloudflare_dns_record.mta_sts_host,
  ]
}
