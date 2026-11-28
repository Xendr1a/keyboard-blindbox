# keyboard-blindbox — ZLE widget + `blindbox` command.
#
# Sourced from ~/.zshrc after quotes.zsh, which install.sh generates from
# quotes.json. Builtins only: pressing Enter must never fork a process.
#
# Design: the widget only counts and sets a flag, and always calls
# `zle .accept-line` last. The quote is printed from precmd, i.e. after the
# command finished and before the next prompt, so it never touches the ZLE
# buffer, cursor, completion menu, or history.

if (( ! ${+BLINDBOX_ZH} )) || (( ${#BLINDBOX_ZH} == 0 )); then
  print -u2 -- "keyboard-blindbox: quotes.zsh was not loaded; run install.sh again."
  return 0
fi

typeset -g  BLINDBOX_ENABLED=${BLINDBOX_ENABLED:-1}
typeset -g  BLINDBOX_RATE=${BLINDBOX_RATE:-10}
typeset -g  BLINDBOX_MOOD=${BLINDBOX_MOOD:-any}
typeset -gi BLINDBOX_TICKS=${BLINDBOX_TICKS:-0}
typeset -gi BLINDBOX_PENDING=0
typeset -ga BLINDBOX_POOL

if [[ $BLINDBOX_RATE != <-> ]] || (( BLINDBOX_RATE < 1 )); then
  BLINDBOX_RATE=10
fi

_blindbox_set_pool() {
  case $BLINDBOX_MOOD in
    up)      BLINDBOX_POOL=( "${BLINDBOX_IDX_UP[@]}" ) ;;
    down)    BLINDBOX_POOL=( "${BLINDBOX_IDX_DOWN[@]}" ) ;;
    neutral) BLINDBOX_POOL=( "${BLINDBOX_IDX_NEUTRAL[@]}" ) ;;
    *)       BLINDBOX_MOOD=any; BLINDBOX_POOL=( "${BLINDBOX_IDX_ANY[@]}" ) ;;
  esac
  if (( ${#BLINDBOX_POOL} == 0 )); then
    BLINDBOX_MOOD=any
    BLINDBOX_POOL=( "${BLINDBOX_IDX_ANY[@]}" )
  fi
}

_blindbox_speak() {
  local idx=${BLINDBOX_POOL[ $(( RANDOM % ${#BLINDBOX_POOL} + 1 )) ]}
  local color
  case ${BLINDBOX_MOODS[$idx]} in
    up)   color=$'\e[32m' ;;  # green
    down) color=$'\e[34m' ;;  # blue
    *)    color=$'\e[90m' ;;  # grey
  esac
  print -r -- "${color}${BLINDBOX_ZH[$idx]} —— ${BLINDBOX_SRC[$idx]}"$'\e[0m'
}

_blindbox_accept_line() {
  if (( BLINDBOX_ENABLED )) && (( ++BLINDBOX_TICKS % BLINDBOX_RATE == 0 )); then
    BLINDBOX_PENDING=1
  fi
  zle .accept-line
}

_blindbox_precmd() {
  (( BLINDBOX_PENDING )) || return 0
  BLINDBOX_PENDING=0
  _blindbox_speak
}

_blindbox_status() {
  local state=on
  (( BLINDBOX_ENABLED )) || state=off
  print -r -- "keyboard-blindbox: $state, every $BLINDBOX_RATE Enter(s), mood $BLINDBOX_MOOD, ${#BLINDBOX_ZH} quotes"
}

_blindbox_usage() {
  print -r -- "usage: blindbox [options]"
  print -r -- "  --off               stop dropping quotes (this shell, until --on)"
  print -r -- "  --on                resume"
  print -r -- "  --rate N            one quote every N Enters (default 10)"
  print -r -- "  --mood up|down|neutral|any   restrict by mood (default any)"
  print -r -- "  --status            show current settings (also the default)"
  print -r -- "Runtime settings are per shell; edit nothing in ~/.zshrc unless uninstalling."
}

blindbox() {
  local printed=0
  if (( $# == 0 )); then
    _blindbox_status
    return 0
  fi
  while (( $# )); do
    case $1 in
      --off)
        BLINDBOX_ENABLED=0
        BLINDBOX_PENDING=0
        ;;
      --on)
        BLINDBOX_ENABLED=1
        ;;
      --rate)
        if (( $# < 2 )); then
          print -u2 -- "blindbox: --rate needs a number"
          return 2
        fi
        if [[ $2 != <-> ]] || (( $2 < 1 )); then
          print -u2 -- "blindbox: --rate must be a positive integer"
          return 2
        fi
        BLINDBOX_RATE=$2
        shift
        ;;
      --mood)
        if (( $# < 2 )); then
          print -u2 -- "blindbox: --mood needs up, down, neutral, or any"
          return 2
        fi
        case $2 in
          up|down|neutral|any) BLINDBOX_MOOD=$2; _blindbox_set_pool ;;
          *)
            print -u2 -- "blindbox: --mood must be up, down, neutral, or any"
            return 2
            ;;
        esac
        shift
        ;;
      --status)
        _blindbox_status
        printed=1
        ;;
      -h|--help)
        _blindbox_usage
        return 0
        ;;
      *)
        print -u2 -- "blindbox: unknown option '$1' (try: blindbox --help)"
        return 2
        ;;
    esac
    shift
  done
  (( printed )) || _blindbox_status
}

_blindbox_set_pool

if [[ -o interactive ]] && [[ -o zle ]]; then
  zle -N accept-line _blindbox_accept_line
  autoload -Uz add-zsh-hook
  add-zsh-hook -U precmd _blindbox_precmd
fi
