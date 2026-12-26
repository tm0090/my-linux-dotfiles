#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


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
