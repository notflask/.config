#!/usr/bin/env bash
# sessionizer.sh – je Projekt eine tmux-Session, schnell wechseln.
#   ohne Argument   Auswahl: laufende Sessions (●) und Ordner in ~/Development
#   <ordner>        direkt dorthin, "." macht aus dem aktuellen Ordner eine Session
# Aufruf: Prefix+f in tmux, "ts" in fish
set -euo pipefail

save=${XDG_DATA_HOME:-$HOME/.local/share}/tmux/resurrect/last

sessions() { tmux list-sessions -F '#{session_last_attached} #{session_name}' 2>/dev/null | sort -rn | cut -d' ' -f2- | grep -vx _start || true; }

# Läuft tmux noch nicht, zuerst die gespeicherten Sessions zurückholen
if ! tmux has-session 2>/dev/null; then
  # Platzhalter, bis es eine richtige Session gibt
  tmux new-session -d -s _start -c "$HOME"
  trap 'tmux kill-session -t "=_start" 2>/dev/null || true' EXIT
  if [ -e "$save" ]; then
    want=$(awk -F'\t' '$1 == "pane" { print $2 }' "$save" | sort -u)
    for _ in $(seq 50); do
      [ -z "$(comm -23 <(echo "$want") <(tmux list-sessions -F '#S' 2>/dev/null | sort -u))" ] && break
      sleep 0.1
    done
    sleep 0.3
  fi
fi

if [ $# -gt 0 ]; then
  dir=$(cd "$1" && pwd)
else
  pick=$({
    sessions | sed 's/^/● /'
    find "$HOME/Development" -mindepth 1 -maxdepth 1 -type d ! -name .git | sort | sed "s|^$HOME/|  |"
  } | fzf --reverse --no-sort --prompt '› ' --info hidden --pointer '▌' \
    --color 'bg:-1,bg+:#252530,fg:#cdcdcd,fg+:#cdcdcd,hl:#6e94b2,hl+:#7e98e8,pointer:#c48282,prompt:#6e94b2,info:#606079,border:#606079,spinner:#e8b589,header:#606079') || exit 0
  case $pick in
    '● '*) dir='' name=${pick#● } ;;
    *) dir=$HOME/${pick#  } ;;
  esac
fi

if [ -n "$dir" ]; then
  name=$(basename "$dir" | tr '.: ' '___')
  # tmux sucht sonst auch nach Namensanfängen: "=" heißt genau dieser Name
  tmux has-session -t "=$name" 2>/dev/null || tmux new-session -d -s "$name" -c "$dir"
fi

tmux kill-session -t "=_start" 2>/dev/null || true
if [ -n "${TMUX:-}" ]; then tmux switch-client -t "=$name"; else exec tmux attach-session -t "=$name"; fi
