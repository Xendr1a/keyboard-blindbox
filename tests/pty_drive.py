#!/usr/bin/env python3
"""Drive an interactive zsh over a pty: one scripted line per prompt.

Used by tests/run.sh; ZLE widgets only fire on a real terminal, so piping into
`zsh -i` cannot exercise them.  Sends `exit` after the script and waits for the
shell to terminate.
"""
import argparse
import os
import pty
import select
import sys
import time


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--home", required=True)
    ap.add_argument("--prompt", default="> ")
    ap.add_argument("--script", required=True, help="file with one input line per line")
    ap.add_argument("--out", required=True, help="raw terminal transcript")
    ap.add_argument("--timeout", type=float, default=30.0)
    ap.add_argument("--exit-cmd", default="exit")
    ap.add_argument("--env", action="append", default=[], metavar="K=V")
    ap.add_argument("--elapsed", action="store_true", help="print elapsed seconds to stdout")
    args = ap.parse_args()

    env = {k: v for k, v in os.environ.items() if k != "ZDOTDIR"}
    env["HOME"] = os.path.abspath(args.home)
    env["TERM"] = "xterm-256color"
    for item in args.env:
        key, _, value = item.partition("=")
        env[key] = value

    with open(args.script, encoding="utf-8") as f:
        lines = [ln for ln in f.read().splitlines() if ln.strip()]

    prompt = args.prompt.encode()
    buf = bytearray()
    started = time.monotonic()
    deadline = started + args.timeout

    pid, fd = pty.fork()
    if pid == 0:
        try:
            os.execvpe("zsh", ["zsh", "-i"], env)
        finally:
            os._exit(127)

    def pump(wait):
        r, _, _ = select.select([fd], [], [], wait)
        if not r:
            return True
        try:
            chunk = os.read(fd, 65536)
        except OSError:
            return False
        if not chunk:
            return False
        buf.extend(chunk)
        return True

    def prompt_count():
        return bytes(buf).count(prompt)

    def write_out():
        with open(args.out, "wb") as f:
            f.write(buf)

    def fail(msg):
        write_out()
        try:
            os.kill(pid, 9)
            os.waitpid(pid, 0)
        except OSError:
            pass
        sys.exit(f"pty_drive.py: {msg}")

    def wait_more(previous):
        while prompt_count() <= previous:
            if time.monotonic() > deadline:
                fail(f"timed out waiting for prompt #{previous + 1}")
            if not pump(0.05):
                fail("zsh exited early")

    wait_more(0)
    for line in lines:
        before = prompt_count()
        os.write(fd, line.encode() + b"\n")
        wait_more(before)
    os.write(fd, args.exit_cmd.encode() + b"\n")

    end = time.monotonic() + 10.0
    status = None
    while time.monotonic() < end:
        wpid, st = os.waitpid(pid, os.WNOHANG)
        if wpid:
            status = st
            break
        pump(0.05)
    if status is None:
        fail("zsh did not exit after 'exit'")
    while pump(0.05):
        pass
    write_out()
    if args.elapsed:
        print(f"{time.monotonic() - started:.3f}")
    if os.waitstatus_to_exitcode(status) != 0:
        sys.exit(f"pty_drive.py: zsh exited with status {status}")


if __name__ == "__main__":
    main()
