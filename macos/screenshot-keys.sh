#!/usr/bin/env bash
# screenshot-keys.sh – legt fest, was ⇧⌘3 (Bildschirm) und ⇧⌘4 (Bereich) tun.
#   copy   in die Zwischenablage kopieren; mit ⌃ dazu als Datei sichern
#   file   macOS-Standard: als Datei sichern; mit ⌃ dazu kopieren
set -euo pipefail

plain=1179648   # ⇧⌘
control=1441792 # ⌃⇧⌘
case ${1:-} in
  copy) file=$control copy=$plain ;;
  file) file=$plain copy=$control ;;
  *) echo "usage: $0 copy|file" >&2; exit 2 ;;
esac

# id, Zeichen, Tastencode, Zusatztasten
key() {
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$1" "<dict>
    <key>enabled</key><true/>
    <key>value</key><dict>
      <key>type</key><string>standard</string>
      <key>parameters</key><array><integer>$2</integer><integer>$3</integer><integer>$4</integer></array>
    </dict></dict>"
}
key 28 51 20 "$file" # Bildschirm sichern
key 29 51 20 "$copy" # Bildschirm kopieren
key 30 52 21 "$file" # Bereich sichern
key 31 52 21 "$copy" # Bereich kopieren
# Ohne Abmelden übernehmen
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
