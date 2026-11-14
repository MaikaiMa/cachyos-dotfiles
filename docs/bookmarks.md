# Bookmarks: the Raindrop.io launcher

Bookmarks live in [Raindrop.io](https://raindrop.io), so they are the same in
every browser and on every machine. `Mod+Ctrl+Space` opens the repository's
own Vicinae extension `extensions/vicinae-raindrop`, built by
`scripts/build-vicinae-extensions.sh`. It searches every bookmark and opens it
through the URL router, so a bookmark lands in the private or work browser by
the same rules as any other link ([docs/browsers.md](browsers.md),
ADR-0032).

## Setup

1. Install the desktop app from the AUR if you want it for managing
   bookmarks; the launcher does not need it. The package `raindrop`
   repackages the official `.deb` and is recorded in `packages/aur.txt`.

   ```fish
   paru -S raindrop
   ```

2. Install the Raindrop.io add-on in each browser to save bookmarks. That is
   browser state, not repository state.
3. Create a token: at app.raindrop.io open Settings, Integrations, create an
   app and copy its test token. Store it in GNOME Keyring, like the other
   application tokens (ADR-0012), with the script below. It asks for the token
   without echoing it, refuses anything that is not a token, checks it against
   the Raindrop.io API and only then stores it:

   ```fish
   ./scripts/set-raindrop-token.sh
   ```

The token never reaches the repository or Vicinae's settings. Replace it by
running the script again. Plain `secret-tool store` works too, but its prompt
is labelled "Password", which makes it easy to store a login password by
mistake. A token copied to the clipboard also lands in Vicinae's clipboard
history; remove it there.

## Keys

| Key | Action |
| --- | --- |
| `Enter` | Open: a work bookmark in the work browser, any other through the URL router |
| `Shift+Enter` | Open in the private browser |
| `Alt+Enter` | Open in the work browser |
| `Ctrl+X` | Copy the URL |
| `Ctrl+Shift+X` | Copy the title |
| `Ctrl+P` | Show Private, Work or all bookmarks, or one collection |
| `Ctrl+B` | All actions, including Open in Raindrop |
| `Ctrl+R` | Refresh the bookmarks |

## Private and work

The Raindrop.io sidebar groups decide which bookmarks are work: every
collection under the group named in the extension's "Work group" preference
(default `Werk`), including subcollections, is work; everything else,
Unsorted included, is private. This laptop is private first, so the launcher
opens on Private (the "Default on this device" preference). Work bookmarks,
and with them the work-only tags, stay hidden until asked for:

- `Ctrl+P` switches to Work or All, or to one collection; the collections are
  listed under Private and Work.
- While searching in Private, a last row says about how many work bookmarks
  match (a plain word match, while the list itself matches fuzzily); `Enter`
  on it switches to Work with the same search.

When no sidebar group has the configured name, every bookmark counts as
private and a notification says so. Changing the preference refreshes the
list at once.

Hidden is not absent: work bookmarks are fetched and cached on this device
like the others.

The search covers title, domain, collection, tags and URL. Opening in a given
role uses `url-router --as private|work`, so the launcher knows nothing about
browsers: Choose Browser changes them for the launcher too.

## Data

The list opens from Vicinae's cache for this extension. When the last refresh
is older than five minutes it refreshes in the background through the
Raindrop.io API (`api.raindrop.io`); `Ctrl+R` refreshes at once. The window
keeps the API's limit of 120 requests a minute, since a refresh costs one
request per 50 bookmarks. It only re-renders when something changed, and an
action stops a refresh that is still running. The cache holds titles, links,
domains, tags and collection names.

Without a token, or with a rejected one, the launcher shows the setup steps
instead of a list the first time, and a notification with the same steps when
a cached list is shown. A locked keyring or a rate limit gets its own
notification.

The desktop app registers the `rnio` scheme for its own sign-in;
`chezmoi/dot_config/mimeapps.list` keeps that handler so `chezmoi apply` does
not remove it.
