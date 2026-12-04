#!/bin/sh
# Compares what the zone answers with infra/mail.auto.tfvars.json, so a record edited by hand fails the daily check.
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

declared() {
	jq -er "$1" infra/mail.auto.tfvars.json
}

# One TXT record per line, its 255-byte strings joined.
txt() {
	dig +short TXT "$1" | sed 's/" "//g; s/^"//; s/"$//; s/\\;/;/g'
}

# $1 name, $2 what starts the record, $3 the declared text, $4 what to call it.
# A second record with the same start fails too: two SPF records void both (RFC 7208 §4.5).
check_txt() {
	live=$(txt "$1" | grep "^$2" || true)
	[ "$live" = "$3" ] || fail "$1 does not hold the declared $4"
}

# $1 name, $2 the record's version tag, then each tag=value it must carry.
# Tags are compared one by one, as a receiver reads them. Two records void the policy (RFC 7489 §6.6.3).
check_tagged_txt() {
	txt "$1" | grep "^$2" > "$tmp/records" || true
	count=$(grep -c . "$tmp/records" || true)
	if [ "$count" != 1 ]; then
		fail "$1 holds $count $2 records, want 1"
		return 0
	fi
	tr -d ' ' < "$tmp/records" | tr ';' '\n' > "$tmp/tags"
	owner=$1
	shift 2
	for tag; do
		grep -qxF "$tag" "$tmp/tags" || fail "$owner does not carry $tag"
	done
}

check_mx() {
	live=$(dig +short MX "$zone" | sed 's/^[0-9]* //; s/\.$//' | LC_ALL=C sort | paste -sd' ' -)
	[ "$live" = "$mx" ] || fail "$zone has MX '$live', want '$mx'"
}

check_policy() {
	status=$(curl -sS -m 15 -o "$tmp/policy" -D "$tmp/headers" -w '%{http_code}' "$url") || status=000
	[ "$status" = 200 ] || fail "$url answered $status, want 200"
	# Sending servers fetch the policy from datacenters, which Bot Fight Mode challenges.
	if grep -qi '^cf-mitigated:' "$tmp/headers" 2>/dev/null; then
		fail "$url was challenged by Cloudflare: turn Bot Fight Mode off for the zone"
	fi
	[ "$status" = 200 ] || return 0
	tr -d '\r' < "$tmp/policy" > "$tmp/lines"
	for line in "version: STSv1" "mode: $(declared .mail.mta_sts.mode)" "max_age: $(declared .mail.mta_sts.max_age)"; do
		grep -qxF "$line" "$tmp/lines" || fail "the policy at $url lacks '$line'"
	done
	live=$(sed -n 's/^mx: //p' "$tmp/lines" | LC_ALL=C sort | paste -sd' ' -)
	[ "$live" = "$mx" ] || fail "the policy at $url lists mx '$live', want '$mx'"
}

# $1 sender, $2 return-path name, $3 its target.
check_return_path() {
	live=$(dig +short CNAME "$2.$zone")
	[ "$live" = "$3." ] || fail "$2.$zone points at '$live', want $3 for $1"
}

mx=$(declared '.mail.mx | sort | join(" ")')

check_policy
check_mx
check_txt "$zone" "v=spf1 " "$(declared .mail.spf)" "SPF record"
check_txt "$(declared .mail.dkim.selector)._domainkey.$zone" "" "$(declared .mail.dkim.record)" "DKIM key"
check_tagged_txt "_dmarc.$zone" v=DMARC1 \
	"p=$(declared .mail.dmarc.p)" "sp=$(declared .mail.dmarc.sp)" "rua=$(declared .mail.dmarc.rua)" \
	"adkim=$(declared .mail.dmarc.adkim)" "aspf=$(declared .mail.dmarc.aspf)"
check_tagged_txt "_smtp._tls.$zone" v=TLSRPTv1 "rua=$(declared .mail.tls_rpt.rua)"
check_tagged_txt "_mta-sts.$zone" v=STSv1

# A sender's key backs one DMARC check and its return paths the other, so losing one shows nowhere else.
declared '.mail.senders | to_entries[] | [.key, .value.dkim.selector, .value.dkim.record] | @tsv' > "$tmp/keys"
while IFS='	' read -r sender selector record; do
	check_txt "$selector._domainkey.$zone" "" "$record" "DKIM key for $sender"
done < "$tmp/keys"

declared '.mail.senders | to_entries[] | .key as $sender | .value.return_paths | to_entries[] | [$sender, .key, .value] | @tsv' \
	> "$tmp/return_paths"
while IFS='	' read -r sender name target; do
	check_return_path "$sender" "$name" "$target"
done < "$tmp/return_paths"

[ "$failures" -eq 0 ] || exit 1
echo "probe: ok"
