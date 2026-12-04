# mail

`quietrobot.ai`'s mail DNS records (MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT) as Terraform. Every value is in
`infra/mail.auto.tfvars.json`.

```sh
make init    # once per clone
make test
make plan
make apply
make probe
```

`make import` runs once, before the first apply.
