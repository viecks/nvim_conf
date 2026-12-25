#!/bin/sh
# Neovim config installer (macOS / mainstream Linux distributions)
#
# Usage:
#   sh -c "$(curl -fsSL https://raw.githubusercontent.com/viecks/nvim_conf/main/install.sh)"
#   sh -c "$(curl -fsSL https://raw.githubusercontent.com/viecks/nvim_conf/main/install.sh)" -- --update
#
# Environment:
#   NVIM_CONF_REPO   Git repository URL (default: https://github.com/viecks/nvim_conf.git)
#   NVIM_CONF_REF    Branch, tag or commit to install (default: main)
#   NVIM_CONF_DIR    Target config directory (default: $XDG_CONFIG_HOME/nvim or ~/.config/nvim)
#   NVIM_VERSION     Neovim release tag for tarball fallback (default: v0.13.0)
#   NVIM_CONF_LSP    Same as --lsp (default: auto)

set -eu

REPO_DEFAULT="https://github.com/viecks/nvim_conf.git"
NVIM_CONF_REPO="${NVIM_CONF_REPO:-$REPO_DEFAULT}"
NVIM_CONF_REF="${NVIM_CONF_REF:-main}"
NVIM_VERSION="${NVIM_VERSION:-v0.13.0}"
FZF_VERSION="${FZF_VERSION:-0.76.0}"
LUA_LS_VERSION="${LUA_LS_VERSION:-3.19.4}"

if [ -n "${XDG_CONFIG_HOME:-}" ]; then
  DEFAULT_CONF_DIR="$XDG_CONFIG_HOME/nvim"
else
  DEFAULT_CONF_DIR="$HOME/.config/nvim"
fi
NVIM_CONF_DIR="${NVIM_CONF_DIR:-$DEFAULT_CONF_DIR}"

FORCE=0
NO_DEPS=0
DRY_RUN=0
UPDATE=0
LSP_MODE="${NVIM_CONF_LSP:-auto}"

BIN_DIR="$HOME/.local/bin"
PATH_HAS_LOCAL_BIN=0
TMP_DIR=""
STAGE_DIR=""
BACKUP_PATH=""
PACK_BACKUP_PATH=""
MISSING_NOTES=""
APT_UPDATED=0

OS=""
OS_TAG=""
ARCH=""
ARCH_X64=""
ARCH_FZF=""
PM="none"
IS_ALPINE=0
NVIM_BIN=""

log() { printf '[nvim-conf] %s\n' "$*"; }
warn() { printf '[nvim-conf] WARN: %s\n' "$*" >&2; }
die() { printf '[nvim-conf] ERROR: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
add_missing() {
  if [ -z "$MISSING_NOTES" ]; then
    MISSING_NOTES="$1"
  else
    case "; $MISSING_NOTES;" in
      *"; $1;"*) ;;
      *) MISSING_NOTES="$MISSING_NOTES; $1" ;;
    esac
  fi
}

usage() {
  cat <<'EOF'
Install the lightweight Neovim config (official LSP + fixed plugin lockfile).

Usage:
  install.sh [options]

Options:
  --update             Update an existing git-managed config and sync plugins
                       (fast-forward + autostash local changes; skips deps/LSP)
  --force              Back up and replace an existing repo with local changes (install only)
  --no-deps            Skip system dependencies and LSP installation (config+plugins only)
  --lsp MODE           LSP installation: auto (default), all, none, or comma list (go,lua,rust)
  --dry-run            Print detected environment and planned actions, change nothing
  -h, --help           Show this help

Environment:
  NVIM_CONF_REPO       Repository URL (default: https://github.com/viecks/nvim_conf.git)
  NVIM_CONF_REF        Branch, tag, or commit (default: main)
  NVIM_CONF_DIR        Config directory (default: $XDG_CONFIG_HOME/nvim or ~/.config/nvim)
  NVIM_VERSION         Neovim fallback release (default: v0.13.0)
  NVIM_CONF_LSP        Default value for --lsp

Existing config directory: it is moved to <dir>.bak.<timestamp> before installing.
EOF
}

cleanup() {
  if [ -n "${STAGE_DIR:-}" ] && [ -e "$STAGE_DIR" ]; then
    rm -rf "$STAGE_DIR"
  fi
  if [ -n "${TMP_DIR:-}" ] && [ -d "$TMP_DIR" ]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup 0 1 2 15

choose_tmpdir() {
  if command -v mktemp >/dev/null 2>&1; then
    TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/nvim-install.XXXXXX")
  else
    TMP_DIR="${TMPDIR:-/tmp}/nvim-install.$$"
    mkdir -p "$TMP_DIR"
  fi
}
choose_tmpdir

# ---------- CLI parsing ----------

while [ $# -gt 0 ]; do
  case "$1" in
    --update) UPDATE=1 ;;
    --force) FORCE=1 ;;
    --no-deps) NO_DEPS=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --lsp)
      [ $# -ge 2 ] || die "--lsp requires a value (auto|all|none|go,lua,rust)"
      shift
      LSP_MODE="$1"
      ;;
    --lsp=*) LSP_MODE="${1#*=}" ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1 (use --help)" ;;
  esac
  shift
done

if [ "$UPDATE" -eq 1 ] && [ "$FORCE" -eq 1 ]; then
  die "--force cannot be combined with --update (update never discards local changes)"
fi

case "$LSP_MODE" in
  auto|all|none) ;;
  *)
    case ",$LSP_MODE," in
      *,go,*|*,lua,*|*,rust,*)
        # Check each comma-separated item is known
        old_ifs=$IFS
        IFS=','
        for item in $LSP_MODE; do
          case "$item" in go|lua|rust) ;; *) IFS=$old_ifs; die "Invalid --lsp value: $LSP_MODE" ;; esac
        done
        IFS=$old_ifs
        ;;
      *) die "Invalid --lsp value: $LSP_MODE (use auto|all|none|go,lua,rust)" ;;
    esac
    ;;
esac

# Normalize target directory to an absolute path without trailing slash
case "$NVIM_CONF_DIR" in
  /*) ;;
  *) NVIM_CONF_DIR="$(pwd)/$NVIM_CONF_DIR" ;;
esac
while [ "$NVIM_CONF_DIR" != "/" ] && [ "${NVIM_CONF_DIR%/}" != "$NVIM_CONF_DIR" ]; do
  NVIM_CONF_DIR="${NVIM_CONF_DIR%/}"
done
[ -n "$NVIM_CONF_DIR" ] || die "NVIM_CONF_DIR is empty"
[ "$NVIM_CONF_DIR" != "/" ] || die "Refusing to use / as NVIM_CONF_DIR"

# Ensure user-local bin is ahead in this script; remember whether user's shell has it
case ":${PATH:-}:" in
  *":$BIN_DIR:"*) PATH_HAS_LOCAL_BIN=1 ;;
  *) PATH="$BIN_DIR:$PATH"; export PATH; PATH_HAS_LOCAL_BIN=0 ;;
esac

# ---------- OS / arch / package manager detection ----------

case "$(uname -s 2>/dev/null || true)" in
  Darwin)
    OS="macos"
    OS_TAG="darwin"
    ;;
  Linux)
    OS="linux"
    OS_TAG="linux"
    ;;
  *)
    die "Unsupported operating system: $(uname -s 2>/dev/null || echo unknown). Supports macOS and Linux."
    ;;
esac

case "$(uname -m 2>/dev/null || true)" in
  x86_64|amd64)
    ARCH="x86_64"
    ARCH_X64="x64"
    ARCH_FZF="amd64"
    ;;
  arm64|aarch64)
    ARCH="arm64"
    ARCH_X64="arm64"
    ARCH_FZF="arm64"
    ;;
  *)
    die "Unsupported architecture: $(uname -m 2>/dev/null || echo unknown). Supports x86_64 and arm64/aarch64."
    ;;
esac

if [ "$OS" = "macos" ]; then
  if have brew; then PM="brew"; fi
else
  for candidate in apt-get dnf yum pacman zypper apk; do
    if have "$candidate"; then
      PM="$candidate"
      break
    fi
  done
  if [ -f /etc/alpine-release ] || have apk; then
    IS_ALPINE=1
  fi
fi

if [ "$DRY_RUN" -eq 1 ]; then
  log "Dry run; no changes will be made."
  printf '  mode:            %s\n' "$(if [ "$UPDATE" -eq 1 ]; then echo update; else echo install; fi)"
  printf '  config dir:      %s\n' "$NVIM_CONF_DIR"
  printf '  existing config: %s\n' "$(if [ -e "$NVIM_CONF_DIR" ] || [ -L "$NVIM_CONF_DIR" ]; then echo yes; else echo no; fi)"
  printf '  repo:            %s\n' "$NVIM_CONF_REPO"
  printf '  ref:             %s\n' "$NVIM_CONF_REF"
  printf '  os / arch:       %s/%s\n' "$OS_TAG" "$ARCH"
  printf '  package manager: %s\n' "$PM"
  printf '  lua/nvim deps:   %s\n' "$(if [ "$NO_DEPS" -eq 1 ]; then echo skipped; else echo checked/installed as needed; fi)"
  printf '  lsp mode:        %s\n' "$LSP_MODE"
  printf '  gopls:           %s\n' "$(command -v gopls 2>/dev/null || echo missing)"
  printf '  rust-analyzer:   %s\n' "$(command -v rust-analyzer 2>/dev/null || echo missing)"
  printf '  neovim fallback: %s\n' "$NVIM_VERSION"
  exit 0
fi

# ---------- helpers ----------

run_root() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  elif have sudo; then
    if [ -t 0 ]; then
      sudo "$@"
    elif sudo -n true 2>/dev/null; then
      sudo -n "$@"
    else
      return 1
    fi
  else
    return 1
  fi
}

pkg_install() {
  [ "$#" -gt 0 ] || return 0
  [ "$PM" != "none" ] || return 1
  case "$PM" in
    brew)
      brew install "$@"
      ;;
    apt-get)
      if [ "$APT_UPDATED" -eq 0 ]; then
        run_root env DEBIAN_FRONTEND=noninteractive apt-get update -qq || return 1
        APT_UPDATED=1
      fi
      run_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "$@"
      ;;
    dnf)
      run_root dnf install -y -q "$@"
      ;;
    yum)
      run_root yum install -y -q "$@"
      ;;
    pacman)
      run_root pacman -S --noconfirm --needed "$@"
      ;;
    zypper)
      run_root zypper --non-interactive --quiet install "$@"
      ;;
    apk)
      run_root apk add --no-cache "$@"
      ;;
    *)
      return 1
      ;;
  esac
}

download() {
  url=$1
  out=$2
  if have curl; then
    curl -fsSL --retry 3 -o "$out" "$url"
  elif have wget; then
    wget -q -O "$out" "$url"
  else
    return 1
  fi
}

nvim_ok() {
  bin=$1
  [ -x "$bin" ] || return 1
  line=$("$bin" --version 2>/dev/null | head -n 1) || return 1
  [ -n "$line" ] || return 1
  printf '%s\n' "$line" | awk '
    {
      v = $2
      sub(/^v/, "", v)
      split(v, a, ".")
      if ((a[1] + 0) > 0 || ((a[1] + 0) == 0 && (a[2] + 0) >= 13)) exit 0
      exit 1
    }'
}

fzf_ok() {
  bin=$(command -v fzf 2>/dev/null || true)
  [ -n "$bin" ] || return 1
  ver=$("$bin" --version 2>/dev/null | awk 'NR == 1 { print $1 }')
  [ -n "$ver" ] || return 1
  printf '%s\n' "$ver" | awk -F. '
    {
      if ((($1 + 0) > 0) || (($1 + 0) == 0 && ($2 + 0) >= 30)) exit 0
      exit 1
    }'
}

# ---------- dependency installation ----------

ensure_git() {
  have git && return 0
  log "git not found; trying package manager ($PM)"
  if pkg_install git; then
    hash -r 2>/dev/null || true
    have git && return 0
  fi
  if [ "$OS" = "macos" ]; then
    die "git is required. Run: xcode-select --install (or: brew install git), then rerun."
  else
    die "git is required. Install git with your package manager, then rerun."
  fi
}

ensure_downloader() {
  if have curl || have wget; then
    return 0
  fi
  if [ "$NO_DEPS" -eq 0 ] && pkg_install curl; then
    hash -r 2>/dev/null || true
    if have curl || have wget; then
      return 0
    fi
  fi
  warn "Neither curl nor wget is available; download fallbacks may fail."
}

ensure_fzf() {
  if fzf_ok; then
    log "using fzf: $(command -v fzf)"
    return 0
  fi
  if [ "$PM" != "none" ]; then
    log "installing fzf via $PM"
    if pkg_install fzf; then
      hash -r 2>/dev/null || true
      if fzf_ok; then
        log "using fzf: $(command -v fzf)"
        return 0
      fi
    fi
  fi
  log "installing fzf ${FZF_VERSION} from official release"
  asset="fzf-${FZF_VERSION}-${OS_TAG}_${ARCH_FZF}.tar.gz"
  url="https://github.com/junegunn/fzf/releases/download/v${FZF_VERSION}/${asset}"
  archive="$TMP_DIR/fzf.tar.gz"
  download "$url" "$archive" || return 1
  mkdir -p "$TMP_DIR/fzf-extract" "$BIN_DIR"
  tar -xzf "$archive" -C "$TMP_DIR/fzf-extract" || return 1
  [ -f "$TMP_DIR/fzf-extract/fzf" ] || return 1
  cp "$TMP_DIR/fzf-extract/fzf" "$BIN_DIR/fzf"
  chmod 755 "$BIN_DIR/fzf"
  hash -r 2>/dev/null || true
  fzf_ok || return 1
  log "installed fzf -> $BIN_DIR/fzf"
}

ensure_nvim() {
  if have nvim && nvim_ok "$(command -v nvim)"; then
    NVIM_BIN=$(command -v nvim)
    log "using Neovim: $("$NVIM_BIN" --version | head -n 1)"
    return 0
  fi

  old_version="none"
  if have nvim; then
    old_version=$(nvim --version 2>/dev/null | head -n 1 || true)
  fi

  if [ "$NO_DEPS" -eq 1 ]; then
    die "Neovim >= 0.13 is required (found: $old_version). Rerun without --no-deps or upgrade Neovim manually."
  fi

  if [ "$PM" != "none" ]; then
    log "installing/upgrading Neovim via $PM"
    if [ "$PM" = "brew" ]; then
      brew install neovim || brew upgrade neovim || true
    else
      pkg_install neovim || true
    fi
    hash -r 2>/dev/null || true
    if have nvim && nvim_ok "$(command -v nvim)"; then
      NVIM_BIN=$(command -v nvim)
      log "using Neovim: $("$NVIM_BIN" --version | head -n 1)"
      return 0
    fi
  fi

  if [ "$IS_ALPINE" -eq 1 ]; then
    die "Neovim >= 0.13 is not available via apk and official release tarballs are glibc-only. Install a newer Neovim (edge/testing or build from source) and rerun."
  fi

  log "installing Neovim ${NVIM_VERSION} from official release tarball"
  if [ "$OS" = "macos" ]; then
    asset="nvim-macos-${ARCH}.tar.gz"
  else
    asset="nvim-linux-${ARCH}.tar.gz"
  fi
  url="https://github.com/neovim/neovim/releases/download/${NVIM_VERSION}/${asset}"
  archive="$TMP_DIR/nvim.tar.gz"
  download "$url" "$archive" || die "Failed to download Neovim from $url"
  extract="$TMP_DIR/nvim-extract"
  mkdir -p "$extract"
  tar -xzf "$archive" -C "$extract" || die "Failed to extract Neovim archive"
  top=""
  for dir in "$extract"/*; do
    if [ -x "$dir/bin/nvim" ]; then
      top="$dir"
      break
    fi
  done
  [ -n "$top" ] || die "Could not find bin/nvim in downloaded Neovim archive"
  nvim_ok "$top/bin/nvim" || die "Downloaded Neovim is older than 0.13 (NVIM_VERSION=$NVIM_VERSION)"

  dest="$HOME/.local/opt/nvim-${NVIM_VERSION#v}-${OS_TAG}-${ARCH}"
  mkdir -p "$HOME/.local/opt" "$BIN_DIR"
  rm -rf "$dest"
  mv "$top" "$dest"

  if [ -e "$BIN_DIR/nvim" ] && [ ! -L "$BIN_DIR/nvim" ]; then
    warn "$BIN_DIR/nvim exists and is not a symlink; leaving it untouched, using $dest/bin/nvim"
    add_missing "existing non-symlink $BIN_DIR/nvim may shadow new Neovim in PATH"
  else
    rm -f "$BIN_DIR/nvim"
    ln -s "$dest/bin/nvim" "$BIN_DIR/nvim"
  fi

  NVIM_BIN="$dest/bin/nvim"
  nvim_ok "$NVIM_BIN" || die "Installed Neovim failed version validation"
  log "installed Neovim: $("$NVIM_BIN" --version | head -n 1) -> $BIN_DIR/nvim"
}

lsp_has() {
  key=$1
  case "$LSP_MODE" in
    none) return 1 ;;
    all) return 0 ;;
    auto)
      case "$key" in
        lua) return 0 ;;
        go) have go ;;
        rust) have rustup ;;
        *) return 1 ;;
      esac
      ;;
    *)
      case ",$LSP_MODE," in
        *",$key,"*) return 0 ;;
        *) return 1 ;;
      esac
      ;;
  esac
  return 1
}

ensure_lua_ls() {
  if have lua-language-server; then
    log "using lua-language-server: $(command -v lua-language-server)"
    return 0
  fi
  if [ "$PM" != "none" ]; then
    log "installing lua-language-server via $PM"
    if pkg_install lua-language-server; then
      hash -r 2>/dev/null || true
      if have lua-language-server; then
        log "using lua-language-server: $(command -v lua-language-server)"
        return 0
      fi
    fi
  fi
  log "installing lua-language-server ${LUA_LS_VERSION} from GitHub release"
  asset="lua-language-server-${LUA_LS_VERSION}-${OS_TAG}-${ARCH_X64}.tar.gz"
  url="https://github.com/LuaLS/lua-language-server/releases/download/${LUA_LS_VERSION}/${asset}"
  archive="$TMP_DIR/lua-ls.tar.gz"
  download "$url" "$archive" || return 1
  extract="$TMP_DIR/lua-ls-extract"
  mkdir -p "$extract"
  tar -xzf "$archive" -C "$extract" || return 1
  [ -x "$extract/bin/lua-language-server" ] || return 1
  dest="$HOME/.local/opt/lua-language-server"
  mkdir -p "$HOME/.local/opt" "$BIN_DIR"
  rm -rf "$dest"
  mv "$extract" "$dest"
  wrapper="$BIN_DIR/lua-language-server"
  printf '#!/bin/sh\nexec "%s/bin/lua-language-server" "$@"\n' "$dest" > "$wrapper"
  chmod 755 "$wrapper"
  hash -r 2>/dev/null || true
  log "installed lua-language-server -> $wrapper"
}

ensure_gopls() {
  if have gopls; then
    log "using gopls: $(command -v gopls)"
    return 0
  fi
  if [ "$LSP_MODE" = "auto" ] && ! have go; then
    log "skipping gopls (Go is not installed)"
    return 0
  fi
  if have go; then
    log "installing gopls via go install"
    mkdir -p "$BIN_DIR"
    if GOBIN="$BIN_DIR" go install golang.org/x/tools/gopls@latest; then
      hash -r 2>/dev/null || true
      if have gopls; then
        log "installed gopls -> $(command -v gopls)"
        return 0
      fi
    fi
  fi
  if [ "$LSP_MODE" != "auto" ] && [ "$PM" != "none" ]; then
    log "trying gopls via $PM"
    if pkg_install gopls; then
      hash -r 2>/dev/null || true
      if have gopls; then
        return 0
      fi
    fi
  fi
  return 1
}

ensure_rust_analyzer() {
  if have rust-analyzer; then
    log "using rust-analyzer: $(command -v rust-analyzer)"
    return 0
  fi
  if [ "$LSP_MODE" = "auto" ] && ! have rustup; then
    log "skipping rust-analyzer (rustup is not installed)"
    return 0
  fi
  if have rustup; then
    log "installing rust-analyzer via rustup"
    if rustup component add rust-analyzer; then
      hash -r 2>/dev/null || true
      if ! have rust-analyzer && [ -x "$HOME/.cargo/bin/rust-analyzer" ]; then
        mkdir -p "$BIN_DIR"
        rm -f "$BIN_DIR/rust-analyzer"
        ln -s "$HOME/.cargo/bin/rust-analyzer" "$BIN_DIR/rust-analyzer"
        hash -r 2>/dev/null || true
      fi
      if have rust-analyzer; then
        log "installed rust-analyzer -> $(command -v rust-analyzer)"
        return 0
      fi
    fi
  fi
  if [ "$LSP_MODE" != "auto" ] && [ "$PM" != "none" ]; then
    log "trying rust-analyzer via $PM"
    if pkg_install rust-analyzer; then
      hash -r 2>/dev/null || true
      if have rust-analyzer; then
        return 0
      fi
    fi
  fi
  return 1
}

run_lsp_setup() {
  if lsp_has lua; then
    if ! ensure_lua_ls; then
      warn "lua-language-server installation failed/skipped"
      add_missing "lua-language-server"
    fi
  fi
  if lsp_has go; then
    if ! ensure_gopls; then
      warn "gopls installation failed/skipped"
      add_missing "gopls"
    fi
  fi
  if lsp_has rust; then
    if ! ensure_rust_analyzer; then
      warn "rust-analyzer installation failed/skipped"
      add_missing "rust-analyzer"
    fi
  fi
}

# Warn (with copy-paste steps) if language servers that the config enables are still missing.
check_missing_lsp() {
  if ! have gopls; then
    warn "gopls is not installed; Go LSP will not start."
    add_missing "gopls"
    printf '%s\n' '[nvim-conf] Install gopls:' >&2
    if ! have go; then
      printf '%s\n' '  install Go first: macOS: brew install go; Linux: use your package manager or https://go.dev/dl/' >&2
    fi
    printf '%s\n' '  GOBIN="$HOME/.local/bin" go install golang.org/x/tools/gopls@latest' '  export PATH="$HOME/.local/bin:$PATH"' >&2
  fi
  if ! have rust-analyzer; then
    warn "rust-analyzer is not installed; Rust LSP will not start."
    add_missing "rust-analyzer"
    printf '%s\n' '[nvim-conf] Install rust-analyzer:' >&2
    if ! have rustup; then
      printf '%s\n' '  install rustup first: https://rustup.rs' >&2
    fi
    printf '%s\n' '  rustup component add rust-analyzer' '  export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH"' >&2
  fi
}

# Check the optional blink.cmp native fuzzy matcher; Lua fallback works without it.
check_rust_fuzzy() {
  if nvim_run --headless +'lua local ok, cmp = pcall(require, "blink.cmp"); os.exit(ok and type(cmp.library_available) == "function" and cmp.library_available() and 0 or 1)' +qa >/dev/null 2>&1; then
    return 0
  fi
  warn "blink.cmp Rust fuzzy matcher is not built; completion will fall back to Lua."
  add_missing "blink.cmp rust fuzzy"
  printf '%s\n' '[nvim-conf] Enable blink.cmp Rust fuzzy matcher:' >&2
  if ! have cargo; then
    printf '%s\n' '  install Rust toolchain (cargo): https://rustup.rs (macOS: brew install rust)' '  then restart shell or add $HOME/.cargo/bin to PATH' >&2
  fi
  printf '%s\n' "  nvim --headless +'lua require(\"blink.cmp\").build():wait()' +qa" >&2
}

# ---------- repository install / backup / replace ----------

normalize_repo() {
  printf '%s' "$1" | sed -e 's#^git@github.com:#https://github.com/#' -e 's#\.git$##' -e 's#/$##'
}

is_same_repo() {
  dir=$1
  [ -d "$dir/.git" ] || return 1
  url=$(git -C "$dir" config --get remote.origin.url 2>/dev/null || true)
  [ -n "$url" ] || return 1
  [ "$(normalize_repo "$url")" = "$(normalize_repo "$NVIM_CONF_REPO")" ]
}

fetch_ref() {
  dir=$1
  if git -C "$dir" fetch --quiet origin "refs/heads/$NVIM_CONF_REF:refs/remotes/origin/$NVIM_CONF_REF" 2>/dev/null; then
    return 0
  fi
  if git -C "$dir" fetch --quiet origin "$NVIM_CONF_REF" 2>/dev/null; then
    return 0
  fi
  git -C "$dir" fetch --quiet origin
}

clone_verified() {
  dest=$1
  rm -rf "$dest"
  git init -q "$dest" || return 1
  git -C "$dest" remote add origin "$NVIM_CONF_REPO" || return 1
  fetch_ref "$dest" || return 1
  if git -C "$dest" show-ref --verify --quiet "refs/remotes/origin/$NVIM_CONF_REF"; then
    git -C "$dest" checkout -q -B "$NVIM_CONF_REF" "origin/$NVIM_CONF_REF" || return 1
    git -C "$dest" branch --set-upstream-to="origin/$NVIM_CONF_REF" "$NVIM_CONF_REF" >/dev/null 2>&1 || true
  else
    git -C "$dest" checkout -q --detach "$NVIM_CONF_REF" 2>/dev/null || git -C "$dest" checkout -q --detach FETCH_HEAD || return 1
  fi
  if [ ! -f "$dest/init.lua" ] || [ ! -f "$dest/nvim-pack-lock.json" ] || [ ! -f "$dest/lua/config/plugins.lua" ]; then
    warn "Repository does not look like nvim_conf (missing init.lua / lua/config/plugins.lua / nvim-pack-lock.json)"
    return 1
  fi
  return 0
}

make_backup_path() {
  ts=$(date +%Y%m%d-%H%M%S)
  candidate="${NVIM_CONF_DIR}.bak.${ts}"
  i=1
  while [ -e "$candidate" ] || [ -L "$candidate" ]; do
    candidate="${NVIM_CONF_DIR}.bak.${ts}-${i}"
    i=$((i + 1))
  done
  printf '%s' "$candidate"
}

install_config() {
  parent=$(dirname "$NVIM_CONF_DIR")
  mkdir -p "$parent" || die "Cannot create directory: $parent"

  if [ -e "$NVIM_CONF_DIR" ] || [ -L "$NVIM_CONF_DIR" ]; then
    if [ ! -L "$NVIM_CONF_DIR" ] && is_same_repo "$NVIM_CONF_DIR"; then
      log "Updating existing nvim_conf repository at $NVIM_CONF_DIR"
      if ! fetch_ref "$NVIM_CONF_DIR"; then
        die "Failed to fetch $NVIM_CONF_REF from $NVIM_CONF_REPO; existing config left unchanged."
      fi
      if git -C "$NVIM_CONF_DIR" show-ref --verify --quiet "refs/remotes/origin/$NVIM_CONF_REF"; then
        target_ref="origin/$NVIM_CONF_REF"
        branch_mode=1
      else
        target_ref="$NVIM_CONF_REF"
        branch_mode=0
      fi
      target_commit=$(git -C "$NVIM_CONF_DIR" rev-parse --verify "$target_ref^{commit}" 2>/dev/null || true)
      if [ -z "$target_commit" ]; then
        target_commit=$(git -C "$NVIM_CONF_DIR" rev-parse --verify FETCH_HEAD 2>/dev/null || true)
      fi
      [ -n "$target_commit" ] || die "Cannot resolve $NVIM_CONF_REF in existing config repository."
      status=$(git -C "$NVIM_CONF_DIR" status --porcelain)
      if [ -n "$status" ] || ! git -C "$NVIM_CONF_DIR" merge-base --is-ancestor HEAD "$target_commit" 2>/dev/null; then
        if [ "$FORCE" -ne 1 ]; then
          printf '%s\n' "$status" >&2
          die "Existing config repo has local changes or diverged history. Commit/stash them, or rerun with --force to back up and replace."
        fi
        log "--force: existing repo will be backed up and replaced with a clean copy"
        # fall through to backup + fresh clone
      else
        if [ "$branch_mode" -eq 1 ]; then
          git -C "$NVIM_CONF_DIR" checkout -q -B "$NVIM_CONF_REF" "$target_commit" || die "Failed to update existing config repository."
          git -C "$NVIM_CONF_DIR" branch --set-upstream-to="origin/$NVIM_CONF_REF" "$NVIM_CONF_REF" >/dev/null 2>&1 || true
        else
          git -C "$NVIM_CONF_DIR" checkout -q --detach "$target_commit" || die "Failed to update existing config repository."
        fi
        log "Config repository updated to $(git -C "$NVIM_CONF_DIR" rev-parse --short HEAD)"
        return 0
      fi
    fi

    STAGE_DIR=$(mktemp -d "$parent/.nvim-install.XXXXXX") || die "Failed to create staging directory in $parent"
    log "Fetching $NVIM_CONF_REPO ($NVIM_CONF_REF)"
    clone_verified "$STAGE_DIR/repo" || die "Failed to fetch repository $NVIM_CONF_REPO ($NVIM_CONF_REF). Existing config was not modified."

    BACKUP_PATH=$(make_backup_path)
    log "Backing up existing config: $NVIM_CONF_DIR -> $BACKUP_PATH"
    mv "$NVIM_CONF_DIR" "$BACKUP_PATH" || die "Failed to back up existing config; nothing changed."
    if ! mv "$STAGE_DIR/repo" "$NVIM_CONF_DIR"; then
      warn "Failed to move new config into place; restoring backup"
      mv "$BACKUP_PATH" "$NVIM_CONF_DIR" || true
      BACKUP_PATH=""
      die "Failed to install new config."
    fi
    rm -rf "$STAGE_DIR"
    STAGE_DIR=""
    log "Installed config to $NVIM_CONF_DIR"
    return 0
  fi

  STAGE_DIR=$(mktemp -d "$parent/.nvim-install.XXXXXX") || die "Failed to create staging directory in $parent"
  log "Fetching $NVIM_CONF_REPO ($NVIM_CONF_REF)"
  clone_verified "$STAGE_DIR/repo" || die "Failed to fetch repository $NVIM_CONF_REPO ($NVIM_CONF_REF)."
  if ! mv "$STAGE_DIR/repo" "$NVIM_CONF_DIR"; then
    die "Failed to move config into $NVIM_CONF_DIR"
  fi
  rm -rf "$STAGE_DIR"
  STAGE_DIR=""
  log "Installed config to $NVIM_CONF_DIR"
}

apply_target_commit() {
  if [ "$branch_mode" -eq 1 ]; then
    git -C "$NVIM_CONF_DIR" checkout -q -B "$NVIM_CONF_REF" "$target_commit" || return 1
    git -C "$NVIM_CONF_DIR" branch --set-upstream-to="origin/$NVIM_CONF_REF" "$NVIM_CONF_REF" >/dev/null 2>&1 || true
  else
    git -C "$NVIM_CONF_DIR" checkout -q --detach "$target_commit" || return 1
  fi
  return 0
}

update_config() {
  [ -d "$NVIM_CONF_DIR/.git" ] || die "No git-managed config at $NVIM_CONF_DIR. Run the install command first to convert it."
  if [ ! -f "$NVIM_CONF_DIR/init.lua" ] || [ ! -f "$NVIM_CONF_DIR/lua/config/plugins.lua" ] || [ ! -f "$NVIM_CONF_DIR/nvim-pack-lock.json" ]; then
    die "Directory $NVIM_CONF_DIR is a git repo but does not look like nvim_conf; refusing to update."
  fi
  local_origin=$(git -C "$NVIM_CONF_DIR" config --get remote.origin.url 2>/dev/null || true)
  [ -n "$local_origin" ] || die "Config repository has no origin remote; cannot update."
  if [ "$(normalize_repo "$local_origin")" != "$(normalize_repo "$NVIM_CONF_REPO")" ]; then
    log "Using configured origin $local_origin for update (NVIM_CONF_REPO differs)"
  fi

  log "Updating nvim_conf at $NVIM_CONF_DIR ($NVIM_CONF_REF)"
  if ! fetch_ref "$NVIM_CONF_DIR"; then
    die "Failed to fetch $NVIM_CONF_REF from $NVIM_CONF_REPO; existing config left unchanged."
  fi

  if git -C "$NVIM_CONF_DIR" show-ref --verify --quiet "refs/remotes/origin/$NVIM_CONF_REF"; then
    target_ref="origin/$NVIM_CONF_REF"
    branch_mode=1
  else
    target_ref="$NVIM_CONF_REF"
    branch_mode=0
  fi
  target_commit=$(git -C "$NVIM_CONF_DIR" rev-parse --verify "$target_ref^{commit}" 2>/dev/null || true)
  if [ -z "$target_commit" ]; then
    target_commit=$(git -C "$NVIM_CONF_DIR" rev-parse --verify FETCH_HEAD 2>/dev/null || true)
  fi
  [ -n "$target_commit" ] || die "Cannot resolve $NVIM_CONF_REF in existing config repository."

  current_commit=$(git -C "$NVIM_CONF_DIR" rev-parse HEAD 2>/dev/null || true)
  [ -n "$current_commit" ] || die "Config repository has no HEAD commit."

  if [ "$current_commit" = "$target_commit" ]; then
    log "Config already at $(git -C "$NVIM_CONF_DIR" rev-parse --short HEAD); no config changes to apply."
    return 0
  fi

  if git -C "$NVIM_CONF_DIR" merge-base --is-ancestor "$target_commit" HEAD 2>/dev/null; then
    log "Local config HEAD is ahead of $NVIM_CONF_REF; no config changes to apply."
    return 0
  fi

  if ! git -C "$NVIM_CONF_DIR" merge-base --is-ancestor HEAD "$target_commit" 2>/dev/null; then
    die "Local config history has diverged from $NVIM_CONF_REF. Reconcile manually (e.g. git pull --rebase) or reinstall without --update."
  fi

  status=$(git -C "$NVIM_CONF_DIR" status --porcelain)
  stashed=0
  if [ -n "$status" ]; then
    log "Local changes detected; stashing before update..."
    git -C "$NVIM_CONF_DIR" stash push -u -m "nvim-conf update autostash" >/dev/null 2>&1 || die "Failed to stash local changes; config left unchanged."
    stashed=1
  fi

  if ! apply_target_commit; then
    if [ "$stashed" -eq 1 ]; then
      warn "Failed to apply update; restoring stashed local changes"
      git -C "$NVIM_CONF_DIR" stash pop >/dev/null 2>&1 || warn "Stash could not be restored automatically; check 'git -C $NVIM_CONF_DIR stash list'"
    fi
    die "Failed to update config repository."
  fi
  log "Config updated to $(git -C "$NVIM_CONF_DIR" rev-parse --short HEAD)"

  if [ "$stashed" -eq 1 ]; then
    if ! git -C "$NVIM_CONF_DIR" stash pop >/dev/null 2>&1; then
      warn "Local changes conflict with the update."
      git -C "$NVIM_CONF_DIR" status --short >&2 || true
      die "Config updated, but local changes conflict. Resolve conflicts in $NVIM_CONF_DIR, then run ':NvimConfUpdate' or 'nvim --headless +qa'. Your original changes remain in the stash."
    fi
    log "Reapplied local changes"
  fi
}

# ---------- plugins ----------

CONF_PARENT=""
CONF_APP=""
prepare_nvim_env() {
  CONF_PARENT=$(dirname "$NVIM_CONF_DIR")
  CONF_APP=$(basename "$NVIM_CONF_DIR")
  CONF_DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/$CONF_APP"
}

# Move plugin packages from older setups (e.g. mini.deps' "deps" pack) out of
# site/pack. Neovim auto-loads pack/*/start/*, so stale packs such as an old
# mini.nvim could shadow core plugins and trigger deprecation/conflict warnings.
backup_legacy_packs() {
  pack_root="$CONF_DATA_DIR/site/pack"
  [ -d "$pack_root" ] || return 0
  pack_backup_dest=""
  for pack_entry in "$pack_root"/*; do
    [ -e "$pack_entry" ] || [ -L "$pack_entry" ] || continue
    pack_name=$(basename "$pack_entry")
    [ "$pack_name" = "core" ] && continue
    case "$pack_name" in
      deps|deps.*) ;;
      *)
        log "Preserving non-core plugin package: $pack_name"
        continue
        ;;
    esac
    if [ -z "$pack_backup_dest" ]; then
      pack_ts=$(date +%Y%m%d-%H%M%S)
      pack_backup_dest="$CONF_DATA_DIR/backups/pack-$pack_ts"
      pack_idx=1
      while [ -e "$pack_backup_dest" ]; do
        pack_backup_dest="$CONF_DATA_DIR/backups/pack-$pack_ts-$pack_idx"
        pack_idx=$((pack_idx + 1))
      done
      mkdir -p "$pack_backup_dest" || die "Cannot create plugin backup directory: $pack_backup_dest"
    fi
    mv "$pack_entry" "$pack_backup_dest/$pack_name" || die "Failed to move legacy plugin package: $pack_entry"
    warn "Moved legacy plugin package '$pack_name' out of packpath to $pack_backup_dest/$pack_name"
  done
  if [ -n "$pack_backup_dest" ]; then
    PACK_BACKUP_PATH="$pack_backup_dest"
  fi
}

nvim_run() {
  XDG_CONFIG_HOME="$CONF_PARENT" NVIM_APPNAME="$CONF_APP" "$NVIM_BIN" "$@"
}

write_sync_lua() {
  cat > "$TMP_DIR/sync_plugins.lua" <<'LUA'
local cfg = vim.fn.stdpath("config")
local lock_path = cfg .. "/nvim-pack-lock.json"
local ok, lock = pcall(function()
  return vim.json.decode(table.concat(vim.fn.readfile(lock_path), "\n"))
end)
if not ok or type(lock) ~= "table" or type(lock.plugins) ~= "table" then
  io.stderr:write("Cannot read plugin lockfile: " .. lock_path .. "\n")
  os.exit(1)
end
local opt = vim.fs.joinpath(vim.fn.stdpath("data"), "site", "pack", "core", "opt")
local removed = 0
local known = {}
for name, spec in pairs(lock.plugins) do
  known[name] = true
  local dir = opt .. "/" .. name
  if vim.fn.isdirectory(dir) == 1 then
    local res = vim.system({ "git", "-C", dir, "rev-parse", "HEAD" }, { text = true }):wait()
    local head = res.code == 0 and vim.trim(res.stdout or "") or ""
    if head ~= spec.rev then
      print("Removing out-of-sync plugin: " .. name)
      vim.fn.delete(dir, "rf")
      removed = removed + 1
    end
  end
end
local ok_read, entries = pcall(vim.fn.readdir, opt)
if ok_read then
  for _, name in ipairs(entries) do
    if not known[name] then
      local dir = opt .. "/" .. name
      local stat = vim.uv.fs_lstat(dir)
      if stat and (stat.type == "directory" or stat.type == "link") then
        print("Removing stale plugin not in lockfile: " .. name)
        vim.fn.delete(dir, "rf")
        removed = removed + 1
      end
    end
  end
end
print(string.format("Removed %d out-of-sync or stale plugin(s)", removed))
LUA
}

write_verify_lua() {
  cat > "$TMP_DIR/verify_plugins.lua" <<'LUA'
local cfg = vim.fn.stdpath("config")
local lock_path = cfg .. "/nvim-pack-lock.json"
local ok, lock = pcall(function()
  return vim.json.decode(table.concat(vim.fn.readfile(lock_path), "\n"))
end)
if not ok or type(lock) ~= "table" or type(lock.plugins) ~= "table" then
  io.stderr:write("Cannot read plugin lockfile: " .. lock_path .. "\n")
  os.exit(1)
end
local opt = vim.fs.joinpath(vim.fn.stdpath("data"), "site", "pack", "core", "opt")
local missing = {}
local mismatch = {}
local extra = {}
local known = {}
local checked = 0
for name, spec in pairs(lock.plugins) do
  known[name] = true
  checked = checked + 1
  local dir = opt .. "/" .. name
  if vim.fn.isdirectory(dir) == 0 then
    table.insert(missing, name)
  else
    local res = vim.system({ "git", "-C", dir, "rev-parse", "HEAD" }, { text = true }):wait()
    local head = res.code == 0 and vim.trim(res.stdout or "") or ""
    if head ~= spec.rev then
      table.insert(mismatch, name)
    end
  end
end
local ok_read, entries = pcall(vim.fn.readdir, opt)
if ok_read then
  for _, name in ipairs(entries) do
    if not known[name] then
      local stat = vim.uv.fs_lstat(opt .. "/" .. name)
      if stat and (stat.type == "directory" or stat.type == "link") then
        table.insert(extra, name)
      end
    end
  end
end
if #missing > 0 or #mismatch > 0 or #extra > 0 then
  io.stderr:write(
    "Plugin verification failed: missing=[" .. table.concat(missing, ",") .. "] mismatch=[" .. table.concat(mismatch, ",") .. "] extra=[" .. table.concat(extra, ",") .. "]\n"
  )
  os.exit(1)
end
print(string.format("Plugins OK: %d packages match nvim-pack-lock.json", checked))
LUA
}

install_plugins() {
  prepare_nvim_env
  backup_legacy_packs
  log "Installing plugins via vim.pack (headless Neovim)..."
  if ! nvim_run --headless +qa; then
    die "Neovim headless startup failed while installing plugins. Fix the error above and rerun the installer."
  fi

  write_sync_lua
  write_verify_lua

  if ! nvim_run --headless -l "$TMP_DIR/verify_plugins.lua"; then
    warn "Plugin state is out of sync with the lockfile; removing mismatched or stale packages and retrying"
    if ! nvim_run --headless -l "$TMP_DIR/sync_plugins.lua"; then
      die "Failed to clean out-of-sync plugins."
    fi
    if ! nvim_run --headless +qa; then
      die "Neovim headless startup failed after removing out-of-sync plugins."
    fi
    if ! nvim_run --headless -l "$TMP_DIR/verify_plugins.lua"; then
      die "Plugin verification failed. Check network access to GitHub and rerun."
    fi
  fi
}

# ---------- main ----------

if [ "$UPDATE" -eq 1 ]; then
  have git || die "git is required to update the config."
  ensure_nvim
  update_config
  install_plugins
  check_rust_fuzzy

  printf '\n'
  log "Update complete."
  printf '  config:  %s (%s)\n' "$NVIM_CONF_DIR" "$(git -C "$NVIM_CONF_DIR" rev-parse --short HEAD)"
  printf '  neovim:  %s (%s)\n' "$NVIM_BIN" "$("$NVIM_BIN" --version | head -n 1)"
  if [ -n "$PACK_BACKUP_PATH" ]; then
    printf '  plugins backup: %s\n' "$PACK_BACKUP_PATH"
  fi
  if [ -n "$MISSING_NOTES" ]; then
    printf '  missing: %s\n' "$MISSING_NOTES"
  fi
  exit 0
fi

if [ "$NO_DEPS" -eq 0 ]; then
  ensure_git
  ensure_downloader
  if ! ensure_fzf; then
    warn "fzf could not be installed; fzf-lua pickers will not work until fzf is in PATH"
    add_missing "fzf"
  fi
else
  have git || die "git is required to fetch the config (even with --no-deps)."
fi

ensure_nvim

install_config

install_plugins

if [ "$NO_DEPS" -eq 0 ]; then
  run_lsp_setup
fi

check_missing_lsp
check_rust_fuzzy

printf '\n'
log "Installation complete."
printf '  config:  %s\n' "$NVIM_CONF_DIR"
printf '  neovim:  %s (%s)\n' "$NVIM_BIN" "$("$NVIM_BIN" --version | head -n 1)"
if [ -n "$BACKUP_PATH" ]; then
  printf '  backup:  %s\n' "$BACKUP_PATH"
  printf "  restore: rm -rf '%s' && mv '%s' '%s'\n" "$NVIM_CONF_DIR" "$BACKUP_PATH" "$NVIM_CONF_DIR"
fi
if [ -n "$PACK_BACKUP_PATH" ]; then
  printf '  plugins backup: %s\n' "$PACK_BACKUP_PATH"
fi
if [ -n "$MISSING_NOTES" ]; then
  printf '  missing: %s\n' "$MISSING_NOTES"
fi
if [ "$PATH_HAS_LOCAL_BIN" -eq 0 ] && [ -d "$BIN_DIR" ]; then
  printf '  note:    %s is not in your PATH; add it with: export PATH="%s:$PATH"\n' "$BIN_DIR" "$BIN_DIR"
fi
printf '  optional: Nerd Font and (on Linux) xclip/wl-clipboard are not installed automatically.\n'
