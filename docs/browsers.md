# Browsers and the URL router

Links opened outside a browser go through `url-router`, a small POSIX `sh`
script that is the default handler for `http` and `https`. It opens each link
in the private or the work browser by rule, without a prompt. See
[ADR-0032](adr/ADR-0032-route-links-to-a-private-or-work-browser-with-an-own-url-router.md)
for why an own script and not an existing tool.

## What goes through the router

- `xdg-open`, and with it terminals, scripts and logins started by Claude Code.
- Flatpak applications, through the OpenURI portal, which follows the same
  default, and other applications that open links through GIO.
- Tools that read `$BROWSER` (`gh`, Python's `webbrowser`):
  `environment.d/20-browser.conf` points it at the router.

Links clicked inside a browser stay in that browser, and programs that start a
browser binary themselves are not routed. `text/html`, local files and the
`chrome` scheme stay with Zen.

## Configuration

Both files live in `~/.config/url-router/`. chezmoi creates them once from a
starter version and never overwrites them, so the rules, which name client
domains, stay on this machine.

`browsers` gives each role one command line; the router adds the link as the
last argument. A profile is just another command line. The line is split on
whitespace, so a profile name must not contain spaces.

```text
private=/opt/zen-browser-bin/zen-bin
work=/opt/zen-browser-bin/zen-bin -P Work
```

`rules` holds one `role pattern` line per rule. The pattern is matched against
host and path without the scheme; the host is lower-case and without `www.`.
The first matching rule wins, and a link without a match opens in the private
browser.

```text
# the domain and its subdomains
work     example.com
# a glob on the host, then a glob on the path
work     *.atlassian.net/browse/ABC-*
# an exception above a broader rule
private  github.com/your-name/*
work     github.com/your-org/*
# an extended regular expression on host/path
re:work  ^([a-z]+\.)?example\.org/(portal|admin)/
```

A bare domain covers its subdomains. Otherwise a pattern is split at its first
`/`: the part before it matches the host only and the part after it the path
and query only, so a `*` never reaches from one into the other. A host part
without wildcards then means exactly that host. Patterns are shell globs
(`*`, `?`, `[...]`), the host part is compared in lower case and without
`www.`, and words after the pattern are ignored. A role written as `re:work`
takes an extended regular expression on `host/path`. Changes take effect on
the next link; nothing needs restarting.

The router reads a link the way a browser does: tabs and line breaks are
removed, a backslash counts as a slash, and the host loses its userinfo, port
and trailing dot. A link that starts with `-` is refused, so it can never
reach the browser as an option.

Without a `work=` line, work links open in the private browser with a
notification. Check where a link would go without opening it:

```fish
~/.local/bin/url-router --role https://example.com/
```

## Switching browsers

Change the command on the role's line in `browsers`. The rules, the launcher
and every application follow on the next link. A browser that is not a
Firefox or Chromium derivative may need its own way to pass a profile.

On 2026-11-14 a link sent to Zen with `-profile <path>` reached the running
instance of that profile while the default profile was open too. `-P <name>`
picks the same profile by its name in `profiles.ini`; check once that it
behaves the same before relying on two running Zen profiles.

Zen's own "make Zen the default browser" check would set `zen.desktop` back as
the handler; leave it off in Zen's settings.

## First start and checks

After `chezmoi apply`, the handler is set at once; `$BROWSER` reaches
applications after the next login.

```fish
xdg-settings get default-web-browser
```

It should print `url-router.desktop`. Then open a link from a terminal and
from another application, and once with a rule for the work role, and check
that each window comes to the front.

## Rolling back

Set `zen.desktop` again for `x-scheme-handler/http` and `https` in
`chezmoi/dot_config/mimeapps.list` and remove `20-browser.conf`.
