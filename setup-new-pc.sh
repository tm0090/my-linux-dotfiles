#!/usr/bin/env bash
# Arch-based setup and revert tool for the dotfiles repo:
#   1. Install/confirm dotfile dependencies with pacman
#   2. Optionally run the official interactive Dux installer
#   3. Clone or sync ~/dotfiles, back up conflicts, stow selected configs
#   4. Import available Dux config profiles from ~/dotfiles/dux/*.tar.gz
#   5. Install the mpv-conf config
#   6. Revert restored dotfiles from a timestamped backup (or all backups)
#      Reverts dotfiles/config only; mpv/mpv-conf is not reverted.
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
RUN_PROFILE=1
DUX_MODE="ask"
BACKUP_DIR=""
MANIFEST=""
MODE=""
REVERT_DIR=""
REVERT_ALL=0
LATEST_BACKUP=""
INPUT_MODE=""
DEPS_STATUS="skipped"
DOTS_STATUS="skipped"
MPV_STATUS="skipped"
DUX_STATUS="skipped"
PROFILE_STATUS="skipped"
declare -A PROTECTED_PATHS=()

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

With no options, shows an interactive menu:
  1) Full setup (packages, optional Dux, dotfiles, Dux profile, mpv-conf)
  2) Restore dotfiles only (no packages, Dux, Dux profile, or mpv-conf)
  3) Install dependencies only (no Dux or config changes)
  4) Revert latest dotfiles backup
  5) Revert a specific dotfiles backup
  6) Revert all dotfiles backups (reset dotfiles; mpv is NOT reverted)
  7) Exit

Setup options:
  --menu                  Show the interactive menu
  --install               Run the full setup without the menu
  --revert [BACKUP_DIR]   Revert dotfiles from BACKUP_DIR (default: latest),
                          removing paths added by that restore and restoring
                          replaced ones. Does not uninstall packages, Dux,
                          mpv-conf, or remove the dotfiles checkout.
  --revert-all            Revert every dotfiles backup newest-to-oldest and
                          clear leftover repo-managed links/copies, restoring
                          the pre-setup default dotfiles state. Keeps packages,
                          Dux, mpv-conf, the repo, and backup directories.
  -n, --dry-run           Show what would be done without changing anything
      --skip-packages     Skip dependency package installation
      --skip-deps         Alias for --skip-packages
      --skip-dots         Skip dotfile restore
      --skip-mpv          Skip mpv-conf installation
      --skip-profile      Skip Dux profile import
      --no-profile        Alias for --skip-profile
      --dux               Run the official Dux installer without prompting
      --no-dux, --skip-dux
                          Skip the Dux installer without prompting
      --repo-url URL      Dotfiles Git remote to clone/fetch
      --dotfiles-dir DIR  Dotfiles checkout path (default: repo root or ~/dotfiles)
  -h, --help              Show this help

Revert scope:
  --revert, --revert-all, and menu options 4-6 only touch dotfiles/config.
  mpv/mpv-conf is NOT reverted, including ~/.config/mpv and ~/mpv-backup-*.
  To reset mpv, delete ~/.config/mpv manually (or use mpv-conf's installer).

Restored dotfiles:
  stow: fish, fastfetch, kitty
  copy: niri configs, mochiy-pop-one Japanese font + font cache refresh

Dux profile import:
  imports every *.tar.gz in ~/dotfiles/dux (existing profile names are skipped)
EOF
}

log() { printf '\n==> %s\n' "$*"; }
info() { printf '  %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

choose_install_mode() {
  [[ -n "$MODE" ]] || MODE="install"
}

while (($#)); do
  case "$1" in
    --menu)
      MODE="menu"
      ;;
    --install)
      MODE="install"
      ;;
    --revert|revert)
      MODE="revert"
      if (($# >= 2)) && [[ "$2" != -* ]]; then
        REVERT_DIR="$2"
        shift
      fi
      ;;
    --revert=*)
      MODE="revert"
      REVERT_DIR="${1#*=}"
      ;;
    --revert-all|revert-all)
      MODE="revert-all"
      REVERT_ALL=1
      ;;
    -n|--dry-run)
      choose_install_mode
      DRY_RUN=1
      ;;
    --skip-packages|--skip-deps)
      choose_install_mode
      RUN_DEPS=0
      ;;
    --skip-dots|--skip-dotfiles)
      choose_install_mode
      RUN_DOTS=0
      ;;
    --skip-mpv)
      choose_install_mode
      RUN_MPV=0
      ;;
    --skip-profile|--no-profile)
      choose_install_mode
      RUN_PROFILE=0
      ;;
    --dux)
      choose_install_mode
      DUX_MODE="yes"
      ;;
    --no-dux|--skip-dux)
      choose_install_mode
      DUX_MODE="no"
      ;;
    --repo-url)
      [[ $# -ge 2 ]] || die "--repo-url needs a value"
      choose_install_mode
      REPO_URL="$2"
      shift
      ;;
    --repo-url=*)
      choose_install_mode
      REPO_URL="${1#*=}"
      ;;
    --dotfiles-dir)
      [[ $# -ge 2 ]] || die "--dotfiles-dir needs a value"
      choose_install_mode
      DOTFILES_DIR="$2"
      shift
      ;;
    --dotfiles-dir=*)
      choose_install_mode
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

if [[ -z "$MODE" ]]; then
  MODE="menu"
fi

if [[ "$MODE" == "install" ]] && (( !RUN_DEPS && !RUN_DOTS && !RUN_MPV && !RUN_PROFILE )) && [[ "$DUX_MODE" == "no" ]]; then
  die "Nothing to do: all setup stages are disabled."
fi

if [[ -z "${HOME:-}" || "$HOME" == "/" ]]; then
  die "HOME is not set to a normal user directory."
fi

if ((EUID == 0)); then
  die "Run this as your normal user, not root. Package steps call sudo themselves."
fi

# Create the timestamped backup directory and its revert manifest lazily on the
# first actual change, so idempotent reruns do not create empty backups.
init_backup() {
  [[ -z "$MANIFEST" ]] || return 0

  local stamp
  stamp="$(date +%Y%m%d-%H%M%S)"
  BACKUP_DIR="$HOME/dotfiles-backup-$stamp"
  local n=1
  while [[ -e "$BACKUP_DIR" || -L "$BACKUP_DIR" ]]; do
    BACKUP_DIR="$HOME/dotfiles-backup-$stamp-$n"
    n=$((n + 1))
  done
  mkdir -p -- "$BACKUP_DIR"
  MANIFEST="$BACKUP_DIR/.dotfiles-manifest"
  printf 'home\t%s\n' "$HOME" > "$MANIFEST"
  info "Backup: $BACKUP_DIR"
}

record_action() {
  local kind="$1" action="$2" rel="$3" extra="${4:-}"
  init_backup
  printf '%s\t%s\t%s\t%s\n' "$kind" "$action" "$rel" "$extra" >> "$MANIFEST"
}

# Back up an existing conflicting path into the timestamped backup directory,
# preserving its path relative to $HOME.
backup_path() {
  local path="$1"
  local rel="${path#"$HOME"/}"
  [[ "$rel" != "$path" ]] || rel="external/$(basename -- "$path")"

  if ((DRY_RUN)); then
    info "[dry-run] would back up: $rel"
    BACKUP_REL="$rel"
    return 0
  fi

  init_backup
  local dst="$BACKUP_DIR/$rel"
  mkdir -p -- "$(dirname -- "$dst")"
  mv -- "$path" "$dst"
  BACKUP_REL="$rel"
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
    info "[dry-run] sudo pacman -Syu --needed ${ARCH_PACKAGES[*]}"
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
  info "Review the pacman transaction and confirm with y when prompted."
  local rc=0
  if sudo pacman -Syu --needed "${missing[@]}"; then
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

maybe_import_dux_profile() {
  log "Importing Dux profile"

  if (( !RUN_PROFILE )); then
    info "Skipping Dux profile import."
    PROFILE_STATUS="skipped"
    return 0
  fi

  local helper="$DOTFILES_DIR/scripts/install-dux-profile.sh"
  if [[ ! -f "$helper" ]]; then
    warn "Dux profile installer not found at $helper; skipping."
    PROFILE_STATUS="skipped (helper missing)"
    return 0
  fi

  if [[ -z "$(find "$DOTFILES_DIR/dux" -maxdepth 1 -type f -name '*.tar.gz' -print -quit 2>/dev/null || true)" ]]; then
    info "No Dux profile archives found in $DOTFILES_DIR/dux; skipping."
    PROFILE_STATUS="skipped (no archive)"
    return 0
  fi

  local rc=0
  if ((DRY_RUN)); then
    info "[dry-run] bash $helper --dry-run"
    if bash "$helper" --dry-run; then
      PROFILE_STATUS="dry-run"
    else
      rc=$?
      warn "Dux profile dry-run validation exited with status $rc."
      PROFILE_STATUS="FAILED (exit $rc)"
    fi
    return 0
  fi

  if ! command -v dms >/dev/null 2>&1; then
    info "DMS is not installed; skipping Dux profile import."
    PROFILE_STATUS="skipped (dms not found)"
    return 0
  fi

  if bash "$helper"; then
    PROFILE_STATUS="finished"
  else
    rc=$?
    warn "Dux profile import exited with status $rc; continuing."
    PROFILE_STATUS="FAILED (exit $rc)"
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

  # Dank/Matugen Kitty theme files are generated per machine. Preserve the
  # current target as a real local file and remove stale repo links/targets.
  local theme rel_theme home_theme repo_theme
  for theme in dank-tabs.conf dank-theme.conf; do
    rel_theme=".config/kitty/$theme"
    home_theme="$HOME/$rel_theme"
    repo_theme="$DOTFILES_DIR/kitty/$rel_theme"

    if [[ -L "$home_theme" ]]; then
      if [[ "$(readlink -f -- "$home_theme" 2>/dev/null || true)" == "$(readlink -f -- "$repo_theme" 2>/dev/null || true)" ]]; then
        if ((DRY_RUN)); then
          info "[dry-run] would preserve $rel_theme as a local file"
        else
          cp -L --preserve=mode,timestamps -- "$home_theme" "$home_theme.local"
          mv -f -- "$home_theme.local" "$home_theme"
          info "Converted $rel_theme to local generated state"
        fi
      fi
    fi

    # After pulling the change, the repo source will no longer exist. Do not
    # remove or overwrite the real local copy created above.
  done
}

is_local_stow_file() {
  local pkg="$1" rel="$2"
  [[ "$pkg" == kitty && ( "$rel" == dank-tabs.conf || "$rel" == dank-theme.conf ) ]]
}

is_repo_link() {
  local dest="$1" src="$2"
  local dest_real src_real
  [[ -L "$dest" ]] || return 1
  dest_real="$(readlink -f -- "$dest" 2>/dev/null || true)"
  src_real="$(readlink -f -- "$src" 2>/dev/null || true)"
  [[ -n "$dest_real" && "$dest_real" == "$src_real" ]]
}

# Create missing directories under $HOME (one component at a time), backing
# up conflicts and recording created/replaced dirs for revert.
ensure_home_dirs() {
  local rel="$1"
  local cur="" comp
  local -a parts
  IFS='/' read -r -a parts <<< "$rel"
  for comp in "${parts[@]}"; do
    [[ -n "$comp" ]] || continue
    if [[ -z "$cur" ]]; then
      cur="$comp"
    else
      cur="$cur/$comp"
    fi
    local dest="$HOME/$cur"
    if [[ -d "$dest" ]]; then
      # Existing real directories and symlinks to directories stay untouched.
      continue
    fi
    if [[ -e "$dest" || -L "$dest" ]]; then
      backup_path "$dest"
      mkdir -- "$dest"
      record_action dir replaced "$cur" "$BACKUP_REL"
    else
      mkdir -- "$dest"
      record_action dir created "$cur"
    fi
  done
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
  fi

  if ((DRY_RUN)); then
    if [[ -L "$target_root" ]] || { [[ -e "$target_root" ]] && [[ ! -d "$target_root" ]]; }; then
      backup_path "$target_root"
    fi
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
    while IFS= read -r -d '' src; do
      rel="${src#"$pkg_src"/}"
      if is_local_stow_file "$pkg" "$rel"; then
        continue
      fi
      dest="$target_root/$rel"
      if is_repo_link "$dest" "$src"; then
        continue
      fi
      if [[ -e "$dest" || -L "$dest" ]]; then
        backup_path "$dest"
      else
        info "[dry-run] would link: $rel_top/$rel"
      fi
    done < <(find "$pkg_src" -type f -print0 | sort -z)
    if [[ "$pkg" == kitty ]]; then
      info "[dry-run] stow --no-folding --ignore='dank-(tabs|theme)\.conf$' -d $DOTFILES_DIR -t $HOME $pkg"
    else
      info "[dry-run] stow --no-folding -d $DOTFILES_DIR -t $HOME $pkg"
    fi
    return 0
  fi

  ensure_home_dirs "$(dirname -- "$rel_top")"
  if [[ -L "$target_root" ]] || { [[ -e "$target_root" ]] && [[ ! -d "$target_root" ]]; }; then
    backup_path "$target_root"
    mkdir -- "$target_root"
    record_action dir replaced "$rel_top" "$BACKUP_REL"
  elif [[ ! -d "$target_root" ]]; then
    mkdir -- "$target_root"
    record_action dir created "$rel_top"
  fi

  # Clear conflicting subdirectories/symlinks inside the package target.
  while IFS= read -r -d '' srcdir; do
    rel="${srcdir#"$pkg_src"/}"
    dest="$target_root/$rel"
    if [[ -L "$dest" ]]; then
      if is_repo_link "$dest" "$srcdir"; then
        continue
      fi
      backup_path "$dest"
      mkdir -- "$dest"
      record_action dir replaced "$rel_top/$rel" "$BACKUP_REL"
    elif [[ -e "$dest" && ! -d "$dest" ]]; then
      backup_path "$dest"
      mkdir -- "$dest"
      record_action dir replaced "$rel_top/$rel" "$BACKUP_REL"
    elif [[ ! -d "$dest" ]]; then
      mkdir -- "$dest"
      record_action dir created "$rel_top/$rel"
    fi
  done < <(find "$pkg_src" -mindepth 1 -type d -print0 | sort -z)

  # Clear conflicting files/symlinks; leave correct links and unrelated files alone.
  while IFS= read -r -d '' src; do
    rel="${src#"$pkg_src"/}"
    if is_local_stow_file "$pkg" "$rel"; then
      continue
    fi
    dest="$target_root/$rel"
    if is_repo_link "$dest" "$src"; then
      continue
    fi
    if [[ -e "$dest" || -L "$dest" ]]; then
      backup_path "$dest"
      record_action file replaced "$rel_top/$rel" "$BACKUP_REL"
    else
      record_action file added "$rel_top/$rel"
    fi
  done < <(find "$pkg_src" -type f -print0 | sort -z)

  local -a stow_args=(--no-folding -v -d "$DOTFILES_DIR" -t "$HOME")
  if [[ "$pkg" == kitty ]]; then
    stow_args+=(--ignore='dank-(tabs|theme)\.conf$')
  fi
  stow "${stow_args[@]}" "$pkg"
}

copy_tree() {
  local src_root="$1" dst_root="$2" label="$3"
  local rel_root="${dst_root#"$HOME"/}"
  local rel src dest srcdir
  local copied=0 backed_up=0 unchanged=0

  [[ -d "$src_root" ]] || die "Missing repo directory: $src_root"
  [[ "$rel_root" != "$dst_root" ]] || die "Refusing to restore outside HOME: $dst_root"
  info "Restoring $label -> $dst_root"

  if ((DRY_RUN)); then
    if [[ -L "$dst_root" ]] || { [[ -e "$dst_root" ]] && [[ ! -d "$dst_root" ]]; }; then
      backup_path "$dst_root"
    fi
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

  ensure_home_dirs "$(dirname -- "$rel_root")"
  if [[ -L "$dst_root" ]] || { [[ -e "$dst_root" ]] && [[ ! -d "$dst_root" ]]; }; then
    backup_path "$dst_root"
    mkdir -- "$dst_root"
    record_action dir replaced "$rel_root" "$BACKUP_REL"
  elif [[ ! -d "$dst_root" ]]; then
    mkdir -- "$dst_root"
    record_action dir created "$rel_root"
  fi

  # Fix conflicting directories first so paths inside them can be written.
  while IFS= read -r -d '' srcdir; do
    rel="${srcdir#"$src_root"/}"
    dest="$dst_root/$rel"
    if [[ -L "$dest" ]] || { [[ -e "$dest" ]] && [[ ! -d "$dest" ]]; }; then
      backup_path "$dest"
      mkdir -- "$dest"
      record_action dir replaced "$rel_root/$rel" "$BACKUP_REL"
    elif [[ ! -d "$dest" ]]; then
      mkdir -- "$dest"
      record_action dir created "$rel_root/$rel"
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
      record_action file replaced "$rel_root/$rel" "$BACKUP_REL"
      backed_up=$((backed_up + 1))
    else
      record_action file added "$rel_root/$rel"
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

latest_backup() {
  LATEST_BACKUP=""
  local dir
  for dir in "$HOME"/dotfiles-backup-*; do
    [[ -d "$dir" ]] || continue
    LATEST_BACKUP="$dir"
  done
}

validate_rel() {
  case "$1" in
    ""|/*|.|..|../*|*/..|*/../*) return 1 ;;
  esac
  return 0
}

remove_path() {
  local path="$1"
  if [[ -e "$path" || -L "$path" ]]; then
    rm -rf -- "$path"
    return 0
  fi
  return 1
}

# Revert restored dotfiles from a backup manifest. Only config paths touched by
# that restore are changed; packages, Dux, mpv/mpv-conf, and the checkout stay put.
revert_backup() {
  local backup_dir="$1"
  [[ -d "$backup_dir" ]] || die "Backup directory not found: $backup_dir"

  local manifest="$backup_dir/.dotfiles-manifest"
  local kind action rel extra src dest
  local removed=0 restored=0 dirs_removed=0 skipped=0

  log "Reverting dotfiles"
  info "Backup: $backup_dir"

  if [[ ! -f "$manifest" ]]; then
    info "No manifest found; restoring backed-up files only."
    while IFS= read -r -d '' src; do
      rel="${src#"$backup_dir"/}"
      if ! validate_rel "$rel"; then
        warn "Skipping unsafe backup path: $rel"
        skipped=$((skipped + 1))
        continue
      fi
      dest="$HOME/$rel"
      mkdir -p -- "$(dirname -- "$dest")"
      remove_path "$dest" || true
      cp -a -- "$src" "$dest"
      PROTECTED_PATHS["$rel"]=1
      restored=$((restored + 1))
      info "restored: $rel"
    done < <(find "$backup_dir" \( -type f -o -type l \) ! -name '.dotfiles-manifest' -print0 | sort -z)

    if command -v fc-cache >/dev/null 2>&1 && [[ -d "$HOME/.local/share/fonts" ]]; then
      info "Refreshing font cache"
      fc-cache -f "$HOME/.local/share/fonts" || true
    fi

    log "Revert summary"
    info "Restored:     $restored path(s)"
    info "Removed:      0"
    info "Backup kept:  $backup_dir"
    info "Packages, Dux, and the dotfiles checkout were left untouched."
    info "mpv/mpv-conf was NOT reverted; delete ~/.config/mpv manually to reset it."
    return 0
  fi

  # 1. Remove files/symlinks that the restore added.
  while IFS=$'\t' read -r kind action rel extra; do
    [[ "$kind" == "file" && "$action" == "added" ]] || continue
    if ! validate_rel "$rel"; then
      warn "Skipping unsafe manifest path: $rel"
      skipped=$((skipped + 1))
      continue
    fi
    dest="$HOME/$rel"
    if remove_path "$dest"; then
      removed=$((removed + 1))
      info "removed: $rel"
    fi
  done < "$manifest"

  # 2. Restore files/symlinks that the restore replaced.
  while IFS=$'\t' read -r kind action rel extra; do
    [[ "$kind" == "file" && "$action" == "replaced" ]] || continue
    if ! validate_rel "$rel" || ! validate_rel "$extra"; then
      warn "Skipping unsafe manifest path: $rel"
      skipped=$((skipped + 1))
      continue
    fi
    src="$backup_dir/$extra"
    if [[ ! -e "$src" && ! -L "$src" ]]; then
      warn "Missing backup entry: $extra"
      skipped=$((skipped + 1))
      continue
    fi
    dest="$HOME/$rel"
    remove_path "$dest" || true
    mkdir -p -- "$(dirname -- "$dest")"
    cp -a -- "$src" "$dest"
    PROTECTED_PATHS["$rel"]=1
    restored=$((restored + 1))
    info "restored: $rel"
  done < "$manifest"

  # 3. Remove now-empty directories that the restore created.
  while IFS= read -r rel; do
    validate_rel "$rel" || continue
    dest="$HOME/$rel"
    if [[ -d "$dest" && ! -L "$dest" ]] && rmdir -- "$dest" 2>/dev/null; then
      dirs_removed=$((dirs_removed + 1))
      info "removed dir: $rel"
    fi
  done < <(awk -F '\t' '$1 == "dir" && $2 == "created" { print $3 }' "$manifest" | sort -r)

  # 4. Restore paths that were replaced by directories, if still empty.
  while IFS=$'\t' read -r kind action rel extra; do
    [[ "$kind" == "dir" && "$action" == "replaced" ]] || continue
    if ! validate_rel "$rel" || ! validate_rel "$extra"; then
      warn "Skipping unsafe manifest path: $rel"
      skipped=$((skipped + 1))
      continue
    fi
    src="$backup_dir/$extra"
    if [[ ! -e "$src" && ! -L "$src" ]]; then
      warn "Missing backup entry: $extra"
      skipped=$((skipped + 1))
      continue
    fi
    dest="$HOME/$rel"
    if [[ -d "$dest" && ! -L "$dest" ]]; then
      if [[ -n "$(ls -A -- "$dest" 2>/dev/null || true)" ]]; then
        warn "Skipping restore of $rel: $dest is not empty."
        skipped=$((skipped + 1))
        continue
      fi
      rmdir -- "$dest" || {
        warn "Skipping restore of $rel: could not remove $dest."
        skipped=$((skipped + 1))
        continue
      }
    elif [[ -e "$dest" || -L "$dest" ]]; then
      remove_path "$dest" || true
    fi
    mkdir -p -- "$(dirname -- "$dest")"
    cp -a -- "$src" "$dest"
    PROTECTED_PATHS["$rel"]=1
    restored=$((restored + 1))
    info "restored: $rel"
  done < "$manifest"

  if command -v fc-cache >/dev/null 2>&1 && [[ -d "$HOME/.local/share/fonts" ]]; then
    info "Refreshing font cache"
    fc-cache -f "$HOME/.local/share/fonts" || true
  fi

  log "Revert summary"
  info "Restored:     $restored path(s)"
  info "Removed:      $removed file(s), $dirs_removed dir(s)"
  if ((skipped > 0)); then
    info "Skipped:      $skipped path(s)"
  fi
  info "Backup kept:  $backup_dir"
  info "Packages, Dux, and the dotfiles checkout were left untouched."
  info "mpv/mpv-conf was NOT reverted; delete ~/.config/mpv manually to reset it."
}

is_protected_path() {
  local rel="$1"
  while :; do
    [[ -z "${PROTECTED_PATHS[$rel]:-}" ]] || return 0
    [[ "$rel" == */* ]] || return 1
    rel="${rel%/*}"
  done
}

cleanup_leftover_repo_file() {
  local src="$1" rel="$2"
  local dest="$HOME/$rel"
  is_protected_path "$rel" && return 0

  if is_repo_link "$dest" "$src"; then
    remove_path "$dest" || return 0
    LEFTOVER_REMOVED=$((LEFTOVER_REMOVED + 1))
    info "removed leftover link: $rel"
  elif [[ -f "$dest" && ! -L "$dest" ]] && cmp -s -- "$src" "$dest"; then
    remove_path "$dest" || return 0
    LEFTOVER_REMOVED=$((LEFTOVER_REMOVED + 1))
    info "removed leftover file: $rel"
  fi
}

cleanup_copy_tree_leftovers() {
  local src_root="$1" rel_root="$2"
  local src rel src_dir rel_dir dest_rel dest

  [[ -d "$DOTFILES_DIR/$src_root" ]] || return 0

  while IFS= read -r -d '' src; do
    rel="${src#"$DOTFILES_DIR/$src_root"/}"
    cleanup_leftover_repo_file "$src" "$rel_root/$rel"
  done < <(find "$DOTFILES_DIR/$src_root" -type f -print0 | sort -z)

  while IFS= read -r rel_dir; do
    if [[ -n "$rel_dir" ]]; then
      dest_rel="$rel_root/$rel_dir"
    else
      dest_rel="$rel_root"
    fi
    is_protected_path "$dest_rel" && continue
    dest="$HOME/$dest_rel"
    if [[ -d "$dest" && ! -L "$dest" ]] && rmdir -- "$dest" 2>/dev/null; then
      LEFTOVER_DIRS_REMOVED=$((LEFTOVER_DIRS_REMOVED + 1))
      info "removed leftover dir: $dest_rel"
    fi
  done < <(
    {
      printf '%s\n' ""
      find "$DOTFILES_DIR/$src_root" -mindepth 1 -type d -printf '%P\n'
    } | sort -r
  )
}

cleanup_leftover_dotfiles() {
  local pkg rel_top pkg_src rel src

  if [[ ! -d "$DOTFILES_DIR" ]]; then
    warn "Dotfiles checkout not found at $DOTFILES_DIR; skipping leftover repo-file cleanup."
    return 0
  fi

  for pkg in "${STOW_PACKAGES[@]}"; do
    rel_top=".config/$pkg"
    pkg_src="$DOTFILES_DIR/$pkg/$rel_top"
    [[ -d "$pkg_src" ]] || continue
    while IFS= read -r -d '' src; do
      rel="${src#"$pkg_src"/}"
      if is_local_stow_file "$pkg" "$rel"; then
        continue
      fi
      cleanup_leftover_repo_file "$src" "$rel_top/$rel"
    done < <(find "$pkg_src" -type f -print0 | sort -z)
  done

  cleanup_copy_tree_leftovers "niri/.config/niri" ".config/niri"
  cleanup_copy_tree_leftovers "fonts/.local/share/fonts" ".local/share/fonts"
}

run_revert_all() {
  local -a backups=()
  local dir i

  for dir in "$HOME"/dotfiles-backup-*; do
    [[ -d "$dir" ]] || continue
    backups+=("$dir")
  done
  if ((${#backups[@]} == 0)); then
    die "No dotfiles backup directory found (~/dotfiles-backup-*)."
  fi

  if ((DRY_RUN)); then
    info "[dry-run] would revert all dotfiles backups (newest first):"
    for ((i = ${#backups[@]} - 1; i >= 0; i--)); do
      info "  ${backups[$i]}"
    done
    info "[dry-run] would remove leftover repo-managed dotfiles not restored from a backup"
    info "[dry-run] mpv/mpv-conf would NOT be reverted; delete ~/.config/mpv manually to reset it"
    return 0
  fi

  for ((i = ${#backups[@]} - 1; i >= 0; i--)); do
    revert_backup "${backups[$i]}"
  done

  LEFTOVER_REMOVED=0
  LEFTOVER_DIRS_REMOVED=0
  log "Cleaning up leftover dotfiles"
  cleanup_leftover_dotfiles

  if command -v fc-cache >/dev/null 2>&1 && [[ -d "$HOME/.local/share/fonts" ]]; then
    info "Refreshing font cache"
    fc-cache -f "$HOME/.local/share/fonts" || true
  fi

  log "Revert-all summary"
  info "Backups reverted:           ${#backups[@]}"
  info "Leftover repo files removed: $LEFTOVER_REMOVED"
  info "Leftover empty dirs removed: $LEFTOVER_DIRS_REMOVED"
  info "Backups kept:               ${#backups[@]} backup(s)"
  info "Packages, Dux, and the dotfiles checkout were left untouched."
  info "mpv/mpv-conf was NOT reverted; delete ~/.config/mpv manually to reset it."
}

run_revert() {
  local target="$REVERT_DIR"
  if [[ -z "$target" ]]; then
    latest_backup
    target="$LATEST_BACKUP"
    [[ -n "$target" ]] || die "No dotfiles backup directory found (~/dotfiles-backup-*)."
  fi

  if ((DRY_RUN)); then
    info "[dry-run] would revert dotfiles from $target"
    return 0
  fi
  revert_backup "$target"
}

run_install() {
  if ((RUN_DEPS)); then
    install_dependencies
  fi

  maybe_install_dux

  if ((RUN_DOTS)); then
    restore_dotfiles
  fi

  maybe_import_dux_profile

  if ((RUN_MPV)); then
    install_mpv_conf
  fi

  log "Setup summary"
  info "Dependencies: $DEPS_STATUS"
  info "Dux:          $DUX_STATUS"
  info "Dotfiles:     $DOTS_STATUS"
  info "Dux profile:  $PROFILE_STATUS"
  info "mpv-conf:     $MPV_STATUS"
  info "Repo:         $DOTFILES_DIR"
  if ((RUN_DOTS)); then
    info "Stowed:       ${STOW_PACKAGES[*]}"
    info "Copied:       niri configs, mochiy-pop-one Japanese font"
  fi
  if [[ -n "$BACKUP_DIR" ]]; then
    info "Backup:       $BACKUP_DIR"
  else
    info "Backup:       none needed"
  fi

  if ((DRY_RUN)); then
    info "Dry run only; nothing was changed."
    return 0
  fi

  cat <<'EOF'

Manual steps still remaining:
  - Log out/in or reboot after package and shell changes.
  - Set fish as your default shell if needed: chsh -s /usr/bin/fish
  - Switch to the Dux profile in Settings → Appearance → Profiles
    (or import ~/dotfiles/dux/*.tar.gz manually if the import was skipped).
  - Log into browsers, Steam, Tailscale, NetBird, Syncthing, etc. manually.
EOF

  if [[ "$DEPS_STATUS" == FAILED* || "$DUX_STATUS" == FAILED* || "$PROFILE_STATUS" == FAILED* || "$MPV_STATUS" == FAILED* ]]; then
    return 1
  fi
  return 0
}

read_answer() {
  if [[ "$INPUT_MODE" == "tty" ]]; then
    IFS= read -r REPLY < /dev/tty || REPLY=""
  else
    IFS= read -r REPLY || REPLY=""
  fi
}

confirm_action() {
  printf '  Proceed? [y/N]: '
  read_answer
  case "$REPLY" in
    y|Y|yes|YES) return 0 ;;
    *) return 1 ;;
  esac
}

revert_specific_from_menu() {
  local -a backups=()
  local dir i idx choice target

  for dir in "$HOME"/dotfiles-backup-*; do
    [[ -d "$dir" ]] || continue
    backups+=("$dir")
  done
  if ((${#backups[@]} == 0)); then
    warn "No dotfiles backup directory found (~/dotfiles-backup-*)."
    return 1
  fi

  printf '\n  Available dotfiles backups (newest first):\n\n'
  idx=1
  for ((i = ${#backups[@]} - 1; i >= 0; i--)); do
    printf '    %d) %s\n' "$idx" "${backups[$i]}"
    idx=$((idx + 1))
  done
  printf '\n  Select backup [1]: '
  read_answer
  choice="${REPLY:-1}"
  if [[ ! "$choice" =~ ^[0-9]+$ ]] || ((choice < 1 || choice > ${#backups[@]})); then
    warn "Invalid backup choice: $choice"
    return 1
  fi

  target="${backups[${#backups[@]} - choice]}"
  printf '\n'
  info "Revert dotfiles from backup:"
  info "$target"
  info "Removes paths added by that restore and restores replaced paths."
  info "Leaves packages, Dux, and the dotfiles checkout untouched."
  info "mpv/mpv-conf is NOT reverted; delete ~/.config/mpv manually to reset it."
  printf '\n'
  if confirm_action; then
    revert_backup "$target"
  else
    info "Cancelled."
  fi
  return 0
}

interactive_menu() {
  if { true </dev/tty; } 2>/dev/null; then
    INPUT_MODE="tty"
  elif [[ -t 0 ]]; then
    INPUT_MODE="stdin"
  else
    die "Interactive menu needs a terminal. Use --install, --revert, or setup flags."
  fi

  while true; do
    latest_backup
    printf '\n  dotfiles setup\n  ==============\n\n'
    if [[ -n "$LATEST_BACKUP" ]]; then
      info "Latest backup: $LATEST_BACKUP"
    else
      info "Latest backup: none"
    fi
    cat <<'EOF'

  1) Full setup (packages + Dux prompt + dotfiles + Dux profile + mpv-conf)
  2) Restore dotfiles only (no packages, Dux, Dux profile, or mpv-conf)
  3) Install dependencies only (no Dux or config changes)
  4) Revert latest dotfiles backup
  5) Revert a specific dotfiles backup
  6) Revert all dotfiles backups (reset dotfiles; mpv is NOT reverted)
  7) Exit

  Revert options 4-6 only touch dotfiles/config; mpv/mpv-conf is not reverted.
  To reset mpv, delete ~/.config/mpv manually.

EOF
    printf '  Select [1-7]: '
    read_answer
    case "$REPLY" in
      1)
        printf '\n'
        info "Full setup:"
        info "Dependencies, optional Dux installer, dotfiles, Dux profile, mpv-conf"
        printf '\n'
        if confirm_action; then
          MODE="install"
          RUN_DEPS=1
          RUN_DOTS=1
          RUN_MPV=1
          RUN_PROFILE=1
          DUX_MODE="ask"
          run_install || exit 1
        else
          info "Cancelled."
        fi
        exit 0
        ;;
      2)
        printf '\n'
        info "Restore dotfiles only:"
        info "Stow fish/fastfetch/kitty; copy niri configs and fonts"
        printf '\n'
        if confirm_action; then
          MODE="install"
          RUN_DEPS=0
          RUN_DOTS=1
          RUN_MPV=0
          RUN_PROFILE=0
          DUX_MODE="no"
          run_install || exit 1
        else
          info "Cancelled."
        fi
        exit 0
        ;;
      3)
        printf '\n'
        info "Install dependencies only:"
        info "pacman packages; no Dux, dotfiles, or mpv-conf changes"
        printf '\n'
        if confirm_action; then
          MODE="install"
          RUN_DEPS=1
          RUN_DOTS=0
          RUN_MPV=0
          RUN_PROFILE=0
          DUX_MODE="no"
          run_install || exit 1
        else
          info "Cancelled."
        fi
        exit 0
        ;;
      4)
        latest_backup
        if [[ -z "$LATEST_BACKUP" ]]; then
          warn "No dotfiles backup directory found (~/dotfiles-backup-*)."
          continue
        fi
        printf '\n'
        info "Revert latest dotfiles backup:"
        info "$LATEST_BACKUP"
        info "Removes paths added by that restore and restores replaced paths."
        info "Leaves packages, Dux, and the dotfiles checkout untouched."
        info "mpv/mpv-conf is NOT reverted; delete ~/.config/mpv manually to reset it."
        printf '\n'
        if confirm_action; then
          revert_backup "$LATEST_BACKUP"
        else
          info "Cancelled."
        fi
        exit 0
        ;;
      5)
        if revert_specific_from_menu; then
          exit 0
        fi
        ;;
      6)
        printf '\n'
        info "Revert all dotfiles backups:"
        info "Applies backups newest-to-oldest and removes leftover repo links/copies."
        info "Dotfiles only: mpv/mpv-conf is NOT reverted."
        info "To reset mpv, delete ~/.config/mpv manually."
        info "Leaves packages, Dux, and the dotfiles checkout untouched."
        printf '\n'
        if confirm_action; then
          run_revert_all
        else
          info "Cancelled."
        fi
        exit 0
        ;;
      7)
        printf '\n  Bye.\n'
        exit 0
        ;;
      *)
        info "Invalid choice. Enter 1-7."
        ;;
    esac
  done
}

case "$MODE" in
  menu)
    interactive_menu
    ;;
  revert)
    run_revert
    ;;
  revert-all)
    run_revert_all
    ;;
  install)
    run_install
    ;;
esac
