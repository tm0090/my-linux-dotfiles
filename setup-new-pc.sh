#!/usr/bin/env bash
# EXPERIMENTAL / BETA: use at your own risk.
# Setup and revert tool for the dotfiles repo:
#   1. Full setup: dependencies, dotfiles, mpv-conf, Dux/Niri, profile,
#      Greeter, and Search
#   2. Dux + Niri only: install Dux components, activate profile, and copy Niri config
#   3. Revert restored dotfiles from a timestamped backup (or all backups)
#      Reverts dotfiles/config only; mpv/mpv-conf is not reverted.
set -euo pipefail

# Bump this version and push the matching vX.Y.Z tag whenever setup or its
# scripts/lib helpers change. Piped runs download helpers from that tag so a
# stale raw.githubusercontent.com main cache cannot mix old and new code.
SETUP_VERSION="0.5.0"

if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
  SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
else
  SCRIPT_DIR=""
fi

SETUP_LIBRARIES=(common packages dux mpv dotfiles backup flow menu)
SETUP_LIBS_REF="${DOTFILES_SETUP_LIBS_REF:-v$SETUP_VERSION}"
SETUP_LIBS_BASE_URL="${DOTFILES_SETUP_LIBS_URL:-https://raw.githubusercontent.com/tm0090/my-linux-dotfiles/$SETUP_LIBS_REF/scripts/lib}"

if [[ -n "$SCRIPT_DIR" && -d "$SCRIPT_DIR/scripts/lib" ]]; then
  SETUP_LIB_DIR="$SCRIPT_DIR/scripts/lib"
else
  SETUP_LIB_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-setup-libs.XXXXXX")"
  trap 'rm -rf -- "$SETUP_LIB_DIR"' EXIT
  if ! command -v curl >/dev/null 2>&1; then
    printf 'ERROR: curl is required to load setup libraries when setup-new-pc.sh is run standalone.\n' >&2
    exit 1
  fi
  for _lib in "${SETUP_LIBRARIES[@]}"; do
    if ! curl -fsSL "$SETUP_LIBS_BASE_URL/$_lib.sh" -o "$SETUP_LIB_DIR/$_lib.sh"; then
      printf 'ERROR: Could not download setup library: %s.sh\n' "$_lib" >&2
      exit 1
    fi
  done
fi

for _lib in "${SETUP_LIBRARIES[@]}"; do
  # shellcheck source=/dev/null
  source "$SETUP_LIB_DIR/$_lib.sh"
done
unset _lib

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
RUN_DUX=1
RUN_PROFILE=1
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
NIRI_STATUS="skipped"
GREETER_STATUS="skipped"
declare -A PROTECTED_PATHS=()
declare -a DOTS_STOWED=()
declare -a DOTS_COPIED=()
declare -a DOTS_SKIPPED=()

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

while (($#)); do
  case "$1" in
    --menu)
      MODE="menu"
      ;;
    --install)
      MODE="install"
      ;;
    --dux|--dux-setup|--install-dux)
      MODE="dux"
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
    --no-dux|--skip-dux)
      choose_install_mode
      RUN_DUX=0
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
    -V|--version)
      printf 'dotfiles setup v%s\n' "$SETUP_VERSION"
      exit 0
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

if [[ "$MODE" == "install" ]] && (( !RUN_DEPS && !RUN_DOTS && !RUN_MPV && !RUN_DUX )); then
  die "Nothing to do: all setup stages are disabled."
fi

if [[ -z "${HOME:-}" || "$HOME" == "/" ]]; then
  die "HOME is not set to a normal user directory."
fi

if ((EUID == 0)); then
  die "Run this as your normal user, not root. Package steps call sudo themselves."
fi

case "$MODE" in
  menu)
    interactive_menu
    ;;
  revert)
    printf 'dotfiles setup v%s\n' "$SETUP_VERSION"
    run_revert
    ;;
  revert-all)
    printf 'dotfiles setup v%s\n' "$SETUP_VERSION"
    run_revert_all
    ;;
  install)
    printf 'dotfiles setup v%s\n' "$SETUP_VERSION"
    run_install
    ;;
  dux)
    printf 'dotfiles setup v%s\n' "$SETUP_VERSION"
    run_dux_setup
    ;;
esac
