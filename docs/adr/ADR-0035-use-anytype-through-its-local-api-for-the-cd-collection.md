# ADR-0035: Use Anytype through its local API for the CD collection

- Status: Accepted
- Date: 2026-12-06

## Context

The household administration, including the CD collection, lives in Anytype.
Anytype is a stopgap: it will be replaced by something better, but until then
it has to run here, and it must be possible to add and change items from a
terminal and from Claude instead of only through its interface.

Anytype 0.57 (November 2026) offers three programmatic routes:

- The desktop app serves a REST API on `127.0.0.1:31009`, authenticated with
  an API key created in the app (App Settings, API Keys) and versioned by
  date through an `Anytype-Version` header (stable: `2025-11-08`). It can
  list spaces, types and properties, and create and search objects of any
  type, including custom ones. Writes are rate limited to one per second with
  a burst of 60.
- The official MCP server `@anyproto/anytype-mcp` (npm) exposes that same API
  as tools for an AI client.
- The headless `anytype-cli` embeds the Anytype core so the API runs without
  the desktop app. It is at 0.5, installs through `curl | bash`, and needs a
  separate bot account invited into every space.

Packaging: Anytype is not in the official repositories. The AUR package
`anytype-bin` installs upstream's own AppImage from the anytype-ts GitHub
releases, pinned by checksum. Flathub also carries it, but under ADR-0010
Flatpak is only for software without an official or AUR package.

## Decision

- Install the desktop app from the AUR (`anytype-bin`), recorded in
  `packages/aur.txt`.
- Use the desktop app's local API as the only integration surface. Do not
  adopt `anytype-cli` while it is 0.x and needs a bot account; the cost is
  that the app must run and be logged in for any automation.
- Use an API key without a space grant. Anytype can limit a key to chosen
  spaces, but `/v1` refuses such a key with 403 and only the redesigned
  `/v2` honours it; `/v2` is still a draft specification (December 2026).
  Least privilege is given up until `/v1` is deprecated, at which point the
  helpers move to `/v2` with a key limited to the collection's space.
- Keep the API key in GNOME Keyring (`service anytype-api`), like other
  application tokens (ADR-0012). `scripts/set-anytype-key.sh` checks the key
  against the API before storing it. The key is never written to a file, the
  repository, or `~/.claude.json`, and never passed as a command argument.
- For AI access, register the official MCP server in Claude Code at user
  scope through the managed wrapper `anytype-mcp`, which reads the key from
  the keyring at start and runs a pinned version of the npm package.
- For the terminal, the managed helper `anytype-cd` talks to the API with
  `curl` and `jq`. It is schema-driven: it reads the configured type's
  properties from Anytype and builds values by their format, so it works
  with the collection as it exists instead of imposing a schema. Items are
  created from the type's template, as the app does; without it a page has
  the properties set but none of the blocks that show them. The chosen
  space and type are machine-local configuration, not managed.
- Use `/v2` for exactly two calls `/v1` lacks: uploading a file
  (`POST /v2/spaces/{space}/files`) and appending its image block to the new
  page (`PATCH` with `insert_blocks`). `/v1` has no upload, and its update
  replaces the whole body, which would drop the template's blocks. Everything
  else stays on `/v1` while `/v2` is a draft.

## Consequences

- Automation fails clearly when the app is closed or locked; nothing runs in
  the background.
- The MCP package is pinned; upgrading it is a deliberate one-line change,
  and the API version header is pinned with it in both helpers.
- The API is local only. Exposing port 31009 would expose every space to
  whoever holds the key.
- Because Anytype is temporary, nothing else should depend on its data
  model. The CD collection's long-term source of truth is expected to be the
  beets library (ADR-0034), with Anytype receiving a one-way sync; that sync
  and the migration of older albums into beets are not part of this
  decision.
