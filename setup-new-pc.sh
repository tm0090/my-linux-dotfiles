#!/usr/bin/env bash
# One-shot Arch-based setup for the dotfiles repo:
#   1. Install/confirm dotfile dependencies with pacman
#   2. Optionally run the official interactive Dux installer
#   3. Clone or sync ~/dotfiles, back up conflicts, stow selected configs
#   4. Install the mpv-conf config
set -euo pipefail

if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
  SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
else
  SCRIPT_DIR=""
fi

is_git_checkout() {
  local dir="$1"
  local top
  [[ -d "$dir" ]] || return 1
  command -v git >/dev/null 2>&1 || return 1
  top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || return 1
  [[ "$(cd -- "$top" && pwd -P)" == "$(cd -- "$dir" && pwd -P)" ]]
}

# Use the repo containing this script only when it is a real Git checkout.
# A downloaded ZIP extraction falls back to ~/dotfiles, which gets cloned below.
if [[ -n "$SCRIPT_DIR" && -f "$SCRIPT_DIR/fish/.config/fish/config.fish" ]] && is_git_checkout "$SCRIPT_DIR"; then
  DEFAULT_DOTFILES_DIR="$SCRIPT_DIR"
else
  DEFAULT_DOTFILES_DIR="$HOME/dotfiles"
fi
REPO_URL="${DOTFILES_REPO_URL:-https://github.com/tm0090/my-linux-dotfiles.git}"
DOTFILES_DIR="${DOTFILES_DIR:-$DEFAULT_DOTFILES_DIR}"
DRY_RUN=0
RUN_DEPS=1
RUN_DOTS=1
RUN_MPV=1
DUX_MODE="ask"
BACKUP_DIR=""
DEPS_STATUS="skipped"
DOTS_STATUS="skipped"
MPV_STATUS="skipped"
DUX_STATUS="skipped"

STOW_PACKAGES=(fish fastfetch kitty)
ARCH_PACKAGES=(
  git stow curl unzip fontconfig
  fish fastfetch kitty
  mpv yt-dlp ffmpeg scrcpy android-tools libpulse python
)
ARCH_COMMANDS=(
  git stow fish fastfetch kitty fc-cache
  curl unzip mpv yt-dlp scrcpy adb pactl python3
)
MPV_CONF_INSTALL_URL="https://raw.githubusercontent.com/tm0090/mpv-conf/main/install.sh"
DUX_INSTALL_URL="${DUX_INSTALL_URL:-https://install.duxlabs.dev}"

usage() {
  cat <<'EOF'
Usage: setup-new-pc.sh [options]

One-shot Arch-based setup: installs dotfile dependencies with pacman,
optionally runs the official interactive Dux installer, restores selected
dotfiles, and installs mpv-conf.

Options:
  -n, --dry-run           Show what would be done without changing anything
      --skip-packages     Skip dependency package installation
      --skip-deps         Alias for --skip-packages
      --skip-dots         Skip dotfile restore
      --skip-mpv          Skip mpv-conf installation
      --dux               Run the official Dux installer without prompting
      --no-dux, --skip-dux
                          Skip the Dux installer without prompting
      --repo-url URL      Dotfiles Git remote to clone/fetch
      --dotfiles-dir DIR  Dotfiles checkout path (default: repo root or ~/dotfiles)
  -h, --help              Show this help

Restored dotfiles:
  stow: fish, fastfetch, kitty
  copy: niri configs, mochiy-pop-one Japanese font + font cache refresh
EOF
}

log() { printf '\n==> %s\n' "$*"; }
info() { printf '  %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

while (($#)); do
  case "$1" in
    -n|--dry-run)
      DRY_RUN=1
      ;;
    --skip-packages|--skip-deps)
      RUN_DEPS=0
      ;;
    --skip-dots|--skip-dotfiles)
      RUN_DOTS=0
      ;;
    --skip-mpv)
      RUN_MPV=0
      ;;
    --dux)
      DUX_MODE="yes"
      ;;
    --no-dux|--skip-dux)
      DUX_MODE="no"
      ;;
    --repo-url)
      [[ $# -ge 2 ]] || die "--repo-url needs a value"
      REPO_URL="$2"
      shift
      ;;
    --repo-url=*)
      REPO_URL="${1#*=}"
      ;;
    --dotfiles-dir)
      [[ $# -ge 2 ]] || die "--dotfiles-dir needs a value"
      DOTFILES_DIR="$2"
      shift
      ;;
    --dotfiles-dir=*)
      DOTFILES_DIR="${1#*=}"
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'ERROR: unknown option: %s\n\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if (( !RUN_DEPS && !RUN_DOTS && !RUN_MPV )) && [[ "$DUX_MODE" == "no" ]]; then
  die "Nothing to do: all setup stages are disabled."
fi

if [[ -z "${HOME:-}" || "$HOME" == "/" ]]; then
  die "HOME is not set to a normal user directory."
fi

if ((EUID == 0)); then
  die "Run this as your normal user, not root. Package steps call sudo themselves."
fi

# Back up an existing conflicting path into a single timestamped directory.
backup_path() {
  local path="$1"
  local rel="${path#"$HOME"/}"
  [[ "$rel" != "$path" ]] || rel="$(basename -- "$path")"

  if ((DRY_RUN)); then
    info "[dry-run] would back up: $rel"
    return 0
  fi

  if [[ -z "$BACKUP_DIR" ]]; then
    local stamp
    stamp="$(date +%Y%m%d-%H%M%S)"
    BACKUP_DIR="$HOME/dotfiles-backup-$stamp"
    local n=1
    while [[ -e "$BACKUP_DIR" || -L "$BACKUP_DIR" ]]; do
      BACKUP_DIR="$HOME/dotfiles-backup-$stamp-$n"
      n=$((n + 1))
    done
    mkdir -p "$BACKUP_DIR"
    printf '  Replaced files will be backed up to %s\n' "$BACKUP_DIR"
  fi

  local dst="$BACKUP_DIR/$rel"
  mkdir -p "$(dirname -- "$dst")"
  mv -- "$path" "$dst"
  info "backed up: $rel"
}

is_arch_linux() {
  local id="" like="" word
  if [[ -r /etc/os-release ]]; then
    id="$(. /etc/os-release >/dev/null 2>&1; printf '%s' "${ID:-}")"
    like="$(. /etc/os-release >/dev/null 2>&1; printf '%s' "${ID_LIKE:-}")"
  fi
  for word in $id $like; do
    case "$word" in
      arch|archlinux|cachyos|manjaro|endeavouros|garuda|artix)
        return 0
        ;;
    esac
  done
  command -v pacman >/dev/null 2>&1
}

verify_commands() {
  local cmd missing=()
  for cmd in "${ARCH_COMMANDS[@]}"; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  if ((${#missing[@]})); then
    warn "Missing commands after dependency install: ${missing[*]}"
  else
    info "All dotfile dependencies are present."
  fi
}

install_dependencies() {
  log "Installing dotfile dependencies"

  if ! is_arch_linux; then
    if ((DRY_RUN)); then
      info "[dry-run] non-Arch system detected; would skip dependency package install"
      DEPS_STATUS="dry-run"
    else
      warn "Dependency installation currently supports Arch-based distros only; skipping."
      DEPS_STATUS="skipped (not Arch-based)"
    fi
    return 0
  fi

  if ((DRY_RUN)); then
    info "[dry-run] sudo pacman -Syu --needed --noconfirm ${ARCH_PACKAGES[*]}"
    DEPS_STATUS="dry-run"
    return 0
  fi

  command -v pacman >/dev/null 2>&1 || die "pacman is required to install dependencies."
  command -v sudo >/dev/null 2>&1 || die "sudo is required to install packages with pacman."

  local pkg missing=()
  for pkg in "${ARCH_PACKAGES[@]}"; do
    if ! pacman -Q "$pkg" >/dev/null 2>&1; then
      missing+=("$pkg")
    fi
  done

  if ((${#missing[@]} == 0)); then
    info "All required dependency packages are already installed."
    DEPS_STATUS="already installed"
    verify_commands
    return 0
  fi

  info "Missing packages: ${missing[*]}"
  local rc=0
  if sudo pacman -Syu --needed --noconfirm "${missing[@]}"; then
    DEPS_STATUS="installed"
    verify_commands
  else
    rc=$?
    warn "Package installation exited with status $rc; continuing with the rest of setup."
    DEPS_STATUS="FAILED (exit $rc)"
  fi
}

maybe_install_dux() {
  log "Dux installer"

  if [[ "$DUX_MODE" == "no" ]]; then
    info "Skipping Dux."
    DUX_STATUS="skipped"
    return 0
  fi

  if ((DRY_RUN)); then
    case "$DUX_MODE" in
      yes)
        info "[dry-run] curl -fsSL $DUX_INSTALL_URL | sh"
        ;;
      ask)
        info "[dry-run] would ask whether to run: curl -fsSL $DUX_INSTALL_URL | sh"
        ;;
    esac
    DUX_STATUS="dry-run"
    return 0
  fi

  local run_installer=0
  case "$DUX_MODE" in
    yes)
      run_installer=1
      ;;
    ask)
      local input="/dev/stdin"
      if [[ ! -t 0 ]]; then
        input="/dev/tty"
      fi
      if { true <"$input"; } 2>/dev/null; then
        local answer=""
        info "The official Dux installer is interactive."
        read -r -p "Install Dux using the official installer? [y/N] " answer <"$input" || answer=""
        case "$answer" in
          y|Y|yes|YES) run_installer=1 ;;
          *) ;;
        esac
      else
        info "Non-interactive shell; skipping Dux prompt. Use --dux to install it."
      fi
      ;;
  esac

  if ((run_installer == 0)); then
    info "Skipping Dux."
    DUX_STATUS="skipped"
    return 0
  fi

  if ! command -v curl >/dev/null 2>&1; then
    warn "curl is required to run the Dux installer."
    DUX_STATUS="skipped (curl missing)"
    return 0
  fi

  local rc=0
  if curl -fsSL "$DUX_INSTALL_URL" | sh; then
    DUX_STATUS="finished"
  else
    rc=$?
    warn "Dux installer exited with status $rc; continuing."
    DUX_STATUS="FAILED (exit $rc)"
  fi
}

install_mpv_conf() {
  log "Installing mpv-conf"

  if ((DRY_RUN)); then
    info "[dry-run] curl -fsSL $MPV_CONF_INSTALL_URL | sh -s -- --install"
    MPV_STATUS="dry-run"
    return 0
  fi

  local cmd missing=()
  for cmd in curl unzip mpv; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  if ((${#missing[@]})); then
    warn "Skipping mpv-conf: missing ${missing[*]}."
    MPV_STATUS="skipped (missing ${missing[*]})"
    return 0
  fi

  local rc=0
  if curl -fsSL "$MPV_CONF_INSTALL_URL" | sh -s -- --install; then
    MPV_STATUS="installed"
  else
    rc=$?
    warn "mpv-conf installer exited with status $rc; continuing."
    MPV_STATUS="FAILED (exit $rc)"
  fi
}

clone_dotfiles() {
  if ((DRY_RUN)); then
    info "[dry-run] git clone $REPO_URL $DOTFILES_DIR"
    return 0
  fi
  command -v git >/dev/null 2>&1 || die "git is not installed; install it and rerun."
  [[ ! -e "$DOTFILES_DIR" || ( -d "$DOTFILES_DIR" && -z "$(ls -A -- "$DOTFILES_DIR")" ) ]] || {
    die "$DOTFILES_DIR exists but is not a Git checkout. Move it aside or pass --dotfiles-dir."
  }
  if [[ -d "$DOTFILES_DIR" ]]; then
    rmdir -- "$DOTFILES_DIR"
  fi
  mkdir -p "$(dirname -- "$DOTFILES_DIR")"
  GIT_TERMINAL_PROMPT=0 git clone "$REPO_URL" "$DOTFILES_DIR"
}

sync_dotfiles() {
  log "Syncing dotfiles repo"

  if [[ ! -e "$DOTFILES_DIR" ]] || { [[ -d "$DOTFILES_DIR" ]] && [[ -z "$(ls -A -- "$DOTFILES_DIR")" ]]; }; then
    clone_dotfiles
    return 0
  fi

  if ! is_git_checkout "$DOTFILES_DIR"; then
    die "$DOTFILES_DIR exists but is not a Git checkout. Move it aside or pass --dotfiles-dir."
  fi

  # fish rewrites this generated state file on startup. Older checkouts tracked
  # it; discard tracked churn so syncing can proceed, then clean up the stale link.
  local fish_vars="fish/.config/fish/fish_variables"
  if git -C "$DOTFILES_DIR" ls-files --error-unmatch "$fish_vars" >/dev/null 2>&1; then
    if [[ -n "$(git -C "$DOTFILES_DIR" status --porcelain -- "$fish_vars")" ]]; then
      if ((DRY_RUN)); then
        info "[dry-run] would reset generated $fish_vars"
      else
        git -C "$DOTFILES_DIR" checkout -- "$fish_vars" 2>/dev/null || true
      fi
    fi
  fi

  local dirty
  dirty="$(git -C "$DOTFILES_DIR" status --porcelain -- . ":(exclude)$fish_vars" 2>/dev/null || true)"
  if [[ -n "$dirty" ]]; then
    if ((DRY_RUN)); then
      warn "$DOTFILES_DIR has uncommitted changes; a real run would stop here."
      return 0
    fi
    git -C "$DOTFILES_DIR" status --short >&2 || true
    die "Dotfiles repo has uncommitted changes. Commit or stash them, then rerun."
  fi

  if ((DRY_RUN)); then
    info "[dry-run] git -C $DOTFILES_DIR fetch --prune origin"
    info "[dry-run] git -C $DOTFILES_DIR checkout main && git merge --ff-only origin/main"
    return 0
  fi

  GIT_TERMINAL_PROMPT=0 git -C "$DOTFILES_DIR" fetch --prune origin || die "Could not fetch dotfiles from origin."
  git -C "$DOTFILES_DIR" checkout -q main || die "Could not switch dotfiles repo to main."
  git -C "$DOTFILES_DIR" merge --ff-only -q origin/main || {
    die "Cannot fast-forward $DOTFILES_DIR to origin/main. Resolve local commits first."
  }

  # fish_variables is per-machine state now. If this pull removed it from the
  # repo, delete the stow link left behind so fish can create a local file.
  local repo_fish_vars home_fish_vars
  repo_fish_vars="$(cd -- "$DOTFILES_DIR" && pwd -P)/fish/.config/fish/fish_variables"
  home_fish_vars="$HOME/.config/fish/fish_variables"
  if [[ ! -e "$repo_fish_vars" && -L "$home_fish_vars" ]]; then
    if [[ "$(readlink -f -- "$home_fish_vars" 2>/dev/null || true)" == "$repo_fish_vars" ]]; then
      rm -f -- "$home_fish_vars"
      info "Removed stale fish_variables link; fish will recreate it as local state."
    fi
  fi
}

is_repo_link() {
  local dest="$1" src="$2"
  local dest_real src_real
  [[ -L "$dest" ]] || return 1
  dest_real="$(readlink -f -- "$dest" 2>/dev/null || true)"
  src_real="$(readlink -f -- "$src" 2>/dev/null || true)"
  [[ -n "$dest_real" && "$dest_real" == "$src_real" ]]
}

stow_package() {
  local pkg="$1"
  local rel_top=".config/$pkg"
  local pkg_src="$DOTFILES_DIR/$pkg/$rel_top"
  local target_root="$HOME/$rel_top"
  local rel src dest srcdir

  [[ -d "$pkg_src" ]] || die "Repo package '$pkg' not found at $pkg_src"

  if [[ -L "$target_root" ]]; then
    if [[ "$(readlink -f -- "$target_root" 2>/dev/null || true)" == "$(readlink -f -- "$pkg_src")" ]]; then
      info "$rel_top is already a directory symlink to the repo; leaving it as-is."
      return 0
    fi
    backup_path "$target_root"
    if ((DRY_RUN)); then
      info "[dry-run] stow --no-folding -d $DOTFILES_DIR -t $HOME $pkg"
      return 0
    fi
  elif [[ -e "$target_root" && ! -d "$target_root" ]]; then
    backup_path "$target_root"
    if ((DRY_RUN)); then
      info "[dry-run] stow --no-folding -d $DOTFILES_DIR -t $HOME $pkg"
      return 0
    fi
  fi

  # Clear conflicting subdirectories/symlinks inside the package target.
  while IFS= read -r -d '' srcdir; do
    rel="${srcdir#"$pkg_src"/}"
    dest="$target_root/$rel"
    if [[ -L "$dest" ]]; then
      if ! is_repo_link "$dest" "$srcdir"; then
        backup_path "$dest"
      fi
    elif [[ -e "$dest" && ! -d "$dest" ]]; then
      backup_path "$dest"
    fi
  done < <(find "$pkg_src" -mindepth 1 -type d -print0 | sort -z)

  # Clear conflicting files/symlinks; leave correct links and unrelated files alone.
  while IFS= read -r -d '' src; do
    rel="${src#"$pkg_src"/}"
    dest="$target_root/$rel"
    if is_repo_link "$dest" "$src"; then
      continue
    fi
    if [[ -e "$dest" || -L "$dest" ]]; then
      backup_path "$dest"
    fi
  done < <(find "$pkg_src" -type f -print0 | sort -z)

  if ((DRY_RUN)); then
    info "[dry-run] stow --no-folding -d $DOTFILES_DIR -t $HOME $pkg"
  else
    stow --no-folding -v -d "$DOTFILES_DIR" -t "$HOME" "$pkg"
  fi
}

copy_tree() {
  local src_root="$1" dst_root="$2" label="$3"
  local rel src dest srcdir
  local copied=0 backed_up=0 unchanged=0

  [[ -d "$src_root" ]] || die "Missing repo directory: $src_root"
  info "Restoring $label -> $dst_root"

  if [[ -L "$dst_root" ]]; then
    backup_path "$dst_root"
    if ((DRY_RUN)); then
      info "[dry-run] would create $dst_root and copy repo files there"
      return 0
    fi
  elif [[ -e "$dst_root" && ! -d "$dst_root" ]]; then
    backup_path "$dst_root"
  fi

  if [[ ! -e "$dst_root" ]]; then
    if ((DRY_RUN)); then
      info "[dry-run] would create $dst_root and copy $(find "$src_root" -type f | wc -l) file(s)"
      return 0
    fi
    mkdir -p -- "$dst_root"
  fi

  if ((DRY_RUN)); then
    while IFS= read -r -d '' src; do
      rel="${src#"$src_root"/}"
      dest="$dst_root/$rel"
      if is_repo_link "$dest" "$src"; then
        continue
      elif [[ -f "$dest" && ! -L "$dest" ]] && cmp -s -- "$src" "$dest"; then
        continue
      elif [[ -e "$dest" || -L "$dest" ]]; then
        info "[dry-run] would back up and replace: $rel"
      else
        info "[dry-run] would copy: $rel"
      fi
    done < <(find "$src_root" -type f -print0 | sort -z)
    return 0
  fi

  # Fix conflicting directories first so paths inside them can be written.
  while IFS= read -r -d '' srcdir; do
    rel="${srcdir#"$src_root"/}"
    dest="$dst_root/$rel"
    if [[ -L "$dest" ]] || { [[ -e "$dest" ]] && [[ ! -d "$dest" ]]; }; then
      backup_path "$dest"
      mkdir -p -- "$dest"
    elif [[ ! -e "$dest" ]]; then
      mkdir -p -- "$dest"
    fi
  done < <(find "$src_root" -mindepth 1 -type d -print0 | sort -z)

  while IFS= read -r -d '' src; do
    rel="${src#"$src_root"/}"
    dest="$dst_root/$rel"
    if is_repo_link "$dest" "$src"; then
      unchanged=$((unchanged + 1))
      continue
    fi
    if [[ -f "$dest" && ! -L "$dest" ]] && cmp -s -- "$src" "$dest"; then
      unchanged=$((unchanged + 1))
      continue
    fi
    if [[ -e "$dest" || -L "$dest" ]]; then
      backup_path "$dest"
      backed_up=$((backed_up + 1))
    fi
    cp -a -- "$src" "$dest"
    copied=$((copied + 1))
    info "copied: $rel"
  done < <(find "$src_root" -type f -print0 | sort -z)

  info "Done: $copied copied, $backed_up backed up, $unchanged already current"
}

refresh_font_cache() {
  if command -v fc-cache >/dev/null 2>&1; then
    if ((DRY_RUN)); then
      info "[dry-run] fc-cache -f \"$HOME/.local/share/fonts\""
    else
      info "Refreshing font cache"
      fc-cache -f "$HOME/.local/share/fonts"
    fi
  else
    warn "fc-cache not found; install fontconfig or run fc-cache after installing packages."
  fi
}

restore_dotfiles() {
  local pkg
  log "Restoring dotfiles"
  sync_dotfiles

  if ((DRY_RUN)) && [[ ! -d "$DOTFILES_DIR" ]]; then
    info "[dry-run] would stow: ${STOW_PACKAGES[*]}"
    info "[dry-run] would copy: niri configs and Japanese font (with backups for conflicts)"
    DOTS_STATUS="dry-run"
    return 0
  fi

  if ! command -v stow >/dev/null 2>&1; then
    if ((DRY_RUN)); then
      info "[dry-run] stow is missing; dependency install provides it"
    else
      die "stow is not installed. Install it with your package manager and rerun."
    fi
  fi

  for pkg in "${STOW_PACKAGES[@]}"; do
    info "Stowing $pkg"
    stow_package "$pkg"
  done

  copy_tree "$DOTFILES_DIR/niri/.config/niri" "$HOME/.config/niri" "niri configs"
  copy_tree "$DOTFILES_DIR/fonts/.local/share/fonts" "$HOME/.local/share/fonts" "fonts"
  refresh_font_cache

  if ((DRY_RUN)); then
    DOTS_STATUS="dry-run"
  else
    DOTS_STATUS="restored"
  fi
}

if ((RUN_DEPS)); then
  install_dependencies
fi

maybe_install_dux

if ((RUN_DOTS)); then
  restore_dotfiles
fi

if ((RUN_MPV)); then
  install_mpv_conf
fi

log "Setup summary"
info "Dependencies: $DEPS_STATUS"
info "Dux:          $DUX_STATUS"
info "Dotfiles:     $DOTS_STATUS"
info "mpv-conf:     $MPV_STATUS"
info "Repo:         $DOTFILES_DIR"
info "Stowed:       ${STOW_PACKAGES[*]}"
info "Copied:       niri configs, mochiy-pop-one Japanese font"
if [[ -n "$BACKUP_DIR" ]]; then
  info "Backup:       $BACKUP_DIR"
else
  info "Backup:       none needed"
fi

if ((DRY_RUN)); then
  info "Dry run only; nothing was changed."
  exit 0
fi

cat <<'EOF'

Manual steps still remaining:
  - Log out/in or reboot after package and shell changes.
  - Set fish as your default shell if needed: chsh -s /usr/bin/fish
  - Import the Dux profile manually: ~/dotfiles/dux/dux-tam.tar.gz
  - Log into browsers, Steam, Tailscale, NetBird, Syncthing, etc. manually.
EOF

if [[ "$DEPS_STATUS" == FAILED* || "$DUX_STATUS" == FAILED* || "$MPV_STATUS" == FAILED* ]]; then
  exit 1
fi
