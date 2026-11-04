# ADR-0030: Manage online accounts with the standalone app and route its notification

- Status: Accepted
- Date: 2026-11-04
- Amends: [ADR-0010](ADR-0010-adopt-hylki-as-mail-client-via-flatpak.md)
  (`gnome-control-center` leaves the official manifest; everything else in
  that ADR stands) and [ADR-0023](ADR-0023-own-the-greeter-session-list-and-hand-steam-over-to-niri.md)
  (its reason to keep `gnome-control-center`, and with it `gnome-session`,
  no longer holds; the session list is unaffected)

## Context

Hylki imports Google accounts from GNOME Online Accounts (ADR-0010). That ADR
recorded `gnome-control-center` as the only user interface that can add such
an account, and `docs/mail.md` documented starting it as
`env XDG_CURRENT_DESKTOP=GNOME gnome-control-center online-accounts`, because
GNOME Settings exits at once when `XDG_CURRENT_DESKTOP` is not GNOME.

The workaround covers only a manual start. When a Google token expires,
`goa-daemon` sends an "Account Action Required" notification whose default
action makes goa-daemon ask `org.gnome.Settings` over D-Bus to open its
`online-accounts` panel. D-Bus activation starts GNOME Settings with the
session's real desktop name, so it exits and the click does nothing. The bar
is the notification daemon of the session (ADR-0028) and invokes the action
correctly; the failure is on the receiving side.

Arch extra ships `gnome-online-accounts-gtk` (from the Linux Mint x-apps
project): the same GNOME Online Accounts panel as a standalone GTK4 app,
without the GNOME-only check. GNOME Settings is explicitly installed, required
by no other package, and none of its other panels work under Niri.

## Decision

1. Replace `gnome-control-center` with `gnome-online-accounts-gtk` in
   `packages/pacman.txt`. Accounts are added and re-authorised there, from the
   launcher or `gnome-online-accounts-gtk`; the fake-desktop command is gone
   from the documentation.
2. The bar's notification service keeps a small, explicit table of default
   actions it runs itself, keyed by the sender's `desktop-entry` hint, since
   the app name arrives translated ("Online Accounts")
   (`Notifications.defaultActionOverrides`). Its only entry maps
   `org.gnome.goa-daemon` to `gnome-online-accounts-gtk`. For such a
   notification, "Open" starts that command instead of invoking the sender's
   action, and the notification is dismissed as the sender's own launch would
   have done. Other senders are untouched.

## Consequences

- The notification click opens the right panel; re-authorising an account is
  "Open", then the browser sign-in.
- The table is a named exception, not a generic hook: goa-daemon hardcodes the
  GNOME Settings target, so nothing short of a fake `org.gnome.Settings` D-Bus
  service could redirect it at the source. New entries need a reason in this
  ADR.
- GNOME Settings leaves the machine; the one panel it served is covered.
- `gnome-online-accounts-gtk` is maintained by Linux Mint and tracks GNOME
  Online Accounts releases a little behind GNOME; the panel it shows is the
  upstream one.

## Alternatives considered

- **A user D-Bus service override for `org.gnome.Settings`** whose Exec sets
  `XDG_CURRENT_DESKTOP=GNOME`: makes the click and the launcher entry work
  natively, but keeps the whole of GNOME Settings installed for one panel and
  bakes the fake desktop name in permanently.
- **Setting `XDG_CURRENT_DESKTOP` to `niri:GNOME` session-wide:** changes
  portal and application behaviour everywhere for one app.
- **A generic "launch command per app" hook in the bar:** more than the one
  known case needs, and it would hide sender-side bugs.
