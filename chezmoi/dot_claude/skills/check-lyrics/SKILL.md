---
name: check-lyrics
description: Look for synced (LRC) lyrics for tracks in the ~/Music CD library that only have plain lyrics (a .txt sidecar) or none, and write a found version only after the user confirms. Use when the user asks to check, fix or double-check plain or missing lyrics, or runs /check-lyrics, optionally with a beets query such as 'albumartist:Blood Red Shoes'.
---

# Check plain lyrics

The library in `~/Music` is managed by beets (see `docs/music.md` in the
dotfiles repo). Every track has its lyrics embedded in the FLAC `LYRICS` tag,
and `music-lrc` mirrors them next to the track: `.lrc` for synced lyrics,
`.txt` for plain ones. `rip-cd` already tries LRCLIB and lrcmux once; this
skill is the second opinion for what is left.

Never change a file before the user has confirmed the specific candidate.

## 1. Find the tracks

Scope: the beets query the user gave, or the whole library.

- Plain lyrics: every `*.txt` next to a `.flac` in `~/Music` (skip hidden
  folders such as `.rip-staging`). With a query, list the album folders with
  `beet ls -a -f '$path' QUERY` and look only there.
- No lyrics at all: `beet ls -f '$path' QUERY '^lyrics::.'`. beets marks
  instrumentals with `lyrics_instrumental`; skip tracks where
  `beet ls -f '$lyrics_instrumental' path:FILE` prints `True` or `1`. Ask
  before spending time on tracks without lyrics, since many are instrumental.

For each track read `beet ls -f '$artist|$title|$album|$length' path:FILE`.
Report the list first: how many tracks, per album.

## 2. Search

Use `curl` with `--user-agent 'check-lyrics/1.0'` and at most one request
per second per service.

- LRCLIB exact: `https://lrclib.net/api/get?artist_name=…&track_name=…&album_name=…&duration=SECONDS`
- LRCLIB search: `https://lrclib.net/api/search?artist_name=…&track_name=…`
  (look at every result, not only the first, for a non-empty `syncedLyrics`)
- lrcmux: `https://api.lrcmux.dev/get?artist=…&title=…&album=…&duration=SECONDS&format=lrc&level=line`

When the plain names find nothing, try variants: the title without
bracketed suffixes (`(Remastered 2011)`, `- Album Version`, `(feat. …)`),
without punctuation, the artist without "The", the first artist of a
collaboration, and the title as printed on another edition of the album.

## 3. Judge each candidate

Accept a candidate only when all hold:

- timestamps rise and the last one lies between about 60 % of the track
  length and the length plus 5 seconds;
- the words match the existing plain lyrics (when there are any): compare
  the lines without timestamps and give a rough match percentage; a
  different song or a live version shows up here;
- it is lyrics, not a placeholder ("instrumental", "lyrics not available").

Show the user, per track: source, match percentage, the duration check, and
the first three timestamped lines. Recommend one candidate per track, or
say that none is good enough.

## 4. Write after confirmation

For each candidate the user approves, save it to a temporary file and let
beets write it, so the database, the FLAC tag and the sidecar stay in step
(beets' hook runs `music-lrc`, which writes the `.lrc` and removes the old
`.txt`):

```sh
beet modify -y path:"$file" lyrics="$(cat "$candidate")"
```

Check afterwards that the `.lrc` exists and the `.txt` is gone, and tell the
user to push the changes with `music-sync`.

## 5. When nothing is found

Say so per track. As a last resort, plain lyrics can be aligned to the audio
with a forced-alignment tool (stable-ts or WhisperX, both Python packages
outside the official repositories; quality drops with loud guitars). Only
describe this option; do not install anything without the user's explicit
go-ahead, and follow the dotfiles rule that packages are recorded in
`packages/` first.
