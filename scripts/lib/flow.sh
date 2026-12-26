#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


run_install() {
  if ((RUN_DEPS)); then
    if ! install_dependencies; then
      log "Setup summary"
      info "Version:      v$SETUP_VERSION"
      info "Dependencies: $DEPS_STATUS"
      info "Dotfiles:     skipped (dependency install failed)"
      info "mpv-conf:     skipped (dependency install failed)"
      if ((RUN_DUX)); then
        info "Dux + Niri:   skipped (dependency install failed)"
      fi
      return 1
    fi
  fi

  if ((RUN_DOTS)); then
    restore_dotfiles
  fi

  if ((RUN_MPV)); then
    install_mpv_conf
  fi

  if ((RUN_DUX)); then
    run_dux_components
  fi

  log "Setup summary"
  info "Version:      v$SETUP_VERSION"
  info "Dependencies: $DEPS_STATUS"
  info "Dotfiles:     $DOTS_STATUS"
  info "mpv-conf:     $MPV_STATUS"
  if ((RUN_DUX)); then
    info "Dux + Niri:   $DUX_STATUS"
    info "Dux profile:  $PROFILE_STATUS"
    info "Niri config:  $NIRI_STATUS"
    info "Dux Greeter:  $GREETER_STATUS"
    info "Dux Search:   requested from official installer"
  else
    info "Dux + Niri:   skipped (--skip-dux)"
  fi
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
EOF
  if ((RUN_DUX)); then
    cat <<'EOF'
  - If DMS was already running, log out/in or reboot so the active Dux profile
    and generated Niri settings load for the whole session.
  - If the installer reports a Dux Greeter setup warning, run
    `dms-greeter install` before rebooting.
EOF
  fi
  cat <<'EOF'
  - Log into browsers, Steam, Tailscale, NetBird, Syncthing, etc. manually.
EOF

  if [[ "$DEPS_STATUS" == FAILED* || "$DOTS_STATUS" == FAILED* || "$MPV_STATUS" == FAILED* || "$DUX_STATUS" == FAILED* || "$PROFILE_STATUS" == FAILED* || "$NIRI_STATUS" == FAILED* || "$GREETER_STATUS" == FAILED* ]]; then
    return 1
  fi
  return 0
}

run_dux_components() {
  install_dux_niri || true

  if [[ "$DUX_STATUS" != FAILED* ]]; then
    maybe_import_dux_profile
    sync_dux_greeter || true
    restore_niri_config || true
  else
    info "Skipping Dux profile import and Niri config because Dux installation failed."
  fi
}

run_dux_setup() {
  if ((RUN_DEPS)); then
    if ! install_dependencies; then
      warn "Dependency installation failed; stopping Dux + Niri setup."
      return 1
    fi
  fi

  sync_dotfiles
  run_dux_components

  log "Dux + Niri setup summary"
  info "Version:      v$SETUP_VERSION"
  info "Dependencies: $DEPS_STATUS"
  info "Dux + Niri:   $DUX_STATUS"
  info "Dux profile:  $PROFILE_STATUS"
  info "Niri config:  $NIRI_STATUS"
  info "Dux Greeter:  $GREETER_STATUS"
  info "Dux Search:   requested from official installer"
  info "Repo:         $DOTFILES_DIR"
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
  - Log out/in or reboot after installing Dux, Dux Greeter, and Dux Search.
  - The Dux profile is activated automatically; if DMS was running during
    setup, log out/in or reboot so the whole session picks it up.
  - If the installer reports a Dux Greeter setup warning, run
    `dms-greeter install` before rebooting.
  - Log into browsers, Steam, Tailscale, NetBird, Syncthing, etc. manually.
EOF

  if [[ "$DEPS_STATUS" == FAILED* || "$DUX_STATUS" == FAILED* || "$PROFILE_STATUS" == FAILED* || "$NIRI_STATUS" == FAILED* || "$GREETER_STATUS" == FAILED* ]]; then
    return 1
  fi
  return 0
}
