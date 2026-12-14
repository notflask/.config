#!/bin/sh
# Dauer-Vollbild: jedes Fenster geht in den macOS-Vollbildmodus (grüner Knopf),
# sobald es den Fokus bekommt.
#   toggle   ein-/ausschalten (Caps+⌘F)
#   apply    aktuelles Fenster anpassen (on-focus-changed)
# Nach dem Ausschalten verlässt jedes Fenster den Vollbildmodus, wenn man es das
# nächste Mal ansteuert – aber nur Fenster, die dieses Skript hineingesetzt hat.
# Schwebende Fenster (Dialoge, Starter, Bild-im-Bild) bleiben, wie sie sind.
state=$HOME/.local/state/aerospace
flag=$state/always-fullscreen
ours=$state/fullscreen-windows # je Fenster eine leere Datei, Name = window-id

focused() { aerospace list-windows --focused --format '%{window-id} %{window-layout}' 2>/dev/null; }

# Was mit dem Fenster zu tun ist: on, off oder nichts
todo() {
  case $1 in
    *' macos_native_fullscreen') [ -e "$flag" ] || [ ! -e "$ours/${1%% *}" ] || echo off ;;
    '' | *' floating' | *' macos_native_'*) ;;
    *) [ ! -e "$flag" ] || echo on ;;
  esac
}

apply() {
  before=$(focused)
  [ -n "$(todo "$before")" ] || return 0
  # Mitten im Wechsel verwirft macOS den Befehl, AeroSpace hält ihn aber für
  # erledigt. Darum warten, bis der Wechsel fertig ist und der Fokus noch stimmt.
  sleep "${1:-0.9}"
  [ "$(focused)" = "$before" ] || return 0
  id=${before%% *}
  case $(todo "$before") in
    on) aerospace macos-native-fullscreen on --window-id "$id" && mkdir -p "$ours" && : >"$ours/$id" ;;
    off) aerospace macos-native-fullscreen off --window-id "$id" && rm -f "$ours/$id" ;;
  esac
}

case $1 in
  apply) apply ;;
  toggle)
    mkdir -p "$state"
    if [ -e "$flag" ]; then rm -f "$flag"; else : >"$flag"; fi
    apply 0.1 ;;
  *) echo "usage: $0 toggle|apply" >&2; exit 2 ;;
esac
