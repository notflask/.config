# vague.nvim for fzf + bat
set -gx BAT_THEME vague
set -gx FZF_DEFAULT_OPTS "\
  --highlight-line \
  --info=inline-right \
  --ansi \
  --layout=reverse \
  --border=none \
  --color=bg+:#252530 \
  --color=bg:-1 \
  --color=border:#606079 \
  --color=fg:#cdcdcd \
  --color=fg+:#cdcdcd \
  --color=gutter:-1 \
  --color=header:#6e94b2 \
  --color=hl+:#7e98e8 \
  --color=hl:#6e94b2 \
  --color=info:#606079 \
  --color=marker:#7fa563 \
  --color=pointer:#c48282 \
  --color=prompt:#6e94b2 \
  --color=query:#cdcdcd:regular \
  --color=scrollbar:#252530 \
  --color=separator:#252530 \
  --color=spinner:#e8b589 \
"
