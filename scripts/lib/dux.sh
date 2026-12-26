#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


install_dux_niri() {
  log "Installing Dux + Niri"

  if ((DRY_RUN)); then
    info "[dry-run] curl -fsSL $DUX_INSTALL_URL | sh -s -- --compositor niri --term kitty -y"
    DUX_STATUS="dry-run"
    return 0
  fi

  if ! command -v curl >/dev/null 2>&1; then
    warn "curl is required to run the Dux installer."
    DUX_STATUS="FAILED (curl missing)"
    return 1
  fi

  # Headless Dux installs need cached privilege escalation credentials. Prime
  # sudo here while the terminal is still interactive.
  if command -v sudo >/dev/null 2>&1; then
    info "Requesting sudo credentials for the headless Dux installer"
    if ! sudo -v; then
      warn "Could not cache sudo credentials for the Dux installer."
      DUX_STATUS="FAILED (sudo authentication)"
      return 1
    fi
  fi

  info "Installing compositor: niri, terminal: kitty"
  local rc=0
  if curl -fsSL "$DUX_INSTALL_URL" | sh -s -- --compositor niri --term kitty -y; then
    DUX_STATUS="installed"
  else
    rc=$?
    warn "Dux installer exited with status $rc."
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
    warn "DMS is not installed; skipping Dux profile import."
    PROFILE_STATUS="skipped (dms not found)"
    return 0
  fi

  if bash "$helper"; then
    PROFILE_STATUS="installed + activated"
  else
    rc=$?
    warn "Dux profile import/activation exited with status $rc."
    PROFILE_STATUS="FAILED (exit $rc)"
  fi
}
