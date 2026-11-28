#!/usr/bin/env bash
# End-to-end tests: install into a throwaway HOME, drive a real interactive zsh
# through a pty, then uninstall and require a byte-identical .zshrc.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
CHECK="python3 $ROOT/tests/check.py"
DRIVE="python3 $ROOT/tests/pty_drive.py"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
H=$TMP/home
mkdir -p "$H"
export LC_ALL=C.UTF-8
unset ZDOTDIR

step() { printf '\n== %s ==\n' "$*"; }
ok() { printf 'ok:   %s\n' "$*"; }
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

install_i() { HOME="$H" env -u ZDOTDIR XDG_DATA_HOME= "$ROOT/install.sh" "$@"; }
block_count() { grep -cF '# >>> keyboard-blindbox >>>' "$H/.zshrc" || true; }
data_dir() { printf '%s\n' "$H/.local/share/keyboard-blindbox"; }

step "quotes.json schema (>=120, zh/en/src/mood, all moods present)"
$CHECK schema "$ROOT/quotes.json"

step "install into temp HOME"
# Deliberately no trailing newline, to prove byte-exact restore.
printf "PS1='BBOX> '\nalias ll='ls -l'" > "$H/.zshrc"
cp "$H/.zshrc" "$TMP/zshrc.before"
install_i
[ -f "$H/.zshrc.keyboard-blindbox.bak" ] || fail "no backup written"
cmp "$TMP/zshrc.before" "$H/.zshrc.keyboard-blindbox.bak" || fail "backup differs from pre-install .zshrc"
[ "$(block_count)" = 1 ] || fail "managed block count is $(block_count), want 1"
[ -f "$(data_dir)/quotes.zsh" ] || fail "quotes.zsh not generated"
[ -f "$(data_dir)/blindbox.zsh" ] || fail "blindbox.zsh not installed"
if grep -q 'BLINDBOX_ZH=(' "$(data_dir)/quotes.zsh"; then ok "quotes.zsh holds pre-parsed zsh arrays"; else fail "quotes.zsh lacks BLINDBOX_ZH"; fi
ok ".zshrc got exactly one managed block; backup is byte-identical"

step "zsh -i: BLINDBOX_RATE=3 -> one quote per 3rd Enter, no Enter swallowed"
cat > "$TMP/rate.txt" <<'EOF'
print {a..c}
print {d..f}
print {g..i}
print {j..l}
print {m..o}
print {p..r}
EOF
$DRIVE --home "$H" --prompt 'BBOX> ' --script "$TMP/rate.txt" --out "$TMP/rate.out" --env BLINDBOX_RATE=3
$CHECK expect "$TMP/rate.out" 2
$CHECK emoji "$TMP/rate.out"
$CHECK color "$TMP/rate.out" off
$CHECK tokens "$TMP/rate.out" 'a b c' 'd e f' 'g h i' 'j k l' 'm n o' 'p q r'
ok "6 Enters -> 2 quotes with a mood emoji, no ANSI, all 6 commands executed"

step "zsh -i: 'blindbox --off' silences it"
cat > "$TMP/off.txt" <<'EOF'
blindbox --off
print {a..c}
print {d..f}
print {g..i}
EOF
$DRIVE --home "$H" --prompt 'BBOX> ' --script "$TMP/off.txt" --out "$TMP/off.out" --env BLINDBOX_RATE=1
$CHECK expect "$TMP/off.out" 0
$CHECK tokens "$TMP/off.out" 'keyboard-blindbox: off' 'a b c' 'd e f' 'g h i'
ok "--off produced no quotes while commands still ran"

step "zsh -i: BLINDBOX_MOOD=down -> every quote is 🔵 and from the down pool"
cat > "$TMP/mood.txt" <<'EOF'
print {a..c}
print {d..f}
print {g..i}
EOF
$DRIVE --home "$H" --prompt 'BBOX> ' --script "$TMP/mood.txt" --out "$TMP/mood.out" --env BLINDBOX_RATE=1 --env BLINDBOX_MOOD=down
$CHECK expect "$TMP/mood.out" 3
$CHECK mood "$TMP/mood.out" "$ROOT/quotes.json" down
$CHECK color "$TMP/mood.out" off
ok "down pool + 🔵 emoji verified against quotes.json; no ANSI by default"

step "zsh -i: BLINDBOX_MOOD=neutral -> ⚪ emoji"
cat > "$TMP/neutral.txt" <<'EOF'
print {a..c}
print {d..f}
print {g..i}
EOF
$DRIVE --home "$H" --prompt 'BBOX> ' --script "$TMP/neutral.txt" --out "$TMP/neutral.out" --env BLINDBOX_RATE=1 --env BLINDBOX_MOOD=neutral
$CHECK expect "$TMP/neutral.out" 3
$CHECK mood "$TMP/neutral.out" "$ROOT/quotes.json" neutral
$CHECK color "$TMP/neutral.out" off
ok "neutral pool + ⚪ emoji verified"

step "zsh -i: 'blindbox --color' adds ANSI, emoji unchanged"
cat > "$TMP/color.txt" <<'EOF'
blindbox --color --mood up --rate 1
print {a..c}
print {d..f}
print {g..i}
EOF
$DRIVE --home "$H" --prompt 'BBOX> ' --script "$TMP/color.txt" --out "$TMP/color.out"
$CHECK expect "$TMP/color.out" 3
$CHECK mood "$TMP/color.out" "$ROOT/quotes.json" up
$CHECK color "$TMP/color.out" on
ok "--color paints the line, 🟢 emoji and pool unchanged"

step "zsh -i: LC_ALL=C still prints emoji bytes without errors"
cat > "$TMP/lc.txt" <<'EOF'
print {a..c}
print {d..f}
EOF
$DRIVE --home "$H" --prompt 'BBOX> ' --script "$TMP/lc.txt" --out "$TMP/lc.out" --env BLINDBOX_RATE=1 --env BLINDBOX_MOOD=down --env LC_ALL=C --env LANG=C
$CHECK expect "$TMP/lc.out" 2
$CHECK mood "$TMP/lc.out" "$ROOT/quotes.json" down
$CHECK color "$TMP/lc.out" off
ok "C locale: emoji is plain UTF-8, no errors"

step "zsh -i: 'blindbox --rate 2' applies mid-session"
cat > "$TMP/rate2.txt" <<'EOF'
blindbox --rate 2
print {a..c}
print {d..f}
print {g..i}
print {j..l}
EOF
$DRIVE --home "$H" --prompt 'BBOX> ' --script "$TMP/rate2.txt" --out "$TMP/rate2.out"
$CHECK expect "$TMP/rate2.out" 2
$CHECK tokens "$TMP/rate2.out" 'a b c' 'd e f' 'g h i' 'j k l'
ok "rate changed at runtime: quotes on the 2nd and 4th Enter after the switch"

step "zsh -i: 100 Enters at rate 1 stay fast"
python3 - "$TMP/perf.txt" <<'PY'
import sys
with open(sys.argv[1], "w", encoding="utf-8") as f:
    f.write("print {a..c}\n" * 100)
PY
elapsed=$($DRIVE --home "$H" --prompt 'BBOX> ' --script "$TMP/perf.txt" --out "$TMP/perf.out" --env BLINDBOX_RATE=1 --elapsed)
$CHECK expect "$TMP/perf.out" 100
python3 -c 'import sys; sys.exit(0 if float(sys.argv[1]) < 20 else 1)' "$elapsed" \
  || fail "100 Enters took ${elapsed}s"
ok "100 quotes in ${elapsed}s (pty round-trips included)"

step "quote rendering: 1000 quotes through the builtin-only path"
t0=$(date +%s%N)
HOME="$H" zsh -c 'source "$HOME/.local/share/keyboard-blindbox/quotes.zsh"; source "$HOME/.local/share/keyboard-blindbox/blindbox.zsh"; repeat 1000 _blindbox_speak > /dev/null'
t1=$(date +%s%N)
ms=$(( (t1 - t0) / 1000000 ))
[ "$ms" -lt 1000 ] || fail "1000 quotes took ${ms}ms"
ok "1000 quotes rendered in ${ms}ms (no fork: print + arrays only)"

step "reinstall is idempotent"
cp "$H/.zshrc" "$TMP/zshrc.after1"
cp "$(data_dir)/quotes.zsh" "$TMP/quotes.after1"
install_i > /dev/null
cmp "$TMP/zshrc.after1" "$H/.zshrc" || fail "second install changed .zshrc"
cmp "$TMP/quotes.after1" "$(data_dir)/quotes.zsh" || fail "second install changed quotes.zsh"
[ "$(block_count)" = 1 ] || fail "block count after reinstall is $(block_count)"
cmp "$TMP/zshrc.before" "$H/.zshrc.keyboard-blindbox.bak" || fail "backup overwritten on reinstall"
ok ".zshrc, quotes.zsh and backup unchanged by a second install"

step "uninstall restores .zshrc byte for byte"
install_i --uninstall
cmp "$TMP/zshrc.before" "$H/.zshrc" || fail ".zshrc differs from pre-install bytes"
if grep -q 'keyboard-blindbox' "$H/.zshrc"; then fail "leftover keyboard-blindbox text in .zshrc"; fi
[ ! -e "$(data_dir)" ] || fail "data dir still exists"
ok ".zshrc byte-identical to pre-install; no block, no data dir"

step "second --uninstall is a no-op"
cp "$H/.zshrc" "$TMP/zshrc.after-uninstall"
install_i --uninstall
cmp "$TMP/zshrc.after-uninstall" "$H/.zshrc" || fail "second uninstall changed .zshrc"
ok "idempotent uninstall"

step "install/uninstall again from scratch"
install_i > /dev/null
[ "$(block_count)" = 1 ] || fail "block count after fresh install is $(block_count)"
cat > "$TMP/up.txt" <<'EOF'
blindbox --mood up --rate 1
print {a..c}
print {d..f}
print {g..i}
EOF
$DRIVE --home "$H" --prompt 'BBOX> ' --script "$TMP/up.txt" --out "$TMP/again.out"
$CHECK expect "$TMP/again.out" 3
$CHECK mood "$TMP/again.out" "$ROOT/quotes.json" up
$CHECK color "$TMP/again.out" off
install_i --uninstall > /dev/null
cmp "$TMP/zshrc.before" "$H/.zshrc" || fail ".zshrc differs after second cycle"
ok "second cycle works and still restores byte-identically"

printf '\nall tests passed\n'
