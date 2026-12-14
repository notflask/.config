#!/usr/bin/env bash
# undo.sh (macOS) – macht die Konfiguration aus install.sh rückgängig.
#
#   ./undo.sh             alles zurücksetzen (fragt vorher)
#   ./undo.sh -n          nur zeigen, was passieren würde
#   ./undo.sh settings    nur Dock, Menüleiste, Schreibtisch
#   ./undo.sh links       nur die Verweise ins Repo, alte Dateien zurück
#   ./undo.sh aerospace   nur die AeroSpace-Config
#   ./undo.sh shell       nur die Login-Shell
#
# Grundlage ist der Stand, den install.sh vor dem ersten Lauf sichert:
# ~/.local/state/dotfiles-backup/original. Fehlt davon etwas, bleibt der
# jeweilige Teil unverändert. Programme werden weder entfernt noch installiert.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
orig=${DOTFILES_ORIGINAL:-$HOME/.local/state/dotfiles-backup/original}
now=$(date +%s)
dry=false

step() { printf '\n\033[1;34m── %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }
run() { if $dry; then printf '  würde: %s\n' "$*"; else "$@"; fi; }

# Nur die genannten Schlüssel zurücksetzen: alter Wert, sonst löschen
restore_keys() {
  local domain=$1 file=$2 tmp key; shift 2
  [ -f "$file" ] || { warn "$domain: keine Sicherung, übersprungen"; return 0; }
  if $dry; then printf '  würde: %s zurücksetzen: %s\n' "$domain" "$*"; return 0; fi
  # Erst löschen, dann die alten Werte einspielen: defaults import ergänzt nur
  for key in "$@"; do defaults delete "$domain" "$key" >/dev/null 2>&1 || true; done
  tmp=$(mktemp)
  /usr/bin/python3 -I - "$tmp" "$file" "$@" <<'PY'
import plistlib, sys
target, original, *keys = sys.argv[1:]
old = plistlib.load(open(original, "rb"))
plistlib.dump({k: old[k] for k in keys if k in old}, open(target, "wb"))
PY
  defaults import "$domain" "$tmp"
  rm -f "$tmp"
}

undo_settings() {
  step "Dock, Menüleiste, Schreibtisch"
  restore_keys com.apple.dock "$orig/dock.plist" autohide autohide-delay \
    autohide-time-modifier show-recents tilesize orientation persistent-apps persistent-others
  restore_keys com.apple.WindowManager "$orig/windowmanager.plist" \
    EnableTiledWindowMargins StandardHideDesktopIcons
  case $(cat "$orig/menubar" 2>/dev/null || true) in
    true | false)
      run osascript -e "tell application \"System Events\" to set autohide menu bar of dock preferences to $(cat "$orig/menubar")" ||
        warn "Menüleiste von Hand umstellen (Systemeinstellungen)" ;;
    *) warn "Menüleiste: keine Sicherung, übersprungen" ;;
  esac
  run killall Dock || true
  run "$here/screenshot-keys.sh" file || warn "Bildschirmfoto-Kurzbefehle nicht zurückgesetzt"
}

# Verweis entfernen, aber nur wenn er in dieses Repo zeigt; die älteste
# Sicherung (.bak-<Sekunden>) ist die Datei von vor dem ersten install.sh
unlink_one() {
  local src=$1 dst=$2 bak
  [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ] || return 0
  run rm "$dst"
  for bak in "$dst".bak-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]; do
    [ -e "$bak" ] && run mv "$bak" "$dst"
    break
  done
}

unlink_tree() {
  local from=$1 to=$2 file
  while IFS= read -r -d '' file; do
    unlink_one "$file" "$to/${file#"$from"/}"
  done < <(find "$from" -type f ! -name .DS_Store -print0)
}

undo_links() {
  step "Verweise ins Repo"
  local name
  for name in aerospace bat fish git hammerspoon nvim tmux yazi zed; do
    unlink_tree "$here/.config/$name" "$HOME/.config/$name"
  done
  unlink_tree "$here/home" "$HOME"
  unlink_tree "$here/vscode" "$HOME/Library/Application Support/Code/User"
  unlink_one "$here/.config/karabiner" "$HOME/.config/karabiner"
}

undo_aerospace() {
  step "AeroSpace"
  local conf=$HOME/.config/aerospace/aerospace.toml
  [ -f "$orig/aerospace.toml" ] || { warn "keine Sicherung, übersprungen"; return 0; }
  # Zeigt die Config noch ins Repo, erst den Verweis lösen (sonst würde cp
  # die Datei im Repo überschreiben)
  unlink_one "$here/.config/aerospace/aerospace.toml" "$conf"
  if [ -f "$conf" ] && ! cmp -s "$conf" "$orig/aerospace.toml"; then
    run cp "$conf" "$conf.before-undo-$now"
  fi
  run mkdir -p "$(dirname "$conf")"
  run cp "$orig/aerospace.toml" "$conf"
  if command -v aerospace >/dev/null; then run aerospace reload-config --no-gui || warn "AeroSpace neu starten"; fi
}

undo_shell() {
  step "Login-Shell"
  local old
  old=$(cat "$orig/shell" 2>/dev/null || true)
  [ -n "$old" ] || { warn "keine Sicherung, übersprungen"; return 0; }
  [ "$(dscl . -read "/Users/$USER" UserShell | awk '{print $2}')" = "$old" ] ||
    run chsh -s "$old" || warn "von Hand: chsh -s $old"
}

main() {
  local part=all answer
  while [ $# -gt 0 ]; do
    case $1 in
      -n | --dry-run) dry=true ;;
      -h | --help) sed -n '2,14s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
      all | settings | links | aerospace | shell) part=$1 ;;
      *) echo "Unbekannt: $1 (siehe --help)" >&2; exit 2 ;;
    esac
    shift
  done
  [ "$(uname)" = Darwin ] || { echo "das ist kein macOS" >&2; exit 1; }
  if ! $dry; then
    printf 'Konfiguration zurücksetzen (%s)? [j/N] ' "$part"
    read -r answer || answer=
    case $answer in j | J | y | Y) ;; *) echo "Abgebrochen."; exit 1 ;; esac
  fi
  if [ "$part" = all ]; then
    undo_settings; undo_links; undo_aerospace; undo_shell
  else
    "undo_$part"
  fi
  step "Fertig"
  echo "  Unverändert: installierte Programme, fish-Plugins und Tide, Dateien von Herdr."
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; fi
