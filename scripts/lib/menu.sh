#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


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

Restored dotfiles (only for installed dependencies):
  stow: fish, fastfetch, kitty (each only when its command is installed)
  copy: niri configs (requires niri and dms)
        mochiy-pop-one Japanese font + font cache (requires fc-cache/fontconfig)
  The dotfiles repo is still synced so Dux profiles and later reruns work.

Dux profile import:
  imports every *.tar.gz in ~/dotfiles/dux (existing profile names are skipped)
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
        info "Stow/copy configs for installed apps; sync repo for Dux profiles"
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
