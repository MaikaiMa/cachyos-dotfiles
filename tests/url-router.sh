#!/bin/sh
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
router=$repo_root/chezmoi/dot_local/bin/executable_url-router
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

config=$test_dir/config
fake_bin=$test_dir/bin
calls=$test_dir/calls
mkdir -p "$config" "$fake_bin"

cat >"$config/rules" <<'EOF'
# comment
private  github.com/me/*
work     github.com/*
work     example.com
work     *.atlassian.net/browse/ABC-*
re:work  ^portal\.example\.org/(admin|ops)/
private  open.example.net
work     search.example.net/*
work     *.Upper.net
work     www.globby.com/*  trailing words are ignored
EOF

failures=0
expect_role() {
	actual=$(URL_ROUTER_CONFIG_DIR=$config sh "$router" --role "$1")
	if [ "$actual" != "$2" ]; then
		printf 'url-router: %s gave %s, expected %s\n' "$1" "$actual" "$2" >&2
		failures=$((failures + 1))
	fi
}

expect_role 'https://example.com/' work
expect_role 'https://login.EXAMPLE.com:8443/path?x=1' work
expect_role 'https://www.example.com' work
expect_role 'https://user:secret@example.com/a' work
expect_role 'https://notexample.com/' private
expect_role 'https://example.com.evil.net/' private
expect_role 'https://github.com/me/dotfiles' private
expect_role 'https://github.com/me' private
expect_role 'https://github.com/me?tab=repositories' private
expect_role 'https://github.com/meadow' work
expect_role 'https://github.com/other/repo' work
expect_role 'https://acme.atlassian.net/browse/ABC-12' work
expect_role 'https://acme.atlassian.net/browse/XYZ-12' private
expect_role 'https://portal.example.org/admin/users' work
expect_role 'https://portal.example.org/public' private
expect_role 'HTTP://Example.COM' work
expect_role 'https://example.com#frag' work
expect_role 'https://[::1]:8080/' private
expect_role 'file:///home/user/page.html' private
expect_role 'mailto:someone@example.com' private
expect_role 'example.com' private
expect_role 'https://' private
expect_role 'https://evil.com/x.atlassian.net/browse/ABC-1' private
expect_role 'https://evil.com?x.atlassian.net/browse/ABC-1' private
expect_role 'https://evil.com\@example.com/' private
expect_role 'https://example.com\@evil.com/' work
expect_role "$(printf 'https://evil.com/\nportal.example.org/admin/')" private
expect_role 'https://example.com./' work
expect_role 'https://search.example.net?q=1' work
expect_role 'https://foo.UPPER.net/' work
expect_role 'https://www.globby.com/a' work

# A missing rules file routes everything to private.
missing=$(URL_ROUTER_CONFIG_DIR=$test_dir/none sh "$router" --role 'https://example.com/')
[ "$missing" = private ] || {
	printf '%s\n' 'url-router: a missing rules file did not give private' >&2
	failures=$((failures + 1))
}

# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'printf "%s|" "$0" "$@" >> "$CALLS_FILE"; printf "\n" >> "$CALLS_FILE"' >"$fake_bin/browser"
chmod +x "$fake_bin/browser"
printf 'private=%s --private-flag\nwork=%s -P Work\n' "$fake_bin/browser" "$fake_bin/browser" >"$config/browsers"

run_router() {
	CALLS_FILE=$calls URL_ROUTER_CONFIG_DIR=$config PATH=$fake_bin:$PATH sh "$router" "$1"
}

: >"$calls"
# The literal $( must reach the browser unexpanded.
# shellcheck disable=SC2016
run_router 'https://example.com/a b?q=$(touch x)'
expected="$fake_bin/browser|-P|Work|https://example.com/a b?q=\$(touch x)|"
if [ "$(cat "$calls")" != "$expected" ]; then
	printf 'url-router: work launch was %s\n' "$(cat "$calls")" >&2
	failures=$((failures + 1))
fi

: >"$calls"
run_router 'https://elsewhere.net/'
if [ "$(cat "$calls")" != "$fake_bin/browser|--private-flag|https://elsewhere.net/|" ]; then
	printf 'url-router: private launch was %s\n' "$(cat "$calls")" >&2
	failures=$((failures + 1))
fi

# Without a work browser a work link falls back to private.
printf 'private=%s\n' "$fake_bin/browser" >"$config/browsers"
: >"$calls"
run_router 'https://example.com/' 2>/dev/null
if [ "$(cat "$calls")" != "$fake_bin/browser|https://example.com/|" ]; then
	printf 'url-router: work fallback was %s\n' "$(cat "$calls")" >&2
	failures=$((failures + 1))
fi

# A tab-separated command keeps an argument with spaces whole.
printf 'private=%s\t-profile\t%s\n' "$fake_bin/browser" "/profiles/abc.Default (release)" >"$config/browsers"
: >"$calls"
run_router 'https://elsewhere.net/'
if [ "$(cat "$calls")" != "$fake_bin/browser|-profile|/profiles/abc.Default (release)|https://elsewhere.net/|" ]; then
	printf 'url-router: tab-separated launch was %s\n' "$(cat "$calls")" >&2
	failures=$((failures + 1))
fi

# --as opens in the given role regardless of the rules.
printf 'private=%s --private-flag\nwork=%s -P Work\n' "$fake_bin/browser" "$fake_bin/browser" >"$config/browsers"
: >"$calls"
CALLS_FILE=$calls URL_ROUTER_CONFIG_DIR=$config sh "$router" --as work 'https://elsewhere.net/'
if [ "$(cat "$calls")" != "$fake_bin/browser|-P|Work|https://elsewhere.net/|" ]; then
	printf 'url-router: --as work launch was %s\n' "$(cat "$calls")" >&2
	failures=$((failures + 1))
fi
: >"$calls"
CALLS_FILE=$calls URL_ROUTER_CONFIG_DIR=$config sh "$router" --as private 'https://example.com/'
if [ "$(cat "$calls")" != "$fake_bin/browser|--private-flag|https://example.com/|" ]; then
	printf 'url-router: --as private launch was %s\n' "$(cat "$calls")" >&2
	failures=$((failures + 1))
fi
if CALLS_FILE=$calls URL_ROUTER_CONFIG_DIR=$config sh "$router" --as other 'https://example.com/' 2>/dev/null; then
	printf '%s\n' 'url-router: an unknown --as role was accepted' >&2
	failures=$((failures + 1))
fi

# A link that looks like an option is refused.
printf 'private=%s\n' "$fake_bin/browser" >"$config/browsers"
: >"$calls"
if run_router '--new-instance' 2>/dev/null || [ -s "$calls" ]; then
	printf '%s\n' 'url-router: a link starting with - was not refused' >&2
	failures=$((failures + 1))
fi

# A router or xdg-open as browser would loop and is refused.
printf 'private=xdg-open\n' >"$config/browsers"
if run_router 'https://elsewhere.net/' 2>/dev/null; then
	printf '%s\n' 'url-router: xdg-open as browser was not refused' >&2
	failures=$((failures + 1))
fi

if [ "$failures" -ne 0 ]; then
	exit 1
fi
printf '%s\n' 'url-router tests passed.'
