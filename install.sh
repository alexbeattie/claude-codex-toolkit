#!/usr/bin/env bash
# Install the toolkit: copy bin/ to ~/.codex/bin and put it on your PATH.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="${HX_HOME:-$HOME/.codex}/bin"

mkdir -p "$DEST"
cp "$HERE"/bin/* "$DEST"/
chmod +x "$DEST"/ai-usage "$DEST"/codex-plan "$DEST"/codex-usage \
  "$DEST"/claude-usage "$DEST"/codex-which "$DEST"/codex-api \
  "$DEST"/codex-chatgpt "$DEST"/hx "$DEST"/hx-scout "$DEST"/hx-tmux

echo "Installed to $DEST"

PATH_LINE="export PATH=\"\$HOME/.codex/bin:\$PATH\""
for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
  [ -f "$rc" ] || continue
  if ! grep -qF '.codex/bin' "$rc"; then
    printf '\n# claude-codex-toolkit\n%s\n' "$PATH_LINE" >> "$rc"
    echo "Added PATH entry to $rc"
  fi
done

echo "Open a new terminal (or 'source ~/.zshrc') and try: ai-usage"
