#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

zone=${1:-quietrobot.ai}
url="https://mta-sts.$zone/.well-known/mta-sts.txt"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failures=0

fail() {
	echo "probe: $*" >&2
	failures=$((failures + 1))
}

status=$(curl -sS -m 15 -o "$tmp/policy" -D "$tmp/headers" -w '%{http_code}' "$url") || status=000
[ "$status" = 200 ] || fail "$url answered $status, want 200"
# Sending servers fetch the policy from datacenters, which Bot Fight Mode challenges.
if grep -qi '^cf-mitigated:' "$tmp/headers" 2>/dev/null; then
	fail "$url was challenged by Cloudflare: turn Bot Fight Mode off for the zone"
fi
if [ "$status" = 200 ]; then
	mode=$(jq -er .mail.mta_sts.mode infra/mail.auto.tfvars.json)
	tr -d '\r' < "$tmp/policy" | grep -qx "mode: $mode" || fail "the policy at $url is not in mode $mode"
fi

records=$(dig +short TXT "_dmarc.$zone" | grep -c '^"v=DMARC1' || true)
[ "$records" = 1 ] || fail "_dmarc.$zone holds $records DMARC records, want 1"

[ "$failures" -eq 0 ] || exit 1
echo "probe: ok"
