#!/usr/bin/env bash
# tinycast-black.sh – baut Tinycast mit tiefschwarzem Hintergrund und einer
# Partikelkugel als Diktat-Anzeige (tinycast/), und ersetzt
# /Applications/Tinycast.app. Braucht das volle Xcode 27 (App Store).
#
#   ./tinycast-black.sh            neueste Version bauen und installieren
#   ./tinycast-black.sh v0.19.1    bestimmte Version
#   ./tinycast-black.sh prepare    nur Quelltext holen und anpassen
#
# Eigene Builds aktualisieren sich nicht selbst: für Updates erneut ausführen.
# Zurück zum Original: brew install --cask --force tinycast
set -euo pipefail

extra=$(cd "$(dirname "$0")" && pwd)/tinycast

src=${TINYCAST_SRC:-$HOME/.cache/tinycast-black/src}
out=${src%/*}/build
app=/Applications/Tinycast.app
id=com.abueammar.tinycast
identity="Tinycast Self-Signed"
xcode=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}

step() { printf '\n\033[1;34m── %s\033[0m\n' "$*"; }
die() { printf '\033[1;31m  ✗ %s\033[0m\n' "$*" >&2; exit 1; }

only_prepare=false
[ "${1:-}" = prepare ] && { only_prepare=true; shift; }

step "Quelltext"
url=https://github.com/abue-ammar/tinycast
tag=${1:-$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$url/releases/latest" | sed 's|.*/tag/||')}
case $tag in v[0-9]*) ;; *) die "Version nicht erkannt: $tag" ;; esac
rm -rf "$src"; mkdir -p "$src"
git clone -q --depth 1 --branch "$tag" "$url" "$src"
echo "  $tag"

step "Hintergrund: 40 % Schwarz → 100 %"
theme=$src/Tinycast/DesignSystem/Theme.swift
old='panelScrim = adaptive(dark: .srgbInk(0, alpha: 0.40)'
new='panelScrim = adaptive(dark: .srgbInk(0, alpha: 1.0)'
[ "$(grep -cF "$old" "$theme")" = 1 ] || die "Stelle in Theme.swift nicht gefunden – Tinycast hat sich geändert"
sed -i '' "s/panelScrim = adaptive(dark: \.srgbInk(0, alpha: 0\.40)/panelScrim = adaptive(dark: .srgbInk(0, alpha: 1.0)/" "$theme"
grep -qF "$new" "$theme" || die "Anpassung fehlgeschlagen"

step "Diktat: Partikelkugel am Mauszeiger"
git -C "$src" apply "$extra/dictation.patch" || die "dictation.patch passt nicht – Tinycast hat sich geändert"
cat "$extra/VoiceOrb.swift" >>"$src/Tinycast/Features/Dictation/UI/DictationPanel.swift"
git -C "$src" diff --stat
$only_prepare && exit 0

[ -d "$xcode" ] || die "Xcode fehlt: aus dem App Store installieren und einmal öffnen"
export DEVELOPER_DIR=$xcode

step "Signatur"
# Immer dieselbe Signatur, sonst vergisst macOS die Bedienungshilfen-Freigabe
if ! security find-identity -p codesigning | grep -qF "$identity"; then
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
  pass=$(/usr/bin/openssl rand -hex 16)
  cat >"$tmp/cert.conf" <<CONF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $identity
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$tmp/cert.conf" \
    -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
    -name "$identity" -out "$tmp/id.p12" -passout "pass:$pass"
  # Nur codesign darf den Schlüssel benutzen
  security import "$tmp/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$pass" -T /usr/bin/codesign
fi

step "Bauen (dauert einige Minuten)"
log=${out%/*}/build.log
xcodebuild -project "$src/Tinycast.xcodeproj" -scheme Tinycast -configuration Release \
  -derivedDataPath "$out" MARKETING_VERSION="${tag#v}" build >"$log" 2>&1 ||
  { grep -E 'error:' "$log" | head -20 >&2; die "Build fehlgeschlagen, siehe $log"; }
built=$out/Build/Products/Release/Tinycast.app
codesign --verify --deep --strict "$built" || die "Signatur ungültig"
[ "$(defaults read "$built/Contents/Info" CFBundleIdentifier)" = "$id" ] || die "Falsche Bundle-ID"

step "Installieren"
osascript -e 'tell application "Tinycast" to quit' 2>/dev/null || true
for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq Tinycast || break; sleep 1; done
if pgrep -xq Tinycast; then die "Tinycast läuft noch – beenden und erneut ausführen"; fi
# Homebrew und Tinycast selbst würden sonst wieder das Original einspielen
brew list --cask tinycast >/dev/null 2>&1 && brew uninstall --cask tinycast
defaults write "$id" automaticallyCheckForUpdates -bool false
[ ! -e "$app" ] || trash "$app"
ditto "$built" "$app"
# Eigene Erweiterung: Prozessliste (in den Einstellungen unter Extensions einschalten)
ditto "$extra/processes" "$HOME/Library/Application Support/$id/extensions/processes"
open "$app"
echo "  fertig: Tinycast ${tag#v}, schwarz. Bedienungshilfen einmal neu erlauben."
