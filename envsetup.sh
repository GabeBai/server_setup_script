#!/usr/bin/env bash
set -euo pipefail

if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  source /etc/os-release
fi

if command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
else
  SUDO=""
fi

echo "==> Installing zsh and common tools..."
if command -v apt-get >/dev/null 2>&1; then
  $SUDO apt-get update
  $SUDO apt-get install -y --no-install-recommends zsh git curl fzf
else
  echo "ERROR: apt-get not found. This script currently supports Ubuntu/Debian only." >&2
  exit 1
fi

OH_MY_ZSH_DIR="${HOME}/.oh-my-zsh"
ZSH_CUSTOM="${ZSH_CUSTOM:-${OH_MY_ZSH_DIR}/custom}"

if [[ ! -d "${OH_MY_ZSH_DIR}" ]]; then
  echo "==> Installing oh-my-zsh..."
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
fi

mkdir -p "${ZSH_CUSTOM}/plugins"

install_plugin() {
  local repo="$1"
  local dir="$2"
  if [[ ! -d "$dir" ]]; then
    git clone --depth=1 "$repo" "$dir"
  else
    git -C "$dir" pull --ff-only
  fi
}

echo "==> Installing zsh plugins..."
install_plugin "https://github.com/zsh-users/zsh-autosuggestions" \
  "${ZSH_CUSTOM}/plugins/zsh-autosuggestions"
install_plugin "https://github.com/zsh-users/zsh-syntax-highlighting" \
  "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting"
install_plugin "https://github.com/zsh-users/zsh-completions" \
  "${ZSH_CUSTOM}/plugins/zsh-completions"

ZSHRC="${HOME}/.zshrc"
touch "$ZSHRC"

if grep -q "### PERFASSURE ZSH SETUP BEGIN" "$ZSHRC"; then
  # Replace existing managed block.
  tmp="$(mktemp)"
  awk '
    BEGIN {skip=0}
    /### PERFASSURE ZSH SETUP BEGIN/ {skip=1; next}
    /### PERFASSURE ZSH SETUP END/ {skip=0; next}
    skip==0 {print}
  ' "$ZSHRC" > "$tmp"
  mv "$tmp" "$ZSHRC"
fi

cat >> "$ZSHRC" <<'EOF'
### PERFASSURE ZSH SETUP BEGIN
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="robbyrussell"
plugins=(
  git
  fzf
  zsh-autosuggestions
  zsh-syntax-highlighting
  zsh-completions
)

if [ -d "$HOME/.oh-my-zsh" ]; then
  source "$HOME/.oh-my-zsh/oh-my-zsh.sh"
fi

autoload -Uz compinit
compinit

# Better completion matching: case-insensitive and partial.
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}' 'r:|=*' 'l:|=*'
### PERFASSURE ZSH SETUP END
EOF

if [[ "${SHELL:-}" != "$(command -v zsh)" ]]; then
  echo "==> Setting default shell to zsh..."
  chsh -s "$(command -v zsh)" || true
fi

echo
echo "Done. Open a new terminal or run:"
echo "  exec zsh"
