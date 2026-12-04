# AGENTS.md

- `make test` and `make probe` need no credentials. `init`, `import`, `plan` and `apply` read credentials through
  `op run`: they are the owner's, so hand the command over and stop.
- Never run `terraform` in `infra/` directly; `scripts/terraform.sh` guards the first apply.
- A value changes only in `infra/mail.auto.tfvars.json`. A check on a value goes in `infra/variables.tf`; logic that
  builds a record gets an assertion in `infra/tests/`.
