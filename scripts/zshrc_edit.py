#!/usr/bin/env python3
"""Insert or remove the keyboard-blindbox managed block in .zshrc.

Usage:
  zshrc_edit.py install   <zshrc> <block-file> <state-file> <backup-file>
  zshrc_edit.py uninstall <zshrc> <state-file>

`install` is idempotent: an existing block is replaced in place and nothing is
written when the result would be byte-identical.  The first install keeps a
byte-exact copy of .zshrc; `uninstall` restores that copy when the only
difference to the current file is our block (so a .zshrc that did not end in a
newline comes back byte-identical), and otherwise strips just the block so
edits made outside it survive.  State lives outside .zshrc.
"""
import os
import sys
import tempfile

START = b"# >>> keyboard-blindbox >>>"
END = b"# <<< keyboard-blindbox <<<"


def fail(msg):
    sys.exit(f"zshrc_edit.py: {msg}")


def read_bytes(path):
    try:
        with open(path, "rb") as f:
            return f.read()
    except FileNotFoundError:
        return None


def read_state(path):
    data = read_bytes(path)
    if data is None:
        return {}
    state = {}
    for line in data.decode("utf-8", "replace").splitlines():
        if "=" in line:
            key, _, value = line.partition("=")
            state[key] = value
    return state


def write_state(path, state):
    text = "".join(f"{k}={v}\n" for k, v in state.items())
    atomic_write(path, text.encode("utf-8"), mode=0o644)


def atomic_write(path, data, mode=None):
    directory = os.path.dirname(path) or "."
    os.makedirs(directory, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=directory, prefix=".keyboard-blindbox.")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        if mode is not None:
            os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def remove_quietly(path):
    if not path:
        return
    try:
        os.unlink(path)
    except OSError:
        pass


def spans(lines):
    """Return [(start, end)] line indices of every complete managed block."""
    found = []
    i = 0
    while i < len(lines):
        if lines[i].rstrip(b"\r\n") == START:
            for j in range(i + 1, len(lines)):
                if lines[j].rstrip(b"\r\n") == END:
                    found.append((i, j))
                    i = j + 1
                    break
            else:
                fail(f"found {START.decode()} without a matching {END.decode()}; fix the file by hand")
            continue
        i += 1
    return found


def without_blocks(lines, blocks):
    drop = set()
    for a, b in blocks:
        drop.update(range(a, b + 1))
    return b"".join(ln for i, ln in enumerate(lines) if i not in drop)


def file_mode(path):
    try:
        return os.stat(path).st_mode & 0o777
    except OSError:
        return 0o644


def cmd_install(zshrc, block_file, state_file, backup_file):
    block = read_bytes(block_file)
    if block is None or not block.endswith(b"\n"):
        fail(f"{block_file}: block file missing or not newline-terminated")
    if block.count(START) != 1 or block.count(END) != 1:
        fail("block file must contain exactly one start and one end marker")

    data = read_bytes(zshrc)
    created = data is None
    data = data or b""
    mode = 0o644 if created else file_mode(zshrc)

    state = read_state(state_file)
    state.setdefault("created", "1" if created else "0")

    lines = data.splitlines(keepends=True)
    blocks = spans(lines)
    if blocks:
        first = blocks[0][0]
        drop = set()
        for a, b in blocks:
            drop.update(range(a, b + 1))
        before = b"".join(lines[:first])
        after = b"".join(ln for i, ln in enumerate(lines) if i not in drop and i > first)
        new = before + block + after
    else:
        new = data
        if new and not new.endswith(b"\n"):
            new += b"\n"
        new = new + block

    state["zshrc"] = os.path.abspath(zshrc)
    state["backup"] = os.path.abspath(backup_file)

    if new != data:
        backup_exists = read_bytes(backup_file) is not None
        if not backup_exists and not blocks:
            atomic_write(backup_file, data, mode=mode)
            state["backup_valid"] = "1"
        elif backup_exists:
            state["backup_valid"] = "1"
        else:
            state["backup_valid"] = "0"
        atomic_write(zshrc, new, mode=mode)
        write_state(state_file, state)
        print("changed")
    else:
        state.setdefault("backup_valid", "0")
        write_state(state_file, state)
        print("unchanged")


def cmd_uninstall(zshrc, state_file):
    state = read_state(state_file)
    data = read_bytes(zshrc)
    if data is None:
        print("absent")
        return

    lines = data.splitlines(keepends=True)
    blocks = spans(lines)
    if not blocks:
        print("absent")
        return

    new = without_blocks(lines, blocks)
    mode = file_mode(zshrc)
    backup = None
    if state.get("backup_valid") == "1" and state.get("backup"):
        backup = read_bytes(state["backup"])

    if state.get("created") == "1" and new == b"":
        remove_quietly(zshrc)
        remove_quietly(state.get("backup"))
        print("removed")
        return

    if backup is not None and new in (backup, backup + b"\n"):
        atomic_write(zshrc, backup, mode=mode)
        remove_quietly(state.get("backup"))
        print("restored")
        return

    atomic_write(zshrc, new, mode=mode)
    print("stripped")


def main():
    args = sys.argv[1:]
    if not args:
        fail("usage: zshrc_edit.py install|uninstall ...")
    cmd = args[0]
    if cmd == "install" and len(args) == 5:
        cmd_install(*args[1:])
    elif cmd == "uninstall" and len(args) == 3:
        cmd_uninstall(*args[1:])
    else:
        fail("usage: zshrc_edit.py install <zshrc> <block-file> <state-file> <backup-file> | "
             "uninstall <zshrc> <state-file>")


if __name__ == "__main__":
    main()
