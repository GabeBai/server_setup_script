#!/usr/bin/env bash
set -euo pipefail

TARGET_CLANG="14"
TARGET_RUST="1.86.0"
OH_MY_ZSH_DIR="${HOME}/.oh-my-zsh"
ZSH_CUSTOM="${ZSH_CUSTOM:-${OH_MY_ZSH_DIR}/custom}"
SSH_KEY_PATH="${HOME}/.ssh/id_ed25519"

if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  source /etc/os-release
else
  echo "ERROR: cannot read /etc/os-release" >&2
  exit 1
fi

if [[ "${ID:-}" != "ubuntu" ]]; then
  echo "ERROR: this script is for Ubuntu. Detected ID=${ID:-unknown}" >&2
  exit 1
fi

if ! command -v apt-get >/dev/null 2>&1; then
  echo "ERROR: apt-get not found. This script currently supports Ubuntu only." >&2
  exit 1
fi

if command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
else
  SUDO=""
fi

run_as_root() {
  if [[ -n "${SUDO}" ]]; then
    "${SUDO}" "$@"
  else
    "$@"
  fi
}

install_plugin() {
  local repo="$1"
  local dir="$2"

  if [[ ! -d "${dir}" ]]; then
    git clone --depth=1 "${repo}" "${dir}"
  else
    git -C "${dir}" pull --ff-only
  fi
}

ensure_clang_symlink() {
  local link_name="$1"
  local versioned_binary="$2"
  local target_path

  if ! target_path="$(command -v "${versioned_binary}")"; then
    echo "ERROR: ${versioned_binary} not found after installation." >&2
    exit 1
  fi

  run_as_root mkdir -p /usr/local/bin
  run_as_root ln -sfn "${target_path}" "/usr/local/bin/${link_name}"
  echo "/usr/local/bin/${link_name} -> ${target_path}"
}

ensure_ssh_public_key() {
  local host_name comment

  mkdir -p "${HOME}/.ssh"
  chmod 700 "${HOME}/.ssh"

  if ! command -v ssh-keygen >/dev/null 2>&1; then
    echo "ERROR: ssh-keygen not found after installation." >&2
    exit 1
  fi

  host_name="$(hostname -f 2>/dev/null || hostname)"
  comment="${USER:-$(id -un)}@${host_name}"

  if [[ ! -f "${SSH_KEY_PATH}" ]]; then
    echo "==> Generating SSH key at ${SSH_KEY_PATH}..."
    ssh-keygen -t ed25519 -C "${comment}" -f "${SSH_KEY_PATH}" -N ""
  elif [[ ! -f "${SSH_KEY_PATH}.pub" ]]; then
    echo "==> Restoring missing public key from ${SSH_KEY_PATH}..."
    ssh-keygen -y -f "${SSH_KEY_PATH}" > "${SSH_KEY_PATH}.pub"
    chmod 644 "${SSH_KEY_PATH}.pub"
  else
    echo "==> Reusing existing SSH key at ${SSH_KEY_PATH}..."
  fi

  echo
  echo "SSH public key (${SSH_KEY_PATH}.pub):"
  cat "${SSH_KEY_PATH}.pub"
  echo
}

configure_zsh() {
  local zshrc tmp

  if [[ ! -d "${OH_MY_ZSH_DIR}" ]]; then
    echo "==> Installing oh-my-zsh..."
    RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
      sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
  fi

  mkdir -p "${ZSH_CUSTOM}/plugins"

  echo "==> Installing zsh plugins..."
  install_plugin "https://github.com/zsh-users/zsh-autosuggestions" \
    "${ZSH_CUSTOM}/plugins/zsh-autosuggestions"
  install_plugin "https://github.com/zsh-users/zsh-syntax-highlighting" \
    "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting"
  install_plugin "https://github.com/zsh-users/zsh-completions" \
    "${ZSH_CUSTOM}/plugins/zsh-completions"

  zshrc="${HOME}/.zshrc"
  touch "${zshrc}"

  if grep -q "### PERFASSURE ZSH SETUP BEGIN" "${zshrc}"; then
    tmp="$(mktemp)"
    awk '
      BEGIN {skip=0}
      /### PERFASSURE ZSH SETUP BEGIN/ {skip=1; next}
      /### PERFASSURE ZSH SETUP END/ {skip=0; next}
      skip==0 {print}
    ' "${zshrc}" > "${tmp}"
    mv "${tmp}" "${zshrc}"
  fi

  cat >> "${zshrc}" <<'EOF'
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
}

echo "==> Installing system packages..."
run_as_root apt-get update
run_as_root apt-get install -y --no-install-recommends \
  ca-certificates \
  curl \
  build-essential \
  pkg-config \
  clang-${TARGET_CLANG} \
  git \
  fzf \
  openssh-client \
  zsh

echo "==> Installing rustup (if needed)..."
if ! command -v rustup >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
    | sh -s -- -y --profile minimal
fi

RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}"
CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}"
# shellcheck disable=SC1090
source "${CARGO_HOME}/env"

echo "==> Installing Rust toolchain ${TARGET_RUST}..."
rustup toolchain install "${TARGET_RUST}" --profile minimal
rustup default "${TARGET_RUST}"

echo "==> Configuring clang symlinks..."
ensure_clang_symlink "clang" "clang-${TARGET_CLANG}"
ensure_clang_symlink "clang++" "clang++-${TARGET_CLANG}"

echo "==> Configuring zsh environment..."
configure_zsh

echo "==> Ensuring SSH public key..."
ensure_ssh_public_key

echo "==> Verifying versions..."
if ! command -v clang-${TARGET_CLANG} >/dev/null 2>&1; then
  echo "ERROR: clang-${TARGET_CLANG} not found after installation." >&2
  exit 1
fi

CLANG_VER="$(clang-${TARGET_CLANG} --version | head -n1)"
DEFAULT_CLANG_VER="$(clang --version | head -n1)"
RUSTC_VER="$(rustc --version)"

echo "clang-${TARGET_CLANG}: ${CLANG_VER}"
echo "clang: ${DEFAULT_CLANG_VER}"
echo "rustc: ${RUSTC_VER}"

if [[ "${RUSTC_VER}" != "rustc ${TARGET_RUST}"* ]]; then
  echo "ERROR: rustc version mismatch, expected ${TARGET_RUST}" >&2
  exit 1
fi

cat <<'EOF'

Environment configured.
Open a new terminal or run:
  exec zsh

For this repo, you can now run with:
  CC=clang CXX=clang++ ./run_all_performance.sh

EOF
