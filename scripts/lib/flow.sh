#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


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
    if ((${#DOTS_STOWED[@]})); then
      info "Stowed:       ${DOTS_STOWED[*]}"
    else
      info "Stowed:       none"
    fi
    if ((${#DOTS_COPIED[@]})); then
      info "Copied:       ${DOTS_COPIED[*]}"
    else
      info "Copied:       none"
    fi
    if ((${#DOTS_SKIPPED[@]})); then
      info "Skipped:      ${DOTS_SKIPPED[*]}"
    fi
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
