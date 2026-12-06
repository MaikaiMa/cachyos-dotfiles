# ADR-0034: Rip CDs with whipper and beets into a local library synced to Proton Drive

- Status: Accepted
- Date: 2026-12-06

## Context

The music CDs are being digitised with a USB CD drive. The existing
collection lives on Proton Drive at `proton:Music/CD`: 60 albums, 762 FLAC
files, about 20 GB, laid out as `Artist/Album (Year)/NN - Title.flac`, with a
`cover.jpg` and `.lrc` lyrics per album and no MusicBrainz IDs. New rips must
match that layout and add MusicBrainz tags, cover art, synced lyrics, and a
small, consistent set of genres.

The GUI tools that cover the same ground (MusicBrainz Picard for tags,
LRCGET for lyrics, and a ripper such as Sound Juicer) were tried. They fit
poorly in the desktop, need one window per step, and cannot be chained into a
single unattended run. Switching between a terminal and three applications
per CD was the main friction.

The Proton Drive mount on `~/ProtonDrive` (ADR-0033) is not usable as a
working directory for tagging: reading one file through it took about 50
seconds, and a tagger reads and rewrites every file of an album several
times.

## Decision

### Toolchain

Use two terminal tools from the official repositories, glued together by the
managed helper `rip-cd`:

- **whipper** rips: secure ripping through cdparanoia, AccurateRip
  verification, FLAC output, and a MusicBrainz disc-ID lookup that already
  writes the release ID into the files.
- **beets** tags and files the result: the `musicbrainz` autotagger,
  `fetchart` and `embedart` for a JPEG cover embedded in the files (Amended
  2026-12-06: no `cover.jpg` in the folder, `rip-cd --cover` replaces a
  cover; the Cover Art Archive before Apple Music, because beets' iTunes
  source takes another album's cover when Apple lacks the release),
  `lyrics` for synced lyrics from LRCLIB embedded in the files, and
  `replaygain` with the `metaflac` backend. A second lyrics pass on lrcmux
  fills in synced lyrics where LRCLIB only had plain text.
- **Genres** are suggested by the managed helper `music-genre` from the
  MusicBrainz release-group genres, mapped onto an own whitelist and
  canonical tree, and set after confirmation. (Amended 2026-12-06: the
  first version used beets' `lastgenre`, but Last.fm now refuses its API
  key, and automatic picks broke the family-first genre rules.)

beets only asks when its match is not strong. A disc that MusicBrainz cannot
identify from its table of contents is matched by barcode instead: `rip-cd
--barcode` looks the barcode up in the MusicBrainz web service and hands the
release ID to both tools, because the beets prompt itself can only search by
artist and album or take a release ID.

beets 2.14 embeds lyrics but cannot write sidecars, and the main player (a
FiiO DAP) may only read sidecars. The managed helper `music-lrc` therefore
exports the embedded lyrics next to each track, run by beets' `hook` plugin:
on `after_write` it writes synced lyrics to `<track>.lrc` and plain lyrics to
`<track>.txt`, the convention of the existing collection, so a player never
mistakes plain text for a synced file. On `item_moved` and `item_copied` it
moves or copies the sidecars with the track, so a rename in beets does not
orphan them. A sidecar that differs and is newer than its track is treated as
a hand edit and kept.

A track whipper cannot read on a damaged disc is not left to a best guess.
(Amended 2026-12-06: `rip-cd --keep-going` rips the rest and stops before
the import; `rip-repair` reads the skipped tracks again with cd-paranoia,
keeps per sample what most reads agree on, and verifies the whole disc
against the CUETools database (CTDB), repairing it from CTDB's parity data
when it differs. The track is kept only when CTDB confirms the disc with at
least two rips and every track whipper read stays bit for bit the same.
CUETools itself is Windows-only; `ctdb-cli` from the AUR builds its
libraries for .NET, and the per-sample vote needs `python-numpy`.)

whipper's configuration is not managed. whipper rewrites `whipper.conf`
itself when `whipper offset find` and `whipper drive analyze` store the drive
offset and cache behaviour, which are machine-specific. `rip-cd` passes every
other setting on the command line, so the file only holds drive data.

### Library location and sync

The beets library lives locally in `~/Music`; beets imports, tags and
moves files only there. `~/Music` holds nothing but this library, with no
`CD/` or `FLAC/` level: those folders exist only on Drive, and ripped CDs go
to `proton:Music/CD`, never to `proton:Music/FLAC`. (Amended 2026-12-06:
the first version used `~/Music/CD` locally.) The library database stays in beets' default place,
`~/.config/beets/library.db`, outside the synced tree.

The managed helper `music-sync` pushes `~/Music` to `proton:Music/CD`
with `rclone copy --checksum`. Copy never deletes a remote file, so an
incomplete local tree, a typo, or a re-tag that renames a folder can at worst
leave a stale copy behind on Drive. `--checksum` is needed because Proton
Drive does not store modification times and a tag edit inside FLAC padding
keeps the file size the same, so rclone's default size check would miss it;
both sides support SHA-1.

Removing remote files is a separate, explicit `music-sync --mirror`: it runs
`rclone sync` as a dry run first, lists what would be deleted, asks for a
typed confirmation, and moves deleted files to a dated folder under
`proton:Music/.deleted` instead of destroying them. (Amended 2026-12-06: it
only deletes inside album folders that exist locally, so albums that live
only on Drive are safe while the library is incomplete.)

### Rip status and logs

`rip-cd` records whipper's AccurateRip result per track in the FLAC tags
(`RIP_STATUS`, `RIP_CONFIDENCE`, `RIP_DATE`, `RIP_LOG`) through the
managed helper `music-riptag`, before beets moves the files; beets keeps
unknown tags when it rewrites a file. The tags make the status travel with
the music, so questionable tracks can be found later on any device without
the logs. The logs themselves are archived in `~/.local/state/rip-cd/logs`
and `music-sync` copies them, never deletes them, to `proton:Music/.riplogs`,
a hidden folder like `.deleted` that stays out of `Music/CD` and off the
player. (Added 2026-12-06.)

## Consequences

- One command per CD: `rip-cd`, then `music-sync` when convenient.
- Lyrics exist twice, in the tags and in a sidecar. The tags are the source:
  every time beets writes a track, its sidecar is rewritten from them, which
  replaces an older sidecar with different lyrics. A sidecar of the other
  kind (a `.txt` after lyrics became synced) is left in place, and removing
  the lyrics from the tags leaves the sidecar.
- The local disk holds the full library (20 GB today), and Proton Drive is
  its copy, not its source. Changes made on Drive directly are not pulled
  back.
- `rip-cd` stops while the genre whitelist or canonical tree is missing,
  because `music-genre` needs both; they are deployed with the beets
  configuration.
- LRCLIB, lrcmux, the Cover Art Archive and MusicBrainz are queried during
  import; without a network the import stops at the prompt or leaves fields
  empty.
- `music-sync` hashes the whole local library on every run, which costs
  about a minute of disk reads at the current size.
- The existing 60 albums are not in the beets library yet. Bringing them in
  means copying them to `~/Music` and importing them with beets, which
  may rename folders; `--mirror` does not clean up a renamed album folder.
- The drive offset must be found once per drive before the first rip.

## Alternatives considered

- **Picard, LRCGET and a GUI ripper**: good matching and previews, but one
  application per step, no chaining, and a poor fit in the desktop. Rejected.
- **abcde or cyanrip instead of whipper**: abcde has no AccurateRip check;
  cyanrip is only in the AUR. whipper is official and verifies rips.
- **Tagging on the Proton Drive mount**: too slow to be usable (about 50 s
  per file read). Rejected.
- **`rclone sync` by default**: keeps Drive an exact mirror, but deletes
  remote files whenever the local tree is incomplete or renamed. Rejected as
  the default; kept behind `--mirror` with a dry run, a confirmation and a
  backup folder.
- **`rclone bisync`**: two-way sync is not needed while all edits happen
  locally, and it adds state that can stall on conflicts.
