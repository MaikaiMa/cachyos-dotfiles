# Anytype

[Anytype](https://anytype.io) holds the household administration, including
the CD collection, until something better replaces it. Besides its own
interface it can be read and changed from a terminal with `anytype-cd` and
from Claude through the official MCP server. Both talk to the local API of the
running desktop app on `127.0.0.1:31009`; see
[ADR-0035](adr/ADR-0035-use-anytype-through-its-local-api-for-the-cd-collection.md).

The app must be open and logged in for either to work. Nothing runs in the
background.

## Setup

1. Install the app. `anytype-bin` in the AUR installs upstream's AppImage:

   ```fish
   paru -S anytype-bin
   ```

2. Start Anytype and log in with the account key, so the existing spaces
   sync in.
3. Create an API key in the app: App Settings, API Keys, Create new. Leave
   it unrestricted: a key limited to chosen spaces is refused by the `/v1`
   API these helpers use, with a 403 that names the space grant (ADR-0035).
   Store it in GNOME Keyring; the script checks it against the running app
   first and never prints or saves it anywhere else:

   ```fish
   ./scripts/set-anytype-key.sh
   ```

4. After chezmoi has deployed `anytype-cd` and `anytype-mcp` to
   `~/.local/bin`, choose the space and type of the collection. The names
   below are examples; `anytype-cd spaces` and `anytype-cd types` show the
   real ones:

   ```fish
   anytype-cd spaces
   ```

   ```fish
   anytype-cd types Household
   ```

   ```fish
   anytype-cd use Household CD
   ```

5. Register the MCP server in Claude Code for every project. The wrapper
   reads the key from the keyring at start, so `~/.claude.json` only holds
   the wrapper's path:

   ```fish
   claude mcp add --scope user anytype -- ~/.local/bin/anytype-mcp
   ```

   ```fish
   claude mcp list
   ```

## Opening the app

`Mod3+N` (Caps+N, for notes) focuses the Anytype window or starts it. It
opens on the `inbox` workspace, next to mail, where much of the household
administration arrives.

## Use from the terminal

`anytype-cd schema` shows the chosen type's properties with their key and
format. `add` takes those keys:

```fish
anytype-cd schema
```

```fish
anytype-cd add 'OK Computer' artist=Radiohead year=1997 'genre=Alternative Rock, Art Rock'
```

Values are built from the property format: numbers must be numbers, dates
are `YYYY-MM-DD`, checkboxes `true` or `false`, a select takes a tag name and
a multi-select comma-separated tag names (case is ignored). A tag that does
not exist yet stops the command with the existing tags listed; `--new-tags`
creates it instead. An item whose name already exists is refused unless
`--force` is given, so running the same `add` twice does not create
duplicates. An objects property, such as a person, takes comma-separated
member names of the space or object ids.

New items start from the type's template, so they get the same icon and
page blocks as items made in the app. With several templates on the type,
`add` stops and lists them; put the chosen one in the config as
`template=ID`. A files property takes the path of one file, for example a
cover:

```fish
anytype-cd add 'Mad Season' artiest='Matchbox Twenty' op_naam_van=Maikel 'afbeelding=Muziek - Matchbox Twenty - Mad Season.jpg'
```

The file is uploaded under its own file name, and an image is also embedded
at the end of the page. Uploading and embedding use the `/v2` API, because
`/v1` has no upload and can only replace a whole page body; see ADR-0035.

`list` prints every item as one JSON object per line, with the type's
properties flattened to plain values, for `jq` or for comparing with the
beets library:

```fish
anytype-cd list | jq -r '[.artist, .name] | @tsv' | sort
```

Writes are rate limited by Anytype to one a second with a burst of 60;
`anytype-cd` waits and retries when it is throttled.

## Use from Claude

With the MCP server registered, a Claude Code session can search, read,
create and update objects in every space, for example "add these five CDs to
the CD collection in Anytype" or "which CDs in Anytype have no genre". The
server is the official `@anyproto/anytype-mcp`, run through `npx` at the
version pinned in `anytype-mcp`.

## Upgrades

`anytype-mcp` pins both the npm package version and the `Anytype-Version`
API header; `anytype-cd` and `scripts/set-anytype-key.sh` pin the same API
version. Upgrade them together after checking the
[API changelog](https://developers.anytype.io), then run
`tests/anytype-cd.sh`. The app itself updates through `paru`.

## Machine-local state

The API key lives in GNOME Keyring under `service anytype-api`; replace it by
running `scripts/set-anytype-key.sh` again, and revoke old keys in the app.
The chosen space and type are in `~/.config/anytype-cd/config`, and the MCP
registration in `~/.claude.json`. None of these are managed or committed.
The API listens on localhost only; never expose port 31009.

## Later

Anytype is meant to receive the CD collection, not to own it: the beets
library ([docs/music.md](music.md)) is expected to become the source of
truth, with a one-way sync into Anytype after each rip. That sync, and moving
the older albums into beets, are still to be designed.
