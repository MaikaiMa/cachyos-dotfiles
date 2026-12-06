#!/bin/sh
# Ask for an Anytype API key, check it against the running desktop app, and
# store it in GNOME Keyring for anytype-cd and anytype-mcp (ADR-0035,
# docs/anytype.md). The key is never echoed, written to disk, or passed as an
# argument.
set -eu

api_url=${ANYTYPE_URL:-http://127.0.0.1:31009}
api_version=2025-11-08

for tool in secret-tool curl jq stty; do
	command -v "$tool" >/dev/null 2>&1 || {
		printf 'set-anytype-key: %s is required but not installed\n' "$tool" >&2
		exit 1
	}
done

[ -t 0 ] || {
	printf '%s\n' 'set-anytype-key: run this in a terminal' >&2
	exit 1
}

printf 'Paste the Anytype API key (Ctrl+Shift+V in Ghostty), then Enter: '
stty -echo
trap 'stty echo' EXIT
trap 'stty echo; printf "\n"; exit 130' HUP INT TERM
IFS= read -r key || key=
stty echo
trap - EXIT HUP INT TERM
printf '\n'

key=$(printf '%s' "$key" | tr -d '[:space:]')
printf 'Read %s characters.\n' "${#key}"
case $key in
'')
	printf '%s\n' 'set-anytype-key: nothing was pasted; nothing stored' >&2
	exit 1
	;;
*[!A-Za-z0-9+/=_.-]*)
	printf '%s\n' 'set-anytype-key: that is not an API key; nothing stored' >&2
	exit 1
	;;
esac

# The key goes to curl through a config on stdin, not as an argument that
# other processes could read.
response=$(mktemp)
trap 'rm -f "$response"' EXIT
status=$(printf 'header = "Authorization: Bearer %s"\nheader = "Anytype-Version: %s"\n' "$key" "$api_version" |
	curl -s -o "$response" -w '%{http_code}' --config - "$api_url/v1/spaces") || status=000
case $status in
200) ;;
000)
	printf 'set-anytype-key: nothing answers on %s; start Anytype and log in first. Nothing stored\n' "$api_url" >&2
	exit 1
	;;
*)
	message=$(jq -r '.message // empty' "$response" 2>/dev/null) || message=
	printf 'set-anytype-key: Anytype answered %s%s; nothing stored\n' "$status" "${message:+ ($message)}" >&2
	exit 1
	;;
esac

printf '%s' "$key" | secret-tool store --label='Anytype API' service anytype-api
printf '%s\n' 'Key accepted by Anytype and stored in GNOME Keyring.'
