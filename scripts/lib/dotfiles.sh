#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


clone_dotfiles() {
  if ((DRY_RUN)); then
    info "[dry-run] git clone $REPO_URL $DOTFILES_DIR"
    return 0
  fi
  command -v git >/dev/null 2>&1 || die "git is not installed; install it and rerun."
  [[ ! -e "$DOTFILES_DIR" || ( -d "$DOTFILES_DIR" && -z "$(ls -A -- "$DOTFILES_DIR")" ) ]] || {
    die "$DOTFILES_DIR exists but is not a Git checkout. Move it aside or pass --dotfiles-dir."
  }
  if [[ -d "$DOTFILES_DIR" ]]; then
    rmdir -- "$DOTFILES_DIR"
  fi
  mkdir -p "$(dirname -- "$DOTFILES_DIR")"
  GIT_TERMINAL_PROMPT=0 git clone "$REPO_URL" "$DOTFILES_DIR"
}

sync_dotfiles() {
  log "Syncing dotfiles repo"

  if [[ ! -e "$DOTFILES_DIR" ]] || { [[ -d "$DOTFILES_DIR" ]] && [[ -z "$(ls -A -- "$DOTFILES_DIR")" ]]; }; then
    clone_dotfiles
    return 0
  fi

  if ! is_git_checkout "$DOTFILES_DIR"; then
    die "$DOTFILES_DIR exists but is not a Git checkout. Move it aside or pass --dotfiles-dir."
  fi

  # fish rewrites this generated state file on startup. Older checkouts tracked
  # it; discard tracked churn so syncing can proceed, then clean up the stale link.
  local fish_vars="fish/.config/fish/fish_variables"
  if git -C "$DOTFILES_DIR" ls-files --error-unmatch "$fish_vars" >/dev/null 2>&1; then
    if [[ -n "$(git -C "$DOTFILES_DIR" status --porcelain -- "$fish_vars")" ]]; then
      if ((DRY_RUN)); then
        info "[dry-run] would reset generated $fish_vars"
      else
        git -C "$DOTFILES_DIR" checkout -- "$fish_vars" 2>/dev/null || true
      fi
    fi
  fi

  local dirty
  dirty="$(git -C "$DOTFILES_DIR" status --porcelain -- . ":(exclude)$fish_vars" 2>/dev/null || true)"
  if [[ -n "$dirty" ]]; then
    if ((DRY_RUN)); then
      warn "$DOTFILES_DIR has uncommitted changes; a real run would stop here."
      return 0
    fi
    git -C "$DOTFILES_DIR" status --short >&2 || true
    die "Dotfiles repo has uncommitted changes. Commit or stash them, then rerun."
  fi

  if ((DRY_RUN)); then
    info "[dry-run] git -C $DOTFILES_DIR fetch --prune origin"
    info "[dry-run] git -C $DOTFILES_DIR checkout main && git merge --ff-only origin/main"
    return 0
  fi

  GIT_TERMINAL_PROMPT=0 git -C "$DOTFILES_DIR" fetch --prune origin || die "Could not fetch dotfiles from origin."
  git -C "$DOTFILES_DIR" checkout -q main || die "Could not switch dotfiles repo to main."
  git -C "$DOTFILES_DIR" merge --ff-only -q origin/main || {
    die "Cannot fast-forward $DOTFILES_DIR to origin/main. Resolve local commits first."
  }

  # fish_variables is per-machine state now. If this pull removed it from the
  # repo, delete the stow link left behind so fish can create a local file.
  local repo_fish_vars home_fish_vars
  repo_fish_vars="$(cd -- "$DOTFILES_DIR" && pwd -P)/fish/.config/fish/fish_variables"
  home_fish_vars="$HOME/.config/fish/fish_variables"
  if [[ ! -e "$repo_fish_vars" && -L "$home_fish_vars" ]]; then
    if [[ "$(readlink -f -- "$home_fish_vars" 2>/dev/null || true)" == "$repo_fish_vars" ]]; then
      rm -f -- "$home_fish_vars"
      info "Removed stale fish_variables link; fish will recreate it as local state."
    fi
  fi

  # Dank/Matugen Kitty theme files are generated per machine. Preserve the
  # current target as a real local file and remove stale repo links/targets.
  local theme rel_theme home_theme repo_theme
  for theme in dank-tabs.conf dank-theme.conf; do
    rel_theme=".config/kitty/$theme"
    home_theme="$HOME/$rel_theme"
    repo_theme="$DOTFILES_DIR/kitty/$rel_theme"

    if [[ -L "$home_theme" ]]; then
      if [[ "$(readlink -f -- "$home_theme" 2>/dev/null || true)" == "$(readlink -f -- "$repo_theme" 2>/dev/null || true)" ]]; then
        if ((DRY_RUN)); then
          info "[dry-run] would preserve $rel_theme as a local file"
        else
          cp -L --preserve=mode,timestamps -- "$home_theme" "$home_theme.local"
          mv -f -- "$home_theme.local" "$home_theme"
          info "Converted $rel_theme to local generated state"
        fi
      fi
    fi

    # After pulling the change, the repo source will no longer exist. Do not
    # remove or overwrite the real local copy created above.
  done
}

is_local_stow_file() {
  local pkg="$1" rel="$2"
  [[ "$pkg" == kitty && ( "$rel" == dank-tabs.conf || "$rel" == dank-theme.conf ) ]]
}

is_repo_link() {
  local dest="$1" src="$2"
  local dest_real src_real
  [[ -L "$dest" ]] || return 1
  dest_real="$(readlink -f -- "$dest" 2>/dev/null || true)"
  src_real="$(readlink -f -- "$src" 2>/dev/null || true)"
  [[ -n "$dest_real" && "$dest_real" == "$src_real" ]]
}

ensure_home_dirs() {
  local rel="$1"
  local cur="" comp
  local -a parts
  IFS='/' read -r -a parts <<< "$rel"
  for comp in "${parts[@]}"; do
    [[ -n "$comp" ]] || continue
    if [[ -z "$cur" ]]; then
      cur="$comp"
    else
      cur="$cur/$comp"
    fi
    local dest="$HOME/$cur"
    if [[ -d "$dest" ]]; then
      # Existing real directories and symlinks to directories stay untouched.
      continue
    fi
    if [[ -e "$dest" || -L "$dest" ]]; then
      backup_path "$dest"
      mkdir -- "$dest"
      record_action dir replaced "$cur" "$BACKUP_REL"
    else
      mkdir -- "$dest"
      record_action dir created "$cur"
    fi
  done
}

stow_package() {
  local pkg="$1"
  local rel_top=".config/$pkg"
  local pkg_src="$DOTFILES_DIR/$pkg/$rel_top"
  local target_root="$HOME/$rel_top"
  local rel src dest srcdir

  [[ -d "$pkg_src" ]] || die "Repo package '$pkg' not found at $pkg_src"

  if [[ -L "$target_root" ]]; then
    if [[ "$(readlink -f -- "$target_root" 2>/dev/null || true)" == "$(readlink -f -- "$pkg_src")" ]]; then
      info "$rel_top is already a directory symlink to the repo; leaving it as-is."
      return 0
    fi
  fi

  if ((DRY_RUN)); then
    if [[ -L "$target_root" ]] || { [[ -e "$target_root" ]] && [[ ! -d "$target_root" ]]; }; then
      backup_path "$target_root"
    fi
    while IFS= read -r -d '' srcdir; do
      rel="${srcdir#"$pkg_src"/}"
      dest="$target_root/$rel"
      if [[ -L "$dest" ]]; then
        if ! is_repo_link "$dest" "$srcdir"; then
          backup_path "$dest"
        fi
      elif [[ -e "$dest" && ! -d "$dest" ]]; then
        backup_path "$dest"
      fi
    done < <(find "$pkg_src" -mindepth 1 -type d -print0 | sort -z)
    while IFS= read -r -d '' src; do
      rel="${src#"$pkg_src"/}"
      if is_local_stow_file "$pkg" "$rel"; then
        continue
      fi
      dest="$target_root/$rel"
      if is_repo_link "$dest" "$src"; then
        continue
      fi
      if [[ -e "$dest" || -L "$dest" ]]; then
        backup_path "$dest"
      else
        info "[dry-run] would link: $rel_top/$rel"
      fi
    done < <(find "$pkg_src" -type f -print0 | sort -z)
    if [[ "$pkg" == kitty ]]; then
      info "[dry-run] stow --no-folding --ignore='dank-(tabs|theme)\.conf$' -d $DOTFILES_DIR -t $HOME $pkg"
    else
      info "[dry-run] stow --no-folding -d $DOTFILES_DIR -t $HOME $pkg"
    fi
    return 0
  fi

  ensure_home_dirs "$(dirname -- "$rel_top")"
  if [[ -L "$target_root" ]] || { [[ -e "$target_root" ]] && [[ ! -d "$target_root" ]]; }; then
    backup_path "$target_root"
    mkdir -- "$target_root"
    record_action dir replaced "$rel_top" "$BACKUP_REL"
  elif [[ ! -d "$target_root" ]]; then
    mkdir -- "$target_root"
    record_action dir created "$rel_top"
  fi

  # Clear conflicting subdirectories/symlinks inside the package target.
  while IFS= read -r -d '' srcdir; do
    rel="${srcdir#"$pkg_src"/}"
    dest="$target_root/$rel"
    if [[ -L "$dest" ]]; then
      if is_repo_link "$dest" "$srcdir"; then
        continue
      fi
      backup_path "$dest"
      mkdir -- "$dest"
      record_action dir replaced "$rel_top/$rel" "$BACKUP_REL"
    elif [[ -e "$dest" && ! -d "$dest" ]]; then
      backup_path "$dest"
      mkdir -- "$dest"
      record_action dir replaced "$rel_top/$rel" "$BACKUP_REL"
    elif [[ ! -d "$dest" ]]; then
      mkdir -- "$dest"
      record_action dir created "$rel_top/$rel"
    fi
  done < <(find "$pkg_src" -mindepth 1 -type d -print0 | sort -z)

  # Clear conflicting files/symlinks; leave correct links and unrelated files alone.
  while IFS= read -r -d '' src; do
    rel="${src#"$pkg_src"/}"
    if is_local_stow_file "$pkg" "$rel"; then
      continue
    fi
    dest="$target_root/$rel"
    if is_repo_link "$dest" "$src"; then
      continue
    fi
    if [[ -e "$dest" || -L "$dest" ]]; then
      backup_path "$dest"
      record_action file replaced "$rel_top/$rel" "$BACKUP_REL"
    else
      record_action file added "$rel_top/$rel"
    fi
  done < <(find "$pkg_src" -type f -print0 | sort -z)

  local -a stow_args=(--no-folding -v -d "$DOTFILES_DIR" -t "$HOME")
  if [[ "$pkg" == kitty ]]; then
    stow_args+=(--ignore='dank-(tabs|theme)\.conf$')
  fi
  stow "${stow_args[@]}" "$pkg"
}

copy_tree() {
  local src_root="$1" dst_root="$2" label="$3"
  local rel_root="${dst_root#"$HOME"/}"
  local rel src dest srcdir
  local copied=0 backed_up=0 unchanged=0

  [[ -d "$src_root" ]] || die "Missing repo directory: $src_root"
  [[ "$rel_root" != "$dst_root" ]] || die "Refusing to restore outside HOME: $dst_root"
  info "Restoring $label -> $dst_root"

  if ((DRY_RUN)); then
    if [[ -L "$dst_root" ]] || { [[ -e "$dst_root" ]] && [[ ! -d "$dst_root" ]]; }; then
      backup_path "$dst_root"
    fi
    while IFS= read -r -d '' src; do
      rel="${src#"$src_root"/}"
      dest="$dst_root/$rel"
      if is_repo_link "$dest" "$src"; then
        continue
      elif [[ -f "$dest" && ! -L "$dest" ]] && cmp -s -- "$src" "$dest"; then
        continue
      elif [[ -e "$dest" || -L "$dest" ]]; then
        info "[dry-run] would back up and replace: $rel"
      else
        info "[dry-run] would copy: $rel"
      fi
    done < <(find "$src_root" -type f -print0 | sort -z)
    return 0
  fi

  ensure_home_dirs "$(dirname -- "$rel_root")"
  if [[ -L "$dst_root" ]] || { [[ -e "$dst_root" ]] && [[ ! -d "$dst_root" ]]; }; then
    backup_path "$dst_root"
    mkdir -- "$dst_root"
    record_action dir replaced "$rel_root" "$BACKUP_REL"
  elif [[ ! -d "$dst_root" ]]; then
    mkdir -- "$dst_root"
    record_action dir created "$rel_root"
  fi

  # Fix conflicting directories first so paths inside them can be written.
  while IFS= read -r -d '' srcdir; do
    rel="${srcdir#"$src_root"/}"
    dest="$dst_root/$rel"
    if [[ -L "$dest" ]] || { [[ -e "$dest" ]] && [[ ! -d "$dest" ]]; }; then
      backup_path "$dest"
      mkdir -- "$dest"
      record_action dir replaced "$rel_root/$rel" "$BACKUP_REL"
    elif [[ ! -d "$dest" ]]; then
      mkdir -- "$dest"
      record_action dir created "$rel_root/$rel"
    fi
  done < <(find "$src_root" -mindepth 1 -type d -print0 | sort -z)

  while IFS= read -r -d '' src; do
    rel="${src#"$src_root"/}"
    dest="$dst_root/$rel"
    if is_repo_link "$dest" "$src"; then
      unchanged=$((unchanged + 1))
      continue
    fi
    if [[ -f "$dest" && ! -L "$dest" ]] && cmp -s -- "$src" "$dest"; then
      unchanged=$((unchanged + 1))
      continue
    fi
    if [[ -e "$dest" || -L "$dest" ]]; then
      backup_path "$dest"
      record_action file replaced "$rel_root/$rel" "$BACKUP_REL"
      backed_up=$((backed_up + 1))
    else
      record_action file added "$rel_root/$rel"
    fi
    cp -a -- "$src" "$dest"
    copied=$((copied + 1))
    info "copied: $rel"
  done < <(find "$src_root" -type f -print0 | sort -z)

  info "Done: $copied copied, $backed_up backed up, $unchanged already current"
}

refresh_font_cache() {
  if command -v fc-cache >/dev/null 2>&1; then
    if ((DRY_RUN)); then
      info "[dry-run] fc-cache -f \"$HOME/.local/share/fonts\""
    else
      info "Refreshing font cache"
      fc-cache -f "$HOME/.local/share/fonts"
    fi
  else
    warn "fc-cache not found; install fontconfig or run fc-cache after installing packages."
  fi
}

set_dotfiles_status() {
  if ((DRY_RUN)); then
    if ((${#DOTS_STOWED[@]} + ${#DOTS_COPIED[@]} == 0)); then
      DOTS_STATUS="dry-run (no matching apps installed)"
    elif ((${#DOTS_SKIPPED[@]})); then
      DOTS_STATUS="dry-run (some skipped)"
    else
      DOTS_STATUS="dry-run"
    fi
    return 0
  fi

  if ((${#DOTS_STOWED[@]} + ${#DOTS_COPIED[@]} == 0)); then
    DOTS_STATUS="skipped (no matching apps installed)"
  elif ((${#DOTS_SKIPPED[@]})); then
    DOTS_STATUS="restored (some skipped)"
  else
    DOTS_STATUS="restored"
  fi
}

restore_niri_config() {
  log "Installing Niri config"

  if ((DRY_RUN)); then
    info "[dry-run] would copy: $DOTFILES_DIR/niri/.config/niri -> $HOME/.config/niri"
    NIRI_STATUS="dry-run"
    return 0
  fi

  local -a missing=()
  command -v niri >/dev/null 2>&1 || missing+=(niri)
  command -v dms >/dev/null 2>&1 || missing+=(dms)
  if ((${#missing[@]})); then
    warn "Cannot install Niri config: missing ${missing[*]}."
    NIRI_STATUS="FAILED (missing ${missing[*]})"
    return 1
  fi

  if copy_tree "$DOTFILES_DIR/niri/.config/niri" "$HOME/.config/niri" "niri configs"; then
    DOTS_COPIED+=("niri configs")
    NIRI_STATUS="installed"
  else
    NIRI_STATUS="FAILED (copy failed)"
    return 1
  fi
}

restore_dotfiles() {
  local pkg
  local -a stow_pkgs=() copied=() skipped=() missing_niri=()
  local niri_ready=0 fonts_ready=0

  log "Restoring dotfiles"
  sync_dotfiles

  DOTS_STOWED=()
  DOTS_COPIED=()
  DOTS_SKIPPED=()

  # Only stow a package's config when that application is installed.
  for pkg in "${STOW_PACKAGES[@]}"; do
    if command -v "$pkg" >/dev/null 2>&1; then
      stow_pkgs+=("$pkg")
    else
      info "Skipping $pkg: $pkg is not installed"
      skipped+=("$pkg (not installed)")
    fi
  done

  # The Niri configs use DMS components, so both niri and dms are required.
  command -v niri >/dev/null 2>&1 || missing_niri+=(niri)
  command -v dms >/dev/null 2>&1 || missing_niri+=(dms)
  if ((${#missing_niri[@]} == 0)); then
    niri_ready=1
  else
    info "Skipping niri configs: missing ${missing_niri[*]}"
    skipped+=("niri configs (missing ${missing_niri[*]})")
  fi

  if command -v fc-cache >/dev/null 2>&1; then
    fonts_ready=1
  else
    info "Skipping fonts: fc-cache is not installed (install fontconfig)"
    skipped+=("fonts (missing fc-cache)")
  fi
  DOTS_SKIPPED=("${skipped[@]}")

  if ((DRY_RUN)) && [[ ! -d "$DOTFILES_DIR" ]]; then
    if ((${#stow_pkgs[@]})); then
      info "[dry-run] would stow: ${stow_pkgs[*]}"
      DOTS_STOWED=("${stow_pkgs[@]}")
    fi
    if ((niri_ready)); then
      info "[dry-run] would copy: niri configs"
      copied+=("niri configs")
    fi
    if ((fonts_ready)); then
      info "[dry-run] would copy: mochiy-pop-one Japanese font"
      copied+=("mochiy-pop-one Japanese font")
    fi
    DOTS_COPIED=("${copied[@]}")
    if ((${#copied[@]})); then
      info "[dry-run] conflicts would be backed up before copying"
    fi
    if ((${#stow_pkgs[@]} + ${#copied[@]} == 0)); then
      info "[dry-run] no installed app matches dotfiles; checkout would only be synced"
    fi
    set_dotfiles_status
    return 0
  fi

  if ((${#stow_pkgs[@]})); then
    if ! command -v stow >/dev/null 2>&1; then
      if ((DRY_RUN)); then
        info "[dry-run] stow is missing; dependency install provides it"
      else
        die "stow is not installed. Install it with your package manager and rerun."
      fi
    fi

    for pkg in "${stow_pkgs[@]}"; do
      info "Stowing $pkg"
      stow_package "$pkg"
      DOTS_STOWED+=("$pkg")
    done
  fi

  if ((niri_ready)); then
    copy_tree "$DOTFILES_DIR/niri/.config/niri" "$HOME/.config/niri" "niri configs"
    DOTS_COPIED+=("niri configs")
  fi

  if ((fonts_ready)); then
    copy_tree "$DOTFILES_DIR/fonts/.local/share/fonts" "$HOME/.local/share/fonts" "mochiy-pop-one Japanese font"
    DOTS_COPIED+=("mochiy-pop-one Japanese font")
    refresh_font_cache
  fi

  set_dotfiles_status
}
