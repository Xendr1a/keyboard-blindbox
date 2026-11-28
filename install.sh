#!/usr/bin/env bash
# keyboard-blindbox installer.
#
# Writes a managed block into .zshrc, generates quotes.zsh from quotes.json
# (python3, install-time only), and copies the widget next to it. Idempotent;
# --uninstall removes exactly what it added.
set -euo pipefail

REPO_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DATA_DIR=${XDG_DATA_HOME:-$HOME/.local/share}/keyboard-blindbox
ZSHRC=${ZDOTDIR:-$HOME}/.zshrc
BACKUP=$ZSHRC.keyboard-blindbox.bak
STATE=$DATA_DIR/state

say() { printf '%s\n' "$*"; }
die() { printf 'install.sh: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
usage: install.sh [--uninstall]

  (no arguments)   install or update: generates quotes.zsh, writes the managed
                   block in .zshrc, keeps a backup of the previous .zshrc
  --uninstall      remove the managed block and the generated files
  -h, --help       this text

Requires zsh 5.x; python3 is used at install time only.
EOF
}

need_python() {
  command -v python3 >/dev/null 2>&1 || die "python3 is required (install-time only)"
}

install_all() {
  need_python
  [ -f "$REPO_DIR/quotes.json" ] || die "quotes.json is missing next to install.sh"
  [ -f "$REPO_DIR/blindbox.zsh" ] || die "blindbox.zsh is missing next to install.sh"
  [ -f "$REPO_DIR/scripts/gen_quotes.py" ] || die "scripts/gen_quotes.py is missing"
  [ -f "$REPO_DIR/scripts/zshrc_edit.py" ] || die "scripts/zshrc_edit.py is missing"

  mkdir -p "$DATA_DIR"
  tmp_quotes=$DATA_DIR/.quotes.zsh.$$
  count=$(python3 "$REPO_DIR/scripts/gen_quotes.py" "$REPO_DIR/quotes.json" "$tmp_quotes") \
    || { rm -f "$tmp_quotes"; die "could not generate quotes.zsh"; }
  chmod 0644 "$tmp_quotes"
  mv -f "$tmp_quotes" "$DATA_DIR/quotes.zsh"

  cp -f "$REPO_DIR/blindbox.zsh" "$DATA_DIR/blindbox.zsh"
  chmod 0644 "$DATA_DIR/blindbox.zsh"

  block=$(mktemp)
  {
    printf '%s\n' '# >>> keyboard-blindbox >>>'
    printf '%s\n' '# Managed by keyboard-blindbox install.sh; remove with install.sh --uninstall.'
    printf 'if [[ -r %q && -r %q ]]; then\n' "$DATA_DIR/quotes.zsh" "$DATA_DIR/blindbox.zsh"
    printf '  source %q\n' "$DATA_DIR/quotes.zsh"
    printf '  source %q\n' "$DATA_DIR/blindbox.zsh"
    printf 'fi\n'
    printf '%s\n' '# <<< keyboard-blindbox <<<'
  } > "$block"

  action=$(python3 "$REPO_DIR/scripts/zshrc_edit.py" install "$ZSHRC" "$block" "$STATE" "$BACKUP")
  rm -f "$block"

  say "keyboard-blindbox: $count quotes ready in $DATA_DIR"
  case $action in
    changed) say "  $ZSHRC: managed block written (backup: $BACKUP)" ;;
    *)       say "  $ZSHRC: managed block already up to date" ;;
  esac
  say "  open a new terminal (or run 'exec zsh'); then 'blindbox --off' silences it."
}

uninstall_all() {
  need_python
  action=$(python3 "$REPO_DIR/scripts/zshrc_edit.py" uninstall "$ZSHRC" "$STATE")
  rm -rf "$DATA_DIR"
  case $action in
    restored) say "keyboard-blindbox: removed; $ZSHRC restored from backup byte for byte" ;;
    stripped) say "keyboard-blindbox: block removed; $ZSHRC had local edits, backup kept at $BACKUP" ;;
    removed)  say "keyboard-blindbox: removed; $ZSHRC had been created by the installer and is gone" ;;
    *)        say "keyboard-blindbox: no managed block in $ZSHRC" ;;
  esac
}

case ${1:-} in
  '')
    install_all
    ;;
  --uninstall)
    uninstall_all
    ;;
  -h|--help)
    usage
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac
