#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


verify_commands() {
  local cmd missing=()
  for cmd in "${ARCH_COMMANDS[@]}"; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  if ((${#missing[@]})); then
    warn "Missing commands after dependency install: ${missing[*]}"
    return 1
  fi
  info "All dotfile dependencies are present."
}

install_pacman_packages() {
  # When this script is piped (curl | bash), stdin is the script itself, so
  # pacman's confirmation prompt would immediately hit EOF. Use the terminal.
  if { true </dev/tty; } 2>/dev/null; then
    sudo pacman -Syu --needed "$@" </dev/tty
  else
    sudo pacman -Syu --needed "$@"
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
    if ! verify_commands; then
      DEPS_STATUS="FAILED (missing commands)"
      return 1
    fi
    DEPS_STATUS="already installed"
    return 0
  fi

  info "Missing packages: ${missing[*]}"
  info "Review the pacman transaction and confirm with y when prompted."
  local rc=0
  if install_pacman_packages "${missing[@]}"; then
    if ! verify_commands; then
      DEPS_STATUS="FAILED (missing commands)"
      return 1
    fi
    DEPS_STATUS="installed"
  else
    rc=$?
    warn "Package installation exited with status $rc; stopping setup."
    DEPS_STATUS="FAILED (exit $rc)"
    return 1
  fi
}
