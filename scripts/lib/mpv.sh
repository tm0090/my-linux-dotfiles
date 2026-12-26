#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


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
