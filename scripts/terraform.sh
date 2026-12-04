#!/bin/sh
# Without imports.tf, a first apply adds a second copy of each record, and two DMARC
# records void the policy (RFC 7489 §6.6.3).
set -eu
cd "$(dirname "$0")/../infra"

case "${1:-}" in
plan | apply)
	# state list fails until the first apply has written a state; state pull prints nothing.
	state=$(terraform state pull)
	resources=$(printf '%s' "$state" | jq '.resources // [] | length')
	if [ "${resources:-0}" -eq 0 ] && [ ! -f imports.tf ]; then
		echo "The state is empty and infra/imports.tf is missing: run 'make import' first." >&2
		exit 1
	fi
	;;
esac
exec terraform "$@"
