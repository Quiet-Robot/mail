#!/bin/sh
# --variable reads the token from the environment, keeping it out of curl's arguments.
set -eu
cd "$(dirname "$0")/.."

zone=${1:-quietrobot.ai}
selector=$(jq -er .mail.dkim.selector infra/mail.auto.tfvars.json)
senders=$(jq -ce .mail.senders infra/mail.auto.tfvars.json)
api=https://api.cloudflare.com/client/v4

get() {
	curl -fsS --variable %CLOUDFLARE_API_TOKEN \
		--expand-header 'Authorization: Bearer {{CLOUDFLARE_API_TOKEN}}' "$api/$1"
}

zone_id=$(get "zones?name=$zone" | jq -er '.result[0].id')
get "zones/$zone_id/dns_records?per_page=1000" | jq -r \
	--arg zone "$zone" --arg zone_id "$zone_id" --arg dkim "$selector._domainkey.$zone" --argjson senders "$senders" '
	def sender_address:
		. as $record | $senders | to_entries[] |
		if $record.name == "\(.value.dkim.selector)._domainkey.\($zone)" then "cloudflare_dns_record.sender_dkim[\"\(.key)\"]"
		elif $record.type == "CNAME" then
			.value.return_paths | keys[] | select($record.name == "\(.).\($zone)") | "cloudflare_dns_record.sender_return_path[\"\(.)\"]"
		else empty end;
	def address:
		if .name == $zone and .type == "MX" then "cloudflare_dns_record.mx[\"\(.content)\"]"
		elif .name == $zone and .type == "TXT" and (.content | test("^\"?v=spf1 ")) then "cloudflare_dns_record.spf"
		elif .name == $dkim then "cloudflare_dns_record.dkim"
		elif .name == "_dmarc.\($zone)" then "cloudflare_dns_record.dmarc"
		elif .name == "_smtp._tls.\($zone)" then "cloudflare_dns_record.tls_rpt"
		elif .name == "_mta-sts.\($zone)" then "cloudflare_dns_record.mta_sts"
		elif .name == "mta-sts.\($zone)" then "cloudflare_dns_record.mta_sts_host"
		else sender_address end;
	.result[] | "import {\n  to = \(address)\n  id = \"\($zone_id)/\(.id)\"\n}\n"'
