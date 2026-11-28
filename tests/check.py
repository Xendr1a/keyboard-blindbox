#!/usr/bin/env python3
"""Assertions for tests/run.sh (JSON schema, pty transcripts)."""
import json
import re
import sys

ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")
EMOJI = {"up": "🟢", "down": "🔵", "neutral": "⚪"}
COLOR = {"up": "32", "down": "34", "neutral": "90"}
MOOD_OF_EMOJI = {v: k for k, v in EMOJI.items()}
FIELDS = {"zh", "en", "src", "mood"}
MOODS = tuple(EMOJI)
QUOTE = re.compile(r"(🟢|🔵|⚪) (.+?) —— (.+)")


def die(msg):
    sys.exit(f"check.py: {msg}")


def read_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def transcript(path):
    with open(path, "rb") as f:
        text = f.read().decode("utf-8", "replace")
    return [seg for seg in text.replace("\r", "\n").split("\n") if "——" in seg]


def parse_quote(line):
    match = QUOTE.search(ANSI.sub("", line))
    if not match:
        die(f"unparsable quote line: {line!r}")
    emoji, zh, src = match.groups()
    return emoji, zh, src.strip()


def schema(path):
    quotes = read_json(path)
    if not isinstance(quotes, list):
        die(f"{path}: not a JSON array")
    if len(quotes) < 120:
        die(f"{path}: {len(quotes)} quotes, need at least 120")
    counts = {m: 0 for m in MOODS}
    for n, q in enumerate(quotes, 1):
        if set(q) != FIELDS:
            die(f"entry {n}: fields must be {sorted(FIELDS)}, got {sorted(q)}")
        if q["mood"] not in EMOJI:
            die(f"entry {n}: bad mood {q['mood']!r}")
        if " —— " in q["zh"]:
            die(f"entry {n}: zh contains the display separator")
        if not all(q[k].strip() for k in ("zh", "en", "src")):
            die(f"entry {n}: empty field")
        counts[q["mood"]] += 1
    if len({q["zh"] for q in quotes}) != len(quotes):
        die(f"{path}: duplicate zh entries")
    if min(counts.values()) == 0:
        die(f"{path}: a mood has no quotes: {counts}")
    print("schema ok: {} quotes ({})".format(len(quotes), ", ".join(f"{m}={counts[m]}" for m in MOODS)))


def mood(path, json_path, wanted):
    quotes = read_json(json_path)
    by_zh = {}
    for q in quotes:
        by_zh.setdefault(q["zh"], set()).add(q["src"])
    allowed = {q["zh"] for q in quotes if q["mood"] == wanted}
    lines = transcript(path)
    if not lines:
        die(f"{path}: no quote lines found")
    for line in lines:
        emoji, zh, src = parse_quote(line)
        if emoji != EMOJI[wanted]:
            die(f"expected {wanted} emoji {EMOJI[wanted]!r}, got {line!r}")
        if zh not in allowed:
            die(f"quote not of mood {wanted}: {zh!r}")
        if src not in by_zh[zh]:
            die(f"src mismatch for {zh!r}: {src!r}")
    print(f"mood ok: {len(lines)} {wanted} quote lines with {EMOJI[wanted]}")


def emoji(path):
    lines = transcript(path)
    if not lines:
        die(f"{path}: no quote lines found")
    counts = {}
    for line in lines:
        found, _, _ = parse_quote(line)
        counts[MOOD_OF_EMOJI[found]] = counts.get(MOOD_OF_EMOJI[found], 0) + 1
    print("emoji ok: {} quote lines ({})".format(
        len(lines), ", ".join(f"{m}={counts.get(m, 0)}" for m in MOODS)))


def color(path, wanted):
    lines = transcript(path)
    if not lines:
        die(f"{path}: no quote lines found")
    for line in lines:
        emoji, _, _ = parse_quote(line)
        painted = re.search(r"\x1b\[(32|34|90)m" + re.escape(emoji) + " ", line)
        if wanted == "on":
            if not painted or painted.group(1) != COLOR[MOOD_OF_EMOJI[emoji]]:
                die(f"expected ANSI colour for {MOOD_OF_EMOJI[emoji]}, got {line!r}")
        elif re.search(r"\x1b\[(32|34|90)m", line):
            die(f"unexpected ANSI colour with --color off: {line!r}")
    print(f"color {wanted} ok: {len(lines)} quote lines, emoji intact")


def main():
    if len(sys.argv) < 3:
        die("usage: check.py schema|count|expect|mood|color|tokens <args>")
    cmd = sys.argv[1]
    if cmd == "schema":
        schema(sys.argv[2])
    elif cmd == "count":
        print(len(transcript(sys.argv[2])))
    elif cmd == "expect":
        got, want = len(transcript(sys.argv[2])), int(sys.argv[3])
        if got != want:
            die(f"{sys.argv[2]}: {got} quote lines, expected {want}")
        print(f"count ok: {got} quote lines")
    elif cmd == "emoji":
        emoji(sys.argv[2])
    elif cmd == "mood":
        mood(sys.argv[2], sys.argv[3], sys.argv[4])
    elif cmd == "color":
        color(sys.argv[2], sys.argv[3])
    elif cmd == "tokens":
        with open(sys.argv[2], "rb") as f:
            text = ANSI.sub("", f.read().decode("utf-8", "replace").replace("\r", "\n"))
        for token in sys.argv[3:]:
            if token not in text:
                die(f"{sys.argv[2]}: missing {token!r}")
        print(f"tokens ok: {len(sys.argv) - 3} found")
    else:
        die(f"unknown command {cmd!r}")


if __name__ == "__main__":
    main()
