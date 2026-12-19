<h2><img src="./assets/.config.svg" alt="" width="40" align="absmiddle" />&nbsp;&nbsp;.config</h2>

**Meine Konfigurationsdateien für Niri, Hyprland, Neovim und Windows**

Ich wechsle das Hintergrundbild, und matugen färbt Terminal, Sperrbildschirm, Benachrichtigungen und Editor passend um. Mit `sync.sh` landen die Änderungen wieder im Repo.

### So funktioniert’s

- `linux/`, `macos/` und `windows/` spiegeln jeweils die Ordner des Systems.
- matugen erzeugt aus dem Hintergrundbild die Farben für Ghostty, Hyprland, Mako, GTK, Emacs und mehr.
- `sync.sh` holt die aktuellen Configs ins Repo. Unter NixOS sind sie verlinkt, dann gibt es nichts zu kopieren.

### Configs ins Repo holen

```bash
git clone https://github.com/notflask/.config.git
cd .config
./sync.sh          # alles
./sync.sh nvim     # nur einen Abschnitt
```

Unter WSL legt `WIN_USER` fest, aus welchem Windows-Benutzer kopiert wird.

[Linux](linux/.config) · [macOS](macos/.config) · [Windows](windows/) · [matugen-Vorlagen](linux/.config/matugen/templates)
