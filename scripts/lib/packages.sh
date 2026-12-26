#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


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
