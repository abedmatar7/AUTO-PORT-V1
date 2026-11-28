#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

TOOLS_BIN="${WORK_DIR}/tools_bin"
mkdir -p "$TOOLS_BIN"

log "Installing system packages for Android ROM porting..."
sudo apt-get update -qq
sudo apt-get install -y -qq \
  aria2 attr brotli cpio curl e2fsprogs erofs-utils file git \
  jq lz4 p7zip-full python3 python3-pip rsync unzip wget xz-utils \
  zstd android-sdk-libsparse-utils android-sdk-ext4-utils \
  openjdk-17-jre-headless || true

# Install payload-dumper-go for fast OTA payload.bin extraction
if ! command -v payload-dumper-go >/dev/null 2>&1 && [ ! -x "${TOOLS_BIN}/payload-dumper-go" ]; then
  log "Downloading payload-dumper-go..."
  PD_URL="$(curl -fsSL https://api.github.com/repos/ssut/payload-dumper-go/releases/latest \
    | jq -r '.assets[] | select(.name | test("linux_amd64\\.tar\\.gz$")) | .browser_download_url' | head -n1)"
  if [ -n "$PD_URL" ]; then
    curl -fsSL "$PD_URL" -o "${TOOLS_BIN}/pd.tar.gz"
    tar -xzf "${TOOLS_BIN}/pd.tar.gz" -C "$TOOLS_BIN"
    rm -f "${TOOLS_BIN}/pd.tar.gz"
    chmod +x "${TOOLS_BIN}/payload-dumper-go" || true
  else
    warn "Could not fetch payload-dumper-go release URL; will fall back to BrinaOS tools if available."
  fi
fi

# Add tools_bin to GITHUB_PATH if running inside GitHub Actions
if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$TOOLS_BIN" >> "$GITHUB_PATH"
fi

log "Environment setup complete."
