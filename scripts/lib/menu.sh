#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


usage() {
  printf 'Usage: setup-new-pc.sh v%s [options]\n\n' "${SETUP_VERSION:-unknown}"
  cat <<'EOF'
With no options, shows an interactive menu:
  1) Full setup (packages, dotfiles, mpv-conf, Dux/Niri, profile, Greeter, Search)
  2) Dux + Niri setup only (for installing/rerunning Dux later)
  3) Restore dotfiles only (no packages, Dux, or mpv-conf)
  4) Install dependencies only (no dotfiles, Dux, or mpv-conf changes)
  5) Revert latest dotfiles backup
  6) Revert a specific dotfiles backup
  7) Revert all dotfiles backups (reset dotfiles; mpv is NOT reverted)
  8) Exit

Setup options:
  --menu                  Show the interactive menu
  --install               Run the full setup without the menu
  --dux, --dux-setup      Run only the Dux + Niri stage (with Dux Greeter and
                          Dux Search), then activate the profile and copy Niri
  --skip-dux, --no-dux    Skip the Dux + Niri stage during full setup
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
      --skip-dots         Skip dotfile restore (full setup)
      --skip-mpv          Skip mpv-conf installation (full setup)
      --skip-profile      Skip Dux profile import (full or Dux-only setup)
      --no-profile        Alias for --skip-profile
      --repo-url URL      Dotfiles Git remote to clone/fetch
      --dotfiles-dir DIR  Dotfiles checkout path (default: repo root or ~/dotfiles)
  -V, --version           Show setup script version
  -h, --help              Show this help

Revert scope:
  --revert, --revert-all, and menu options 5-7 only touch dotfiles/config.
  mpv/mpv-conf is NOT reverted, including ~/.config/mpv and ~/mpv-backup-*.
  To reset mpv, delete ~/.config/mpv manually (or use mpv-conf's installer).

Restored dotfiles (only for installed dependencies):
  stow: fish, fastfetch, kitty (each only when its command is installed)
  copy: niri configs (requires niri and dms)
        mochiy-pop-one Japanese font + font cache (requires fc-cache/fontconfig)
  The dotfiles repo is still synced so Dux profiles and later reruns work.

Full setup includes Dux + Niri:
  Runs the official Dux installer headless for Niri + Kitty, and requests
  Dux Greeter (which configures greetd) and Dux Search. It then imports and
  activates every *.tar.gz in ~/dotfiles/dux (existing profile names are
  skipped) and copies the repo's Niri config into ~/.config/niri.
  Activation uses the running DMS shell when available; otherwise it writes
  the profile into DMS settings/session for the next login, then syncs that
  profile to Dux Greeter. Use --skip-dux to omit this stage. Menu option 2 runs
  this stage by itself for later reruns.
EOF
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
    printf '\n  dotfiles setup v%s\n  ====================\n\n' "$SETUP_VERSION"
    if [[ -n "$LATEST_BACKUP" ]]; then
      info "Latest backup: $LATEST_BACKUP"
    else
      info "Latest backup: none"
    fi
    cat <<'EOF'

  1) Full setup (packages + dotfiles + mpv-conf + Dux/Niri + Greeter + Search)
  2) Dux + Niri setup only (Dux + profile + Niri config + Greeter + Search)
  3) Restore dotfiles only (no packages, Dux, or mpv-conf)
  4) Install dependencies only (no dotfiles, Dux, or mpv-conf changes)
  5) Revert latest dotfiles backup
  6) Revert a specific dotfiles backup
  7) Revert all dotfiles backups (reset dotfiles; mpv is NOT reverted)
  8) Exit

  Revert options 5-7 only touch dotfiles/config; mpv/mpv-conf is not reverted.
  To reset mpv, delete ~/.config/mpv manually.

EOF
    printf '  Select [1-8]: '
    read_answer
    case "$REPLY" in
      1)
        printf '\n'
        info "Full setup:"
        info "Dependencies, dotfiles, mpv-conf, Dux + Niri, Dux profile, Greeter/greetd, and Dux Search"
        info "Dux Greeter configures the system login screen through greetd."
        printf '\n'
        if confirm_action; then
          MODE="install"
          RUN_DEPS=1
          RUN_DOTS=1
          RUN_MPV=1
          RUN_DUX=1
          RUN_PROFILE=1
          run_install || exit 1
        else
          info "Cancelled."
        fi
        exit 0
        ;;
      2)
        printf '\n'
        info "Dux + Niri setup only:"
        info "Install Dux/Niri, Dux Greeter/greetd, and Dux Search; activate profile and copy Niri config"
        printf '\n'
        if confirm_action; then
          MODE="dux"
          RUN_DEPS=1
          RUN_DUX=1
          RUN_PROFILE=1
          run_dux_setup || exit 1
        else
          info "Cancelled."
        fi
        exit 0
        ;;
      3)
        printf '\n'
        info "Restore dotfiles only:"
        info "Stow/copy configs for installed apps; sync repo for Dux profiles"
        printf '\n'
        if confirm_action; then
          MODE="install"
          RUN_DEPS=0
          RUN_DOTS=1
          RUN_MPV=0
          RUN_DUX=0
          run_install || exit 1
        else
          info "Cancelled."
        fi
        exit 0
        ;;
      4)
        printf '\n'
        info "Install dependencies only:"
        info "pacman packages only; no dotfiles, Dux, or mpv-conf changes"
        printf '\n'
        if confirm_action; then
          MODE="install"
          RUN_DEPS=1
          RUN_DOTS=0
          RUN_MPV=0
          RUN_DUX=0
          run_install || exit 1
        else
          info "Cancelled."
        fi
        exit 0
        ;;
      5)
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
      6)
        if revert_specific_from_menu; then
          exit 0
        fi
        ;;
      7)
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
      8)
        printf '\n  Bye.\n'
        exit 0
        ;;
      *)
        info "Invalid choice. Enter 1-8."
        ;;
    esac
  done
}
