# mail

[![check](https://github.com/Quiet-Robot/mail/actions/workflows/check.yml/badge.svg)](https://github.com/Quiet-Robot/mail/actions/workflows/check.yml)

The DNS records that protect mail sent as `@quietrobot.ai`, as Terraform. They cover every address on the domain.

## How the records protect mail

| Record | Name | Tells other mail servers |
|---|---|---|
| SPF | `quietrobot.ai` | which servers may send as the domain |
| DKIM | `google._domainkey` | the public key that checks each message's signature |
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

The check above runs `make test` and `make probe` on every push and once a day.
