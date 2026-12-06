# mail

[![check](https://github.com/Quiet-Robot/mail/actions/workflows/check.yml/badge.svg)](https://github.com/Quiet-Robot/mail/actions/workflows/check.yml)

The DNS records that protect mail sent as `@quietrobot.ai`, as Terraform. They cover every address on the domain.

This repository is an export: the code is written in Quiet Robot's private monorepo and arrives here by pull
request.

## How the records protect mail

| Record | Name | Tells other mail servers |
|---|---|---|
| SPF | `quietrobot.ai` | which servers may send as the domain |
| DKIM | `google._domainkey` | the public key that checks each message's signature |
| DKIM, Resend | `resend._domainkey` | the same, for mail the app sends through Resend |
| Return path, Resend | `send`, `rsend` | aliases to Resend, which answers for that mail's bounce address: one for each of its two sending engines |
| DMARC | `_dmarc` | what to do with a message that fails both, and where to send reports |
| MTA-STS | `_mta-sts`, `mta-sts.quietrobot.ai` | deliver only over verified TLS, and only to the listed MX hosts |
| TLS-RPT | `_smtp._tls` | where to report deliveries that failed TLS |
| MX | `quietrobot.ai` | where to deliver mail for the domain |

A message passes DMARC when SPF or DKIM passes for the domain in its From address. The policy says what a receiver
does with one that fails: `none` (only report it), `quarantine` (send it to spam) or `reject`. The domain starts at
`none` and moves to `reject` once the reports show every real sender passing.

See the live records:

```sh
dig +short TXT _dmarc.quietrobot.ai
curl https://mta-sts.quietrobot.ai/.well-known/mta-sts.txt
```

## Working on it

Every value is in `infra/mail.auto.tfvars.json`.

```sh
make test    # Terraform tests on a mock provider, and the Worker's tests
make probe   # the live records, the way a sending server sees them
make plan    # plan and apply need the owner's credentials
make apply
```

A second sender is an entry under `senders`. When its records are already in the zone, run `make import` before
`make apply`, so the apply adopts them instead of adding a second copy.

The check above runs `make test` and `make probe` on every push and once a day.

Change a record here, never in the Cloudflare dashboard. The probe compares each live record with the declaration, so
a hand edit fails the check within a day, and the next apply reverts it.
