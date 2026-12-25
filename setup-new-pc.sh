#!/usr/bin/env bash
# One-shot CachyOS setup:
#   1. Install native/AUR/Flatpak apps if the cachy-migration kit is available
#   2. Clone or sync ~/dotfiles from GitHub
#   3. Back up conflicting configs, stow fish/fastfetch/kitty, copy niri + font
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/fish/.config/fish/config.fish" ]]; then
  DEFAULT_DOTFILES_DIR="$SCRIPT_DIR"
else
  DEFAULT_DOTFILES_DIR="$HOME/dotfiles"
fi
if [[ -f "$SCRIPT_DIR/install-packages.sh" ]]; then
  KIT_DIR="$SCRIPT_DIR"
elif [[ -f "$HOME/cachy-migration/install-packages.sh" ]]; then
  KIT_DIR="$HOME/cachy-migration"
else
  KIT_DIR=""
fi
REPO_URL="${DOTFILES_REPO_URL:-https://github.com/tm0090/my-linux-dotfiles.git}"
DOTFILES_DIR="${DOTFILES_DIR:-$DEFAULT_DOTFILES_DIR}"
DRY_RUN=0
RUN_PACKAGES=1
RUN_DOTS=1
BACKUP_DIR=""
PACKAGE_STATUS="skipped"
DOTS_STATUS="skipped"

STOW_PACKAGES=(fish fastfetch kitty)

usage() {
  cat <<'EOF'
Usage: setup-new-pc.sh [options]

Installs the CachyOS package lists when the cachy-migration kit is available,
then restores selected dotfiles from
https://github.com/tm0090/my-linux-dotfiles.git. Without the kit, it skips
packages and restores dotfiles only.

Options:
  -n, --dry-run           Show what would be done without changing anything
      --skip-packages     Only restore dotfiles (skip pacman/AUR/Flatpak)
      --skip-dots         Only install packages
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
    --skip-packages)
      RUN_PACKAGES=0
      ;;
    --skip-dots|--skip-dotfiles)
      RUN_DOTS=0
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

((RUN_PACKAGES || RUN_DOTS)) || die "Nothing to do: both packages and dotfiles are skipped."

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

install_packages() {
  log "Installing packages"

  if [[ -z "$KIT_DIR" ]]; then
    if ((DRY_RUN)); then
      info "[dry-run] package kit not found; would restore dotfiles only"
      PACKAGE_STATUS="dry-run"
    else
      warn "No cachy-migration/install-packages.sh found; skipping packages and restoring dotfiles only."
      PACKAGE_STATUS="skipped (package kit not found)"
    fi
    return 0
  fi

  [[ -f "$KIT_DIR/install-packages.sh" ]] || die "Missing $KIT_DIR/install-packages.sh"

  if ((DRY_RUN)); then
    info "[dry-run] bash $KIT_DIR/install-packages.sh"
    PACKAGE_STATUS="dry-run"
    return 0
  fi

  local rc=0
  bash "$KIT_DIR/install-packages.sh" || rc=$?
  if ((rc != 0)); then
    warn "Package installation exited with status $rc; continuing with dotfiles."
    PACKAGE_STATUS="FAILED (exit $rc)"
  else
    PACKAGE_STATUS="installed"
  fi
}

is_git_checkout() {
  local dir="$1"
  local top
  [[ -d "$dir" ]] || return 1
  top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || return 1
  [[ "$(cd -- "$top" && pwd -P)" == "$(cd -- "$dir" && pwd -P)" ]]
}

clone_dotfiles() {
  if ((DRY_RUN)); then
    info "[dry-run] git clone $REPO_URL $DOTFILES_DIR"
    return 0
  fi
  command -v git >/dev/null 2>&1 || die "git is not installed; install git or run without --skip-packages."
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

  if [[ -n "$(git -C "$DOTFILES_DIR" status --porcelain)" ]]; then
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
      info "[dry-run] stow is missing; package installation provides it"
    else
      die "stow is not installed. Run: sudo pacman -S --needed stow"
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

if ((RUN_PACKAGES)); then
  install_packages
fi

if ((RUN_DOTS)); then
  restore_dotfiles
fi

log "Setup summary"
info "Packages: $PACKAGE_STATUS"
info "Dotfiles: $DOTS_STATUS"
info "Repo:     $DOTFILES_DIR"
info "Stowed:   ${STOW_PACKAGES[*]}"
info "Copied:   niri configs, mochiy-pop-one Japanese font"
if [[ -n "$BACKUP_DIR" ]]; then
  info "Backup:   $BACKUP_DIR"
else
  info "Backup:   none needed"
fi

if ((DRY_RUN)); then
  info "Dry run only; nothing was changed."
  exit 0
fi

cat <<'EOF'

Manual steps still remaining:
  - Log out/in (or reboot) before relying on shell/services/groups.
  - Import the Dux profile manually: ~/dotfiles/dux/dux-tam.tar.gz
  - Follow ~/cachy-migration/system-notes.md for greetd/groups/portals/Waydroid.
  - Install gaming extras separately from ~/cachy-migration/gaming-manual.md.
  - Log into browsers, Steam, Tailscale, NetBird, Syncthing, etc. manually.
EOF

if [[ "$PACKAGE_STATUS" == FAILED* ]]; then
  exit 1
fi
