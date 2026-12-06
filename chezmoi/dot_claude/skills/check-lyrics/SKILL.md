---
name: check-lyrics
description: Look for synced (LRC) lyrics for tracks in the ~/Music CD library that only have plain lyrics (a .txt sidecar), none, or synced lyrics whose timing does not fit the audio, and write a found version, or plain lyrics timed from the audio, only after the user confirms. Use when the user asks to check, fix or double-check plain, missing or badly timed lyrics, or runs /check-lyrics, optionally with a beets query such as 'albumartist:Blood Red Shoes'.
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
- Badly timed synced lyrics: with a query, also run `music-lrc-check` on
  each album folder. Tracks it reports as `off` get the same search as
  plain ones, and their current `.lrc` counts as the plain words to compare
  against; when nothing better turns up, `music-lrc-align --retime FILE`
  re-times their own words from the audio (step 5). Ask before checking the
  whole library: it takes 5 to 15 seconds per track.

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
- it is lyrics, not a placeholder ("instrumental", "lyrics not available");
- the timing fits the audio: save the candidate to a temporary file and run
  `music-lrc-check --lrc "$candidate" "$file"` (5 to 15 seconds per track).
  Exit 0 (`fits`) passes; exit 1 (`off`) rejects the candidate, because it
  was timed against another recording; exit 2 (`unsure`, whisper heard too
  few lines) passes only when every other check holds, and say so. Run the
  candidates of one track one after another, not in parallel.

Show the user, per track: source, match percentage, the duration check, the
`music-lrc-check` line, and the first three timestamped lines. Recommend one
candidate per track, or say that none is good enough.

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

Say so per track. For tracks with plain lyrics, offer to time those lyrics
from the audio with `music-lrc-align FILE`, and for tracks whose synced
lyrics are `off` with `music-lrc-align --retime FILE` (about 30 seconds per
track; run
tracks one after another). It saves the result to
`~/.cache/music-lrc-align/ARTIST/ALBUM/TRACK.lrc` and reports `good` or
`rough`. Show the verdict and the first three timestamped lines, and say
that a rough result has lines that are only guessed. Only after the user
approves a track, store it with the same command plus `--write` (add
`--force` for an approved rough result); it writes through `beet modify`
and keeps the plain or old synced lyrics in the cache folder. Check afterwards that the
`.lrc` exists and the `.txt` is gone, and tell the user to run `music-sync`.
