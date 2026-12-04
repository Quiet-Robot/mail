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

# Each record backs one DMARC check, so losing one shows nowhere else until the other breaks too.
check_sender() {
	live=$(dig +short TXT "$2._domainkey.$zone" | sed 's/" "//g; s/^"//; s/"$//')
	[ "$live" = "$3" ] || fail "$2._domainkey.$zone does not hold the DKIM key declared for $1"
	live=$(dig +short CNAME "$4.$zone")
	[ "$live" = "$5." ] || fail "$4.$zone points at '$live', want $5 for $1"
}

jq -r '.mail.senders | to_entries[] | [.key, .value.dkim.selector, .value.dkim.record, .value.return_path.name, .value.return_path.target] | @tsv' \
	infra/mail.auto.tfvars.json > "$tmp/senders"
while IFS='	' read -r sender selector record name target; do
	check_sender "$sender" "$selector" "$record" "$name" "$target"
done < "$tmp/senders"

records=$(dig +short TXT "_dmarc.$zone" | grep -c '^"v=DMARC1' || true)
[ "$records" = 1 ] || fail "_dmarc.$zone holds $records DMARC records, want 1"

[ "$failures" -eq 0 ] || exit 1
echo "probe: ok"
