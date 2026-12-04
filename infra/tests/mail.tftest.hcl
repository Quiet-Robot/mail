mock_provider "cloudflare" {
  override_data {
    target = data.cloudflare_zone.mail
    values = { id = "0123456789abcdef0123456789abcdef" }
  }
}

variables {
  account_id = "account"
  mail = {
    mx   = ["mx1.example", "mx2.example"]
    spf  = "v=spf1 include:example ~all"
    dkim = { selector = "s1", record = "v=DKIM1;k=rsa;p=${join("", [for i in range(300) : "A"])}" }
    senders = {
      relay = {
        dkim        = { selector = "s2", record = "p=BBBB" }
        return_path = { name = "bounce", target = "bounce.relay.example" }
      }
    }
    dmarc = {
      p     = "reject"
      sp    = "quarantine"
      rua   = "mailto:dmarc@example"
      adkim = "s"
      aspf  = "r"
    }
    mta_sts = { mode = "enforce", max_age = 86400 }
    tls_rpt = { rua = "mailto:tls@example" }
  }
}

run "publishes_the_declaration" {
  command = plan

  assert {
    condition     = cloudflare_workers_script.mta_sts.bindings[0].text == "version: STSv1\r\nmode: enforce\r\nmx: mx1.example\r\nmx: mx2.example\r\nmax_age: 86400\r\n"
    error_message = "The MTA-STS policy must be CRLF-terminated lines in RFC 8461 order, one mx line per MX host."
  }

  assert {
    condition     = cloudflare_dns_record.dkim.content == "\"${substr(var.mail.dkim.record, 0, 255)}\" \"${substr(var.mail.dkim.record, 255, -1)}\""
    error_message = "A DKIM record over 255 bytes must be published as 255-byte strings."
  }

  assert {
    condition     = cloudflare_dns_record.sender_dkim["relay"].name == "s2._domainkey.quietrobot.ai" && cloudflare_dns_record.sender_dkim["relay"].content == "\"p=BBBB\""
    error_message = "A sender's DKIM key must be published at its own selector, as the sender issued it."
  }

  assert {
    condition     = cloudflare_dns_record.sender_return_path["relay"].name == "bounce.quietrobot.ai" && cloudflare_dns_record.sender_return_path["relay"].content == "bounce.relay.example"
    error_message = "A sender's return path must be an alias under the zone that points at the sender's host."
  }

  assert {
    condition     = cloudflare_dns_record.dmarc.content == "\"v=DMARC1; p=reject; sp=quarantine; rua=mailto:dmarc@example; adkim=s; aspf=r\""
    error_message = "The DMARC record must carry every declared tag."
  }
}

run "refuses_an_unknown_dmarc_policy" {
  command = plan

  variables {
    mail = merge(var.mail, { dmarc = merge(var.mail.dmarc, { p = "rejct" }) })
  }

  expect_failures = [var.mail]
}
