#!/usr/bin/env bash
set -euo pipefail

TARGET_CLANG="14"
TARGET_RUST="1.86.0"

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

if command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
else
  SUDO=""
fi

echo "==> Installing system packages..."
$SUDO apt-get update
$SUDO apt-get install -y --no-install-recommends \
  ca-certificates \
  curl \
  build-essential \
  pkg-config \
  clang-${TARGET_CLANG}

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

echo "==> Verifying versions..."
if ! command -v clang-${TARGET_CLANG} >/dev/null 2>&1; then
  echo "ERROR: clang-${TARGET_CLANG} not found after installation." >&2
  exit 1
fi

CLANG_VER="$(clang-${TARGET_CLANG} --version | head -n1)"
RUSTC_VER="$(rustc --version)"

echo "clang-${TARGET_CLANG}: ${CLANG_VER}"
echo "rustc: ${RUSTC_VER}"

if [[ "${RUSTC_VER}" != "rustc ${TARGET_RUST}"* ]]; then
  echo "ERROR: rustc version mismatch, expected ${TARGET_RUST}" >&2
  exit 1
fi

cat <<'EOF'

Environment configured.
For this repo, run with:
  CC=clang-14 CXX=clang++-14 ./run_all_performance.sh

EOF
