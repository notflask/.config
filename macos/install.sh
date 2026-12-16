#!/usr/bin/env bash
# install.sh (macOS) – Programme (Brewfile), Dotfiles, Shell und
# Systemeinstellungen. Jeder Schritt darf beliebig oft laufen.
#
#   Neuer Mac (holt das Repo nach ~/dotfiles):
#     curl -fsSL https://raw.githubusercontent.com/notflask/.config/master/macos/install.sh | bash
#   Danach / zum Aktualisieren:
#     ~/dotfiles/macos/install.sh
#   Nur die Dotfiles verlinken:
#     ~/dotfiles/macos/install.sh links
#   Rückgängig machen:
#     ~/dotfiles/macos/undo.sh
set -euo pipefail

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$HOME/.cargo/bin:$HOME/.local/bin:$PATH"

step() { printf '\n\033[1;34m── %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }

[ "$(uname)" = Darwin ] || { echo "das ist kein macOS" >&2; exit 1; }

here=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)
# Über curl | bash gestartet: Homebrew (bringt git über die Command Line
# Tools mit), Repo klonen und das Skript von dort neu starten. Eingaben
# (Passwort, Rückfragen) kommen vom Terminal, nicht aus der Pipe.
if [ ! -f "$here/Brewfile" ]; then
  dotfiles=${DOTFILES:-$HOME/dotfiles}
  step "Homebrew"
  command -v brew >/dev/null || /bin/bash -c \
    "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" </dev/tty
  step "Dotfiles nach $dotfiles"
  if [ -d "$dotfiles/.git" ]; then git -C "$dotfiles" pull --ff-only || warn "git pull fehlgeschlagen"
  else git clone https://github.com/notflask/.config "$dotfiles"; fi
  exec bash "$dotfiles/macos/install.sh" "$@" </dev/tty
fi

# Vorhandenes sichern, dann Verweis ins Repo setzen
link() {
  local src=$1 dst=$2
  mkdir -p "$(dirname "$dst")"
  if [ -e "$dst" ] && [ ! -L "$dst" ]; then
    mv "$dst" "$dst.bak-$(date +%s)"; warn "$dst gesichert als .bak"
  fi
  ln -sfn "$src" "$dst"
}

# Jede Datei einzeln verlinken: in den Zielordnern liegen auch Dinge, die
# nicht ins Repo gehören (fisher- und tmux-Plugins, Zustand der Programme)
link_tree() {
  local from=$1 to=$2 file
  while IFS= read -r -d '' file; do
    link "$file" "$to/${file#"$from"/}"
  done < <(find "$from" -type f ! -name .DS_Store -print0)
}

link_dotfiles() {
  step "Dotfiles verlinken"
  local name file dst
  for name in aerospace bat btop fish git hammerspoon nvim tmux yazi zed; do
    link_tree "$here/.config/$name" "$HOME/.config/$name"
  done
  link_tree "$here/home" "$HOME"
  link_tree "$here/vscode" "$HOME/Library/Application Support/Code/User"
  # Nur einzelne Dateien: daneben liegen Zugangsdaten
  for file in gh/config.yml opencode/opencode.jsonc opencode/AGENTS.md; do
    link "$here/.config/$file" "$HOME/.config/$file"
  done
  link "$here/lazygit/config.yml" "$HOME/Library/Application Support/lazygit/config.yml"
  # Karabiner ersetzt seine Datei beim Speichern: den ganzen Ordner verlinken
  link "$here/.config/karabiner" "$HOME/.config/karabiner"
  # Herdr schreibt seine Dateien selbst: nur kopieren, was noch fehlt
  while IFS= read -r -d '' file; do
    dst=$HOME/.config/herdr-app/${file#"$here/.config/herdr-app/"}
    [ -e "$dst" ] || { mkdir -p "$(dirname "$dst")"; cp "$file" "$dst"; }
  done < <(find "$here/.config/herdr-app" -type f -print0)
}

# Stand vor dem ersten Lauf sichern, für undo.sh. Vorhandenes bleibt, sonst
# würde ein zweiter Lauf den ursprünglichen Stand überschreiben.
save_original() {
  local orig=${DOTFILES_ORIGINAL:-$HOME/.local/state/dotfiles-backup/original}
  [ -d "$orig" ] && return 0
  step "Bisherigen Stand sichern: $orig"
  mkdir -p "$orig"
  defaults export com.apple.dock "$orig/dock.plist"
  defaults export com.apple.WindowManager "$orig/windowmanager.plist"
  osascript -e 'tell application "System Events" to get autohide menu bar of dock preferences' >"$orig/menubar" ||
    warn "Menüleiste nicht gesichert"
  dscl . -read "/Users/$USER" UserShell | awk '{print $2}' >"$orig/shell"
  [ ! -f "$HOME/.config/aerospace/aerospace.toml" ] ||
    cp "$HOME/.config/aerospace/aerospace.toml" "$orig/aerospace.toml"
}

save_original
if [ "${1:-}" = links ]; then link_dotfiles; exit 0; fi

step "Homebrew und Programme"
command -v brew >/dev/null ||
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
brew bundle --file "$here/Brewfile"

step "Oh My Zsh und tmux-Plugin-Manager"
[ -d "$HOME/.oh-my-zsh" ] || git clone --depth 1 https://github.com/ohmyzsh/ohmyzsh "$HOME/.oh-my-zsh"
[ -d "$HOME/.tmux/plugins/tpm" ] || git clone --depth 1 https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"

link_dotfiles

step "tmux: Plugins laden"
tmux start-server \; source-file "$HOME/.config/tmux/tmux.conf" 2>/dev/null || true
"$HOME/.tmux/plugins/tpm/bin/install_plugins" >/dev/null || warn "tmux-Plugins nicht geladen (in tmux: Prefix+I)"

step "bat: Farbschema einlesen"
bat cache --build >/dev/null || warn "bat cache fehlgeschlagen"

step "Fish: Standard-Shell, PATH, fisher-Plugins, Tide-Einstellungen"
fish_bin=/opt/homebrew/bin/fish
grep -qx "$fish_bin" /etc/shells || echo "$fish_bin" | sudo tee -a /etc/shells >/dev/null
[ "$(dscl . -read "/Users/$USER" UserShell | awk '{print $2}')" = "$fish_bin" ] ||
  chsh -s "$fish_bin" || warn "chsh fehlgeschlagen – von Hand: chsh -s $fish_bin"
# fish liest /etc/paths, kennt Homebrew unter /opt/homebrew aber nicht
fish -c 'fish_add_path -U /opt/homebrew/bin /opt/homebrew/sbin ~/.cargo/bin ~/.local/bin'
fish -c 'type -q fisher || curl -fsSL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source
  fisher update >/dev/null && source ~/.config/fish/tide.fish' || warn "fisher/Tide nicht eingerichtet"

step "Systemeinstellungen (Dock, Menüleiste, Schreibtisch)"
# Dock praktisch aus: erscheint erst nach 1000 s am Rand (⌥⌘D zeigt es), nichts angeheftet
defaults write com.apple.dock autohide -bool true
defaults write com.apple.dock autohide-delay -float 1000
defaults write com.apple.dock autohide-time-modifier -float 0.25
defaults write com.apple.dock show-recents -bool false
defaults write com.apple.dock tilesize -int 41
defaults write com.apple.dock orientation -string bottom
defaults write com.apple.dock persistent-apps -array
defaults write com.apple.dock persistent-others -array
defaults write com.apple.WindowManager EnableTiledWindowMargins -bool false
# Keine Symbole auf dem Schreibtisch (Dateien bleiben in ~/Desktop)
defaults write com.apple.WindowManager StandardHideDesktopIcons -bool true
osascript -e 'tell application "System Events" to set autohide menu bar of dock preferences to true' >/dev/null ||
  warn "Menüleiste: von Hand automatisch ausblenden (Systemeinstellungen)"
killall Dock 2>/dev/null || true
# ⇧⌘3 und ⇧⌘4 kopieren, mit ⌃ dazu wird gesichert
"$here/screenshot-keys.sh" copy || warn "Bildschirmfoto-Kurzbefehle nicht gesetzt"

step "Fertig"
cat <<TXT
  Einmal von Hand:
  - Nicht über Homebrew: Herdr, ChatGPT/Codex, MotiveWave, OpenMarket, PyCharm,
    mizu
  - Von den Shell-Configs benutzt: nvm, SDKMAN, rustup, Foundry
  - git config --global user.name / user.email (steht nicht im Repo)
  - AeroSpace und Hammerspoon starten, Bedienungshilfen erlauben
  - Karabiner-Elements starten, Treiber/Systemerweiterung und Eingabeüberwachung erlauben
  - Helium: chrome://extensions → Entwicklermodus → „Entpackte Erweiterung laden“ →
    ⌘⇧G, $here/helium-theme
  - einmal ab- und wieder anmelden (fish als Shell)
TXT
