"""Match lyrics to whisper-cpp word timestamps (docs/music.md).

    align.py check LYRICS.lrc HEARD.json NAME VERBOSE
        Compare the timestamps of synced lyrics with when the words are heard.
        Exit 0 fits, 1 off, 2 unsure.
    align.py make LYRICS.txt AUDIO.wav PROMPTED.json FREE.json NAME
        Write synced lyrics for plain lyrics to stdout and a verdict to stderr.
        Exit 0 good, 1 rough.

PROMPTED.json comes from a whisper run that saw the lyrics as a carried
prompt, FREE.json from one that did not; music-lrc-check and music-lrc-align
run whisper-cli and call this module.
"""

import difflib
import json
import os
import re
import statistics
import sys
import wave

# whisper's word times run about 0.3 s behind the start of singing.
HEARD_LATE = 0.3
# Words sung before the first heard word of a line are placed this far apart.
WORD_GAP = 0.3
# Two runs agree on a line when they place it this close together.
AGREE = 1.5


def crash(kind, value, trace):
    sys.__excepthook__(kind, value, trace)
    os._exit(3)


def norm(word):
    return re.sub(r"[^a-z0-9']", "", word.lower()).strip("'")


def read_heard(path):
    """Heard words with their start time, from DTW token times when present."""
    heard = []
    for segment in json.load(open(path, encoding="utf-8"))["transcription"]:
        start = segment["offsets"]["from"] / 1000
        for token in segment.get("tokens", []):
            if norm(token["text"]) and token.get("t_dtw", -1) >= 0:
                start = token["t_dtw"] / 100
                break
        for part in segment["text"].split():
            if norm(part):
                heard.append((start, norm(part)))
    return heard


def similar(a, b, cache={}):
    if a == b:
        return 1.0
    if (a, b) not in cache:
        cache[(a, b)] = difflib.SequenceMatcher(None, a, b).ratio()
    return cache[(a, b)]


def align(plain, heard):
    """Global alignment of lyric words to heard words; heard words outside
    the lyrics (intro noise, ad-libs) cost nothing at either end. Returns
    {lyric word index: heard word index} for confident matches."""
    n, m = len(plain), len(heard)
    score = [[0.0] * (m + 1) for _ in range(n + 1)]
    move = [[0] * (m + 1) for _ in range(n + 1)]
    for i in range(1, n + 1):
        score[i][0], move[i][0] = score[i - 1][0] - 0.4, 1
        for j in range(1, m + 1):
            s = similar(plain[i - 1], heard[j - 1][1])
            options = (
                score[i - 1][j - 1] + (2 * s if s >= 0.6 else -0.8),
                score[i - 1][j] - 0.4,
                score[i][j - 1] - (0.3 if i < n else 0),
            )
            best = max(options)
            score[i][j], move[i][j] = best, options.index(best)
    pairs, i, j = {}, n, m
    while i > 0 and j > 0:
        if move[i][j] == 0:
            if similar(plain[i - 1], heard[j - 1][1]) >= 0.6:
                pairs[i - 1] = j - 1
            i, j = i - 1, j - 1
        elif move[i][j] == 1:
            i -= 1
        else:
            j -= 1
    return pairs


def line_times(texts, heard):
    """{line index: time the line is heard} for lines with enough heard words."""
    plain, owner = [], []
    for index, text in enumerate(texts):
        for word in text.split():
            if norm(word):
                plain.append(norm(word))
                owner.append(index)
    pairs = align(plain, heard)
    times = {}
    for index in range(len(texts)):
        words = [k for k, o in enumerate(owner) if o == index]
        found = [k for k in words if k in pairs]
        if found and (len(found) / len(words) >= 0.34 or len(words) <= 2):
            k = found[0]
            times[index] = heard[pairs[k]][0] - HEARD_LATE - (k - words[0]) * WORD_GAP
    return times


def check(lyrics_path, heard_path, name, verbose):
    lines = []
    for raw in open(lyrics_path, encoding="utf-8"):
        match = re.match(r"^\[(\d+):(\d+(?:\.\d+)?)\](.*)$", raw.strip())
        if match and match.group(3).strip():
            lines.append((int(match.group(1)) * 60 + float(match.group(2)), match.group(3).strip()))
    if not lines:
        print(f"unsure: {name}: no timestamped lines")
        return 2
    heard_at = line_times([text for _, text in lines], read_heard(heard_path))
    offsets = {k: t - lines[k][0] for k, t in heard_at.items()}
    if verbose == "1":
        for index, (time, text) in enumerate(lines):
            shift = f"{offsets[index]:+6.1f}s" if index in offsets else "     ? "
            print(f"  {int(time // 60)}:{time % 60:05.2f} {shift}  {text[:50]}")
    values = [offsets[k] for k in sorted(offsets)]
    count = f"{len(values)}/{len(lines)} lines heard"
    if len(values) < max(4, len(lines) // 4):
        print(f"unsure: {name}: only {count}")
        return 2
    median = statistics.median(values)
    third = max(1, len(values) // 3)
    start, end = statistics.median(values[:third]), statistics.median(values[-third:])
    close = sum(abs(v) <= 1.5 for v in values) / len(values)
    summary = f"{count}, median offset {median:+.1f} s, {close:.0%} within 1.5 s"
    if abs(median) <= 1.0 and abs(end - start) <= 1.5 and close >= 0.6:
        print(f"fits: {name}: {summary}")
        return 0
    drift = f", drifts from {start:+.1f} s to {end:+.1f} s" if abs(end - start) > 1.5 else ""
    print(f"off: {name}: {summary}{drift}")
    return 1


def rising(anchors):
    """The longest set of anchors whose times rise with the line order."""
    items = sorted(anchors.items())
    if not items:
        return {}
    best, prev = [1] * len(items), [-1] * len(items)
    for i in range(len(items)):
        for j in range(i):
            if items[j][1][0] < items[i][1][0] and best[j] + 1 > best[i]:
                best[i], prev[i] = best[j] + 1, j
    i = max(range(len(items)), key=best.__getitem__)
    keep = {}
    while i >= 0:
        keep[items[i][0]] = items[i][1]
        i = prev[i]
    return keep


def make(lyrics_path, audio_path, prompted_path, free_path, name):
    texts = [line.strip() for line in open(lyrics_path, encoding="utf-8") if line.strip()]
    if not texts:
        print(f"rough: {name}: no lyrics", file=sys.stderr)
        return 1
    with wave.open(audio_path) as audio:
        length = audio.getnframes() / audio.getframerate()
    prompted, free = read_heard(prompted_path), read_heard(free_path)
    by_prompted, by_free = line_times(texts, prompted), line_times(texts, free)

    # The prompted run hears more; the free run confirms it. A line both
    # place together is "high"; otherwise the prompted run decides.
    anchors = {}
    for index in set(by_prompted) | set(by_free):
        a, b = by_prompted.get(index), by_free.get(index)
        if a is not None and b is not None and abs(a - b) <= AGREE:
            anchors[index] = ((a + b) / 2, "high")
        elif a is not None:
            anchors[index] = (a, "medium")
        else:
            anchors[index] = (b, "weak")
    solid = rising({k: v for k, v in anchors.items() if v[1] != "weak"})
    for index, (time, kind) in sorted(anchors.items()):
        before = [k for k in solid if k < index]
        after = [k for k in solid if k > index]
        if index in solid or not before or not after:
            continue
        low, high = solid[before[-1]][0], solid[after[0]][0]
        if low < time < high and high - low < 40:
            solid[index] = (time, kind)

    # Lines nobody placed follow the heard words between their neighbours.
    weight = [max(1, len(text.split())) for text in texts]
    known = sorted(solid)
    placed = {}
    for index in range(len(texts)):
        if index in solid:
            placed[index] = solid[index]
            continue
        before = [k for k in known if k < index]
        after = [k for k in known if k > index]
        if before and after:
            a, b = before[-1], after[0]
            ta, tb = solid[a][0], solid[b][0]
            done = sum(weight[a:index])
            total = sum(weight[a:b])
            inside = [t - HEARD_LATE for t, _ in prompted if ta < t - HEARD_LATE < tb]
            if len(inside) >= 2:
                k = int(done / total * len(inside))
                time = inside[k] if k < len(inside) else tb
            else:
                time = ta + (tb - ta) * done / total
        elif before:
            a = before[-1]
            step = min(8.0, max(1.5, (length - 8 - solid[a][0]) / (len(texts) - a)))
            time = solid[a][0] + step * (index - a)
        elif after:
            b = after[0]
            time = solid[b][0] - sum(weight[index:b]) * 0.45
        else:
            time = 0.0
        placed[index] = (time, "guess")

    previous = 0.0
    for index, text in enumerate(texts):
        time = min(max(placed[index][0], previous), length)
        previous = time
        print(f"[{int(time // 60):02d}:{time % 60:05.2f}]{text}")

    kinds = [placed[k][1] for k in range(len(texts))]
    anchored = sum(kind in ("high", "medium") for kind in kinds)
    run = longest = 0
    for kind in kinds:
        run = run + 1 if kind == "guess" else 0
        longest = max(longest, run)
    summary = f"{anchored}/{len(texts)} lines heard, longest run of guessed lines {longest}"
    good = anchored / len(texts) >= 0.7 and longest <= 4
    print(f"{'good' if good else 'rough'}: {name}: {summary}", file=sys.stderr)
    return 0 if good else 1


def main():
    sys.excepthook = crash
    command, args = sys.argv[1], sys.argv[2:]
    if command == "check" and len(args) == 4:
        return check(*args)
    if command == "make" and len(args) == 5:
        return make(*args)
    print(__doc__, file=sys.stderr)
    return 3


if __name__ == "__main__":
    sys.exit(main())
