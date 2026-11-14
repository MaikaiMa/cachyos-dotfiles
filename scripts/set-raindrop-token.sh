#!/bin/sh
# Ask for the Raindrop.io test token, check it against the API, and store it
# in GNOME Keyring for the bookmark launcher (docs/bookmarks.md). The token is
# never echoed, written to disk, or passed as an argument.
set -eu

for tool in secret-tool curl stty; do
	command -v "$tool" >/dev/null 2>&1 || {
		printf 'set-raindrop-token: %s is required but not installed\n' "$tool" >&2
		exit 1
	}
done

[ -t 0 ] || {
	printf '%s\n' 'set-raindrop-token: run this in a terminal' >&2
	exit 1
}

printf 'Paste the Raindrop.io test token (Ctrl+Shift+V in Ghostty), then Enter: '
stty -echo
trap 'stty echo' EXIT
trap 'stty echo; printf "\n"; exit 130' HUP INT TERM
IFS= read -r token || token=
stty echo
trap - EXIT HUP INT TERM
printf '\n'

token=$(printf '%s' "$token" | tr -d '[:space:]')
printf 'Read %s characters.\n' "${#token}"
case $token in
'')
	printf '%s\n' 'set-raindrop-token: nothing was pasted; nothing stored' >&2
	exit 1
	;;
*[!A-Za-z0-9-]*)
	printf '%s\n' 'set-raindrop-token: that is not a token (only letters, digits and dashes); nothing stored' >&2
	exit 1
	;;
esac

# The token goes to curl through a config on stdin, not as an argument that
# other processes could read.
status=$(printf 'header = "Authorization: Bearer %s"\n' "$token" |
	curl -s -o /dev/null -w '%{http_code}' --config - https://api.raindrop.io/rest/v1/user) || status=000
if [ "$status" != 200 ]; then
	printf 'set-raindrop-token: Raindrop.io answered %s; nothing stored\n' "$status" >&2
	exit 1
fi

printf '%s' "$token" | secret-tool store --label='Raindrop.io' service raindrop.io
printf '%s\n' 'Token accepted by Raindrop.io and stored in GNOME Keyring.'
