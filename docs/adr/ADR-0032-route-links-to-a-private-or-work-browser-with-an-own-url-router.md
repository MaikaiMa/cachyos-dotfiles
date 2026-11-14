# ADR-0032: Route links to a private or work browser with an own URL router

- Status: Accepted
- Date: 2026-11-14

## Context

Private and work are being split on this machine:
[ADR-0031](ADR-0031-use-proton-pass-for-private-secrets-and-the-ssh-agent.md)
moved private secrets to Proton Pass and kept 1Password for work. Browsers
should follow: a private browser and a work browser, each with its own
extensions, bookmarks and password manager, the way macOS does it with OpenIn.
Zen's containers and Spaces separate history but share extensions, settings
and bookmarks, so they do not give that split.

A link opened outside a browser (mail, chat, terminal, a login started by
Claude Code) must land in the right one without a prompt, and which browser
plays which role must be easy to change. On Linux nearly every such link goes
through one place: the `x-scheme-handler/http` and `https` default in
`mimeapps.list`. `xdg-open` reads it (on Niri through its generic path), the
OpenURI portal honours it without a chooser for web links, and command-line
tools such as `gh` and Python's `webbrowser` read `$BROWSER` first. Programs
that start a browser binary themselves bypass all of this.

Existing routers were compared on 2026-11-14. Switchyard routes by rule
without a prompt and passes the Wayland activation token on, but ships only as
a Flatpak that starts host browsers through `flatpak-spawn --host`.
Linkquisition shows a picker when no rule matches and strips the activation
token. Junction and Braus only prompt, Bowser needs GNOME Shell, and the
remaining tools (Silo, Browsers, browser-proxy) are young single-author
projects with unverified Zen support. All of them depend on one maintainer.

## Decision

Make an own POSIX `sh` script, `~/.local/bin/url-router`, the default handler
for `http` and `https`, through a hidden `url-router.desktop`, and point
`$BROWSER` at it from `environment.d`. `text/html`, local files and other
schemes stay with Zen.

The router knows two roles, private and work. `~/.config/url-router/browsers`
gives each role one command line, so a browser profile is just another command
(`zen-bin -P Work`) and switching browsers changes one line.
`~/.config/url-router/rules` lists `role pattern` lines matched against the
link's host and path: a bare domain covers its subdomains, other patterns are
shell globs whose part before the first `/` matches only the host and the rest
only the path, and a role prefixed with `re:` takes an extended regular
expression. The router reads a link the way a browser does (backslash as
slash, tabs and line breaks removed), so a crafted link cannot show the router
one host and the browser another. The first matching rule wins, and a link without a match
opens in the private browser. Both files are machine-local and created once
from a starter version: the rules will name client domains, which stay out of
the repository.

The router executes the browser directly with the inherited environment, so
the Wayland activation token reaches it, and never passes the link through a
shell. Its desktop entry sets `StartupNotify=true`, because GIO only creates
an activation token for entries that ask for one. Management commands in Vicinae (add a rule for the active tab, list and
remove rules, choose a browser per role) follow as a separate step; the files
stay hand-editable.

## Consequences

- Links from other applications open in the private or work browser by rule.
  Links clicked inside a browser stay in that browser.
- Until a work browser is configured, work links open in the private browser
  with a notification.
- There is no picker when clicking a link: Wayland gives an application no
  way to read held modifier keys without input-device access, which is not
  granted for this.
- Programs that start a browser binary directly are not routed.
- A test of two Zen profiles on 2026-11-14 showed that a link sent with
  `-profile <path>` reaches the running instance of that profile, not the
  default one. `-P <name>` was not tested with two instances.
- The router is maintained here, with tests for host and pattern matching.
  Rolling back is setting `zen.desktop` again for `http` and `https` in
  `mimeapps.list`.

## Alternatives considered

- **Switchyard:** the strongest existing tool, but Flatpak-only with a wide
  sandbox escape, and another project to track.
- **Linkquisition:** prompts on unmatched links and drops the activation token,
  so the browser window may not be raised on Niri.
- **Zen containers or Spaces:** keep one set of extensions, settings and
  bookmarks for both roles.
- **Routing inside the Raindrop launcher only:** leaves every link from other
  applications, including logins started from a terminal, on the default
  browser.

## Update 2026-11-14

The work role uses Google Chrome (AUR `google-chrome`), because work runs on
Google Workspace; the private role stays Zen. The starter `browsers` file
names both, so a new machine routes work links to Chrome from the start. The
choice remains one line per machine, changed with Choose Browser.
