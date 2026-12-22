#!/usr/bin/env bash
# Installs everything Shipwright needs and runs no check. The dev container,
# Claude Code cloud (CLOUD-SETUP.md and .claude/settings.json), Google
# Antigravity Remote Agents (.agents/environment.json), and Codex Cloud all run
# it, so it is safe to run again.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export DEBIAN_FRONTEND=noninteractive

NODE_VERSION=20.19.0
LLVM_COV_VERSION=0.9.4
CARGO_BIN="${CARGO_HOME:-$HOME/.cargo}/bin"
export PATH="$CARGO_BIN:/opt/dotnet:/opt/dart-sdk/bin:$PATH"

as_root() { if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi; }

persist_env() {
  local name="$1" value="$2" profile="/etc/profile.d/shipwright-env.sh" line hook rc
  export "$name=$value"
  [ -z "${CLAUDE_ENV_FILE:-}" ] || printf 'export %s=%q\n' "$name" "$value" >> "$CLAUDE_ENV_FILE"
  [ -f "$profile" ] || printf '#!/usr/bin/env bash\n' | as_root tee "$profile" >/dev/null
  as_root chmod 0644 "$profile"
  line="$(printf 'export %s=%q' "$name" "$value")"
  grep -Fqx "$line" "$profile" || printf '%s\n' "$line" | as_root tee -a "$profile" >/dev/null
  hook="[ -f $profile ] && . $profile"
  for rc in "$HOME/.bashrc" "$HOME/.profile"; do
    if [ ! -f "$rc" ] || ! grep -Fqx "$hook" "$rc"; then
      { printf '%s\n' "$hook"; if [ -f "$rc" ]; then cat "$rc"; fi; } > "$rc.tmp" && mv "$rc.tmp" "$rc"
    fi
  done
  if ! grep -Fqx "$name=$value" /etc/environment 2>/dev/null; then
    as_root sed -i "/^${name}=/d" /etc/environment 2>/dev/null || true
    printf '%s=%s\n' "$name" "$value" | as_root tee -a /etc/environment >/dev/null
  fi
}

install_node() {
  local arch=x64 tmp
  if command -v node >/dev/null; then
    case "$(node --version)" in v20.* | v22.* | v24.*) return ;; esac
  fi
  [ "$(uname -m)" = x86_64 ] || arch=arm64
  tmp="$(mktemp -d)"
  curl -fsSL --retry 3 "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-${arch}.tar.xz" -o "$tmp/node.tar.xz"
  as_root tar -xJf "$tmp/node.tar.xz" -C /usr/local --strip-components=1 --no-same-owner
  rm -rf "$tmp"
}

install_pnpm() {
  command -v pnpm >/dev/null && return
  npm install --global pnpm
}

install_rust() {
  if ! command -v rustup >/dev/null; then
    curl -fsSL --retry 3 https://sh.rustup.rs | sh -s -- -y --no-modify-path --profile minimal --default-toolchain stable
  fi
  rustup toolchain install stable --profile minimal --component rustfmt,clippy,llvm-tools-preview
  rustup default stable
  if [ "$(cargo llvm-cov --version 2>/dev/null || true)" != "cargo-llvm-cov ${LLVM_COV_VERSION}" ]; then
    local triple tmp
    case "$(uname -m)" in x86_64) triple=x86_64-unknown-linux-gnu ;; *) triple=aarch64-unknown-linux-gnu ;; esac
    tmp="$(mktemp -d)"
    curl -fsSL --retry 3 "https://github.com/taiki-e/cargo-llvm-cov/releases/download/v${LLVM_COV_VERSION}/cargo-llvm-cov-${triple}.tar.gz" -o "$tmp/llvm-cov.tar.gz"
    tar -xzf "$tmp/llvm-cov.tar.gz" -C "$tmp"
    mkdir -p "$CARGO_BIN"
    mv "$tmp"/cargo-llvm-cov* "$CARGO_BIN/"
    rm -rf "$tmp"
  fi
}

install_dotnet() {
  if dotnet --list-sdks 2>/dev/null | grep -q '^9\.0\.'; then return; fi
  local tmp
  tmp="$(mktemp -d)"
  curl -fsSL --retry 3 https://builds.dotnet.microsoft.com/dotnet/scripts/v1/dotnet-install.sh -o "$tmp/dotnet-install.sh"
  as_root bash "$tmp/dotnet-install.sh" --channel 9.0 --install-dir /opt/dotnet --no-path >/dev/null
  rm -rf "$tmp"
  persist_env DOTNET_ROOT /opt/dotnet
}

install_dart() {
  command -v dart >/dev/null && return
  local arch=x64 tmp
  [ "$(uname -m)" = x86_64 ] || arch=arm64
  tmp="$(mktemp -d)"
  curl -fsSL --retry 3 "https://storage.googleapis.com/dart-archive/channels/stable/release/latest/sdk/dartsdk-linux-${arch}-release.zip" -o "$tmp/dart.zip"
  unzip -q "$tmp/dart.zip" -d "$tmp"
  as_root rm -rf /opt/dart-sdk
  as_root mv "$tmp/dart-sdk" /opt/dart-sdk
  rm -rf "$tmp"
}

install_js_deps() {
  local stamp="node_modules/.setup-lock.sha256" current
  current="$(sha256sum pnpm-lock.yaml | awk '{print $1}')"
  if [ ! -f "$stamp" ] || [ "$(cat "$stamp")" != "$current" ]; then
    pnpm install --frozen-lockfile
    printf '%s\n' "$current" > "$stamp"
  fi
  if [ ! -d tools/validate-manifest/node_modules ]; then
    npm --prefix tools/validate-manifest install --no-audit --no-fund
  fi
}

if [ "$(uname -s)" = Linux ]; then
  if ! command -v make >/dev/null || ! command -v curl >/dev/null || ! command -v unzip >/dev/null || ! command -v xz >/dev/null; then
    as_root apt-get update
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y \
      -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold \
      build-essential ca-certificates curl libicu-dev make unzip xz-utils
  fi
  pids=()
  install_node & pids+=("$!")
  install_rust & pids+=("$!")
  install_dotnet & pids+=("$!")
  install_dart & pids+=("$!")
  failed=0
  for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
  [ "$failed" = 0 ] || exit 1
  install_pnpm
fi

install_js_deps

for tool in rustup cargo rustc rustfmt cargo-fmt cargo-clippy clippy-driver cargo-llvm-cov node npm npx pnpm dotnet dart; do
  command -v "$tool" >/dev/null || continue
  target="$(command -v "$tool")"
  [ "$target" = "/usr/local/bin/$tool" ] && continue
  as_root ln -sf "$target" "/usr/local/bin/$tool"
done
