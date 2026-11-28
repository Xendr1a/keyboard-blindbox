#!/usr/bin/env python3
"""Assertions for tests/run.sh (JSON schema, pty transcripts)."""
import json
import re
import sys

ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")
COLOR = {"up": "32", "down": "34", "neutral": "90"}
FIELDS = {"zh", "en", "src", "mood"}
MOODS = tuple(COLOR)


def die(msg):
    sys.exit(f"check.py: {msg}")


def read_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def transcript(path):
    with open(path, "rb") as f:
        text = f.read().decode("utf-8", "replace")
    return [seg for seg in text.replace("\r", "\n").split("\n") if "——" in seg]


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
        if q["mood"] not in COLOR:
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


def quotes_in(path):
    return transcript(path)


def mood(path, json_path, wanted):
    quotes = read_json(json_path)
    by_zh = {}
    for q in quotes:
        by_zh.setdefault(q["zh"], set()).add(q["src"])
    allowed = {q["zh"] for q in quotes if q["mood"] == wanted}
    lines = quotes_in(path)
    if not lines:
        die(f"{path}: no quote lines found")
    for line in lines:
        match = re.search(r"\x1b\[(32|34|90)m([^\x1b]*?) —— ([^\x1b]*)", line)
        if not match:
            die(f"unparsable quote line: {line!r}")
        code, zh, src = match.groups()
        if code != COLOR[wanted]:
            die(f"expected {wanted} color ({COLOR[wanted]}), got {code}: {line!r}")
        if zh not in allowed:
            die(f"quote not of mood {wanted}: {zh!r}")
        if src.strip() not in by_zh[zh]:
            die(f"src mismatch for {zh!r}: {src!r}")
    print(f"mood ok: {len(lines)} {wanted} quote lines")


def main():
    if len(sys.argv) < 3:
        die("usage: check.py schema|cross <args>")
    cmd = sys.argv[1]
    if cmd == "schema":
        schema(sys.argv[2])
    elif cmd == "count":
        print(len(quotes_in(sys.argv[2])))
    elif cmd == "expect":
        got, want = len(quotes_in(sys.argv[2])), int(sys.argv[3])
        if got != want:
            die(f"{sys.argv[2]}: {got} quote lines, expected {want}")
        print(f"count ok: {got} quote lines")
    elif cmd == "mood":
        mood(sys.argv[2], sys.argv[3], sys.argv[4])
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
