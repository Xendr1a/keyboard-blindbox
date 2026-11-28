# keyboard-blindbox

> 中文说明：[README.zh-CN.md](README.zh-CN.md)

Drops one quote into the terminal every N times you press Enter.

Each line is a mood emoji, the quote, and its source, printed above the prompt without stealing the keystroke.

## Install

```sh
git clone https://github.com/Xendr1a/keyboard-blindbox.git ~/.keyboard-blindbox && ~/.keyboard-blindbox/install.sh
```

Needs zsh 5.x. `python3` runs once at install time to compile `quotes.json` into a zsh array. Open a new terminal afterwards, or run `exec zsh`.

## Usage

```sh
blindbox --off            # silence this shell; Enter still works
blindbox --on             # back on
blindbox --rate 5         # one quote every 5 Enters (default 10)
blindbox --mood up        # up|down|neutral|any
blindbox --color          # colour the whole line with ANSI
blindbox --no-color       # plain text plus emoji
blindbox --status         # current settings
```

For a permanent change, export before the managed block in `.zshrc`:

```sh
export BLINDBOX_RATE=5
export BLINDBOX_MOOD=down
export BLINDBOX_COLOR=1
```

## How it works

A zle widget wraps Enter: it bumps the counter, sets a pending flag, and calls `zle .accept-line` last. The line itself is printed later, from a `precmd` hook (`add-zsh-hook -U precmd`), so it lands after the command finishes and before the next prompt — the ZLE buffer, cursor, completion and history are never touched. The emoji comes from the quote's mood (up 🟢 / down 🔵 / neutral ⚪), so `--mood up` only ever shows 🟢 lines.

Everything runs on zsh builtins: no process is forked, and the keystroke is never swallowed.

## Uninstall

```sh
~/.keyboard-blindbox/install.sh --uninstall
```

Removes the managed block and the generated files.

## Known limits

- Settings apply per shell and are not written to a config file; a new terminal starts from the defaults. To make them stick, export `BLINDBOX_RATE` / `BLINDBOX_MOOD` / `BLINDBOX_COLOR` before the managed block.
- zsh only. bash and fish get nothing.
