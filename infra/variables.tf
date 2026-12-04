variable "account_id" {
  description = "Cloudflare account that holds the zone and the MTA-STS Worker."
  type        = string
}

variable "zone_name" {
  description = "The mail domain, a zone in that account."
  type        = string
  default     = "quietrobot.ai"
}

variable "mail" {
  description = "The mail posture to publish."
  type = object({
    mx  = list(string)
    spf = string
    dkim = object({
      selector = string
      record   = string
    })
    senders = map(object({
      dkim = object({
        selector = string
        record   = string
      })
      return_path = object({
        name   = string
        target = string
      })
    }))
    dmarc = object({
      p     = string
      sp    = string
      rua   = string
      adkim = string
      aspf  = string
    })
    mta_sts = object({
      mode    = string
      max_age = number
    })
    tls_rpt = object({
      rua = string
    })
  })

  validation {
    condition     = length(var.mail.mx) > 0
    error_message = "mail.mx needs at least one host."
  }

  validation {
    condition     = startswith(var.mail.spf, "v=spf1 ")
    error_message = "mail.spf must be the record text, starting \"v=spf1 \"."
  }

  validation {
    condition     = can(regex("^v=DKIM1;", var.mail.dkim.record))
    error_message = "mail.dkim.record must be the record text, starting \"v=DKIM1;\"."
  }

  # RFC 6376 §3.6.1 requires only the p= tag, and a sender's record is published as issued.
  validation {
    condition     = alltrue([for s in values(var.mail.senders) : can(regex("(^|;)\\s*p=", s.dkim.record))])
    error_message = "Each mail.senders dkim.record must be the record text, with a p= tag."
  }

  validation {
    condition     = length(distinct(concat([var.mail.dkim.selector], [for s in values(var.mail.senders) : s.dkim.selector]))) == 1 + length(var.mail.senders)
    error_message = "mail.dkim.selector and each mail.senders dkim.selector must differ: two keys cannot share a name."
  }

  validation {
    condition     = alltrue([for p in [var.mail.dmarc.p, var.mail.dmarc.sp] : contains(["none", "quarantine", "reject"], p)])
    error_message = "mail.dmarc.p and mail.dmarc.sp must each be none, quarantine or reject."
  }

  validation {
    condition     = alltrue([for a in [var.mail.dmarc.adkim, var.mail.dmarc.aspf] : contains(["r", "s"], a)])
    error_message = "mail.dmarc.adkim and mail.dmarc.aspf must each be r or s."
  }

  validation {
    condition     = startswith(var.mail.dmarc.rua, "mailto:")
    error_message = "mail.dmarc.rua must be a mailto: address."
  }

  validation {
    condition     = contains(["testing", "enforce", "none"], var.mail.mta_sts.mode)
    error_message = "mail.mta_sts.mode must be testing, enforce or none."
  }

  # RFC 8461 §3.2 caps max_age at 31557600 seconds.
  validation {
    condition     = floor(var.mail.mta_sts.max_age) == var.mail.mta_sts.max_age && var.mail.mta_sts.max_age >= 1 && var.mail.mta_sts.max_age <= 31557600
    error_message = "mail.mta_sts.max_age must be a whole number of seconds from 1 to 31557600."
  }

  validation {
    condition     = startswith(var.mail.tls_rpt.rua, "mailto:") || startswith(var.mail.tls_rpt.rua, "https://")
    error_message = "mail.tls_rpt.rua must be a mailto: or https:// address."
  }
}
