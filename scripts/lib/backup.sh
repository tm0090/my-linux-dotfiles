#!/usr/bin/env bash
# Sourced helper library for setup-new-pc.sh. Do not execute directly.


init_backup() {
  [[ -z "$MANIFEST" ]] || return 0

  local stamp
  stamp="$(date +%Y%m%d-%H%M%S)"
  BACKUP_DIR="$HOME/dotfiles-backup-$stamp"
  local n=1
  while [[ -e "$BACKUP_DIR" || -L "$BACKUP_DIR" ]]; do
    BACKUP_DIR="$HOME/dotfiles-backup-$stamp-$n"
    n=$((n + 1))
  done
  mkdir -p -- "$BACKUP_DIR"
  MANIFEST="$BACKUP_DIR/.dotfiles-manifest"
  printf 'home\t%s\n' "$HOME" > "$MANIFEST"
  info "Backup: $BACKUP_DIR"
}

record_action() {
  local kind="$1" action="$2" rel="$3" extra="${4:-}"
  init_backup
  printf '%s\t%s\t%s\t%s\n' "$kind" "$action" "$rel" "$extra" >> "$MANIFEST"
}

backup_path() {
  local path="$1"
  local rel="${path#"$HOME"/}"
  [[ "$rel" != "$path" ]] || rel="external/$(basename -- "$path")"

  if ((DRY_RUN)); then
    info "[dry-run] would back up: $rel"
    BACKUP_REL="$rel"
    return 0
  fi

  init_backup
  local dst="$BACKUP_DIR/$rel"
  mkdir -p -- "$(dirname -- "$dst")"
  mv -- "$path" "$dst"
  BACKUP_REL="$rel"
  info "backed up: $rel"
}

latest_backup() {
  LATEST_BACKUP=""
  local dir
  for dir in "$HOME"/dotfiles-backup-*; do
    [[ -d "$dir" ]] || continue
    LATEST_BACKUP="$dir"
  done
}

validate_rel() {
  case "$1" in
    ""|/*|.|..|../*|*/..|*/../*) return 1 ;;
  esac
  return 0
}

remove_path() {
  local path="$1"
  if [[ -e "$path" || -L "$path" ]]; then
    rm -rf -- "$path"
    return 0
  fi
  return 1
}

revert_backup() {
  local backup_dir="$1"
  [[ -d "$backup_dir" ]] || die "Backup directory not found: $backup_dir"

  local manifest="$backup_dir/.dotfiles-manifest"
  local kind action rel extra src dest
  local removed=0 restored=0 dirs_removed=0 skipped=0

  log "Reverting dotfiles"
  info "Backup: $backup_dir"

  if [[ ! -f "$manifest" ]]; then
    info "No manifest found; restoring backed-up files only."
    while IFS= read -r -d '' src; do
      rel="${src#"$backup_dir"/}"
      if ! validate_rel "$rel"; then
        warn "Skipping unsafe backup path: $rel"
        skipped=$((skipped + 1))
        continue
      fi
      dest="$HOME/$rel"
      mkdir -p -- "$(dirname -- "$dest")"
      remove_path "$dest" || true
      cp -a -- "$src" "$dest"
      PROTECTED_PATHS["$rel"]=1
      restored=$((restored + 1))
      info "restored: $rel"
    done < <(find "$backup_dir" \( -type f -o -type l \) ! -name '.dotfiles-manifest' -print0 | sort -z)

    if command -v fc-cache >/dev/null 2>&1 && [[ -d "$HOME/.local/share/fonts" ]]; then
      info "Refreshing font cache"
      fc-cache -f "$HOME/.local/share/fonts" || true
    fi

    log "Revert summary"
    info "Restored:     $restored path(s)"
    info "Removed:      0"
    info "Backup kept:  $backup_dir"
    info "Packages, Dux, and the dotfiles checkout were left untouched."
    info "mpv/mpv-conf was NOT reverted; delete ~/.config/mpv manually to reset it."
    return 0
  fi

  # 1. Remove files/symlinks that the restore added.
  while IFS=$'\t' read -r kind action rel extra; do
    [[ "$kind" == "file" && "$action" == "added" ]] || continue
    if ! validate_rel "$rel"; then
      warn "Skipping unsafe manifest path: $rel"
      skipped=$((skipped + 1))
      continue
    fi
    dest="$HOME/$rel"
    if remove_path "$dest"; then
      removed=$((removed + 1))
      info "removed: $rel"
    fi
  done < "$manifest"

  # 2. Restore files/symlinks that the restore replaced.
  while IFS=$'\t' read -r kind action rel extra; do
    [[ "$kind" == "file" && "$action" == "replaced" ]] || continue
    if ! validate_rel "$rel" || ! validate_rel "$extra"; then
      warn "Skipping unsafe manifest path: $rel"
      skipped=$((skipped + 1))
      continue
    fi
    src="$backup_dir/$extra"
    if [[ ! -e "$src" && ! -L "$src" ]]; then
      warn "Missing backup entry: $extra"
      skipped=$((skipped + 1))
      continue
    fi
    dest="$HOME/$rel"
    remove_path "$dest" || true
    mkdir -p -- "$(dirname -- "$dest")"
    cp -a -- "$src" "$dest"
    PROTECTED_PATHS["$rel"]=1
    restored=$((restored + 1))
    info "restored: $rel"
  done < "$manifest"

  # 3. Remove now-empty directories that the restore created.
  while IFS= read -r rel; do
    validate_rel "$rel" || continue
    dest="$HOME/$rel"
    if [[ -d "$dest" && ! -L "$dest" ]] && rmdir -- "$dest" 2>/dev/null; then
      dirs_removed=$((dirs_removed + 1))
      info "removed dir: $rel"
    fi
  done < <(awk -F '\t' '$1 == "dir" && $2 == "created" { print $3 }' "$manifest" | sort -r)

  # 4. Restore paths that were replaced by directories, if still empty.
  while IFS=$'\t' read -r kind action rel extra; do
    [[ "$kind" == "dir" && "$action" == "replaced" ]] || continue
    if ! validate_rel "$rel" || ! validate_rel "$extra"; then
      warn "Skipping unsafe manifest path: $rel"
      skipped=$((skipped + 1))
      continue
    fi
    src="$backup_dir/$extra"
    if [[ ! -e "$src" && ! -L "$src" ]]; then
      warn "Missing backup entry: $extra"
      skipped=$((skipped + 1))
      continue
    fi
    dest="$HOME/$rel"
    if [[ -d "$dest" && ! -L "$dest" ]]; then
      if [[ -n "$(ls -A -- "$dest" 2>/dev/null || true)" ]]; then
        warn "Skipping restore of $rel: $dest is not empty."
        skipped=$((skipped + 1))
        continue
      fi
      rmdir -- "$dest" || {
        warn "Skipping restore of $rel: could not remove $dest."
        skipped=$((skipped + 1))
        continue
      }
    elif [[ -e "$dest" || -L "$dest" ]]; then
      remove_path "$dest" || true
    fi
    mkdir -p -- "$(dirname -- "$dest")"
    cp -a -- "$src" "$dest"
    PROTECTED_PATHS["$rel"]=1
    restored=$((restored + 1))
    info "restored: $rel"
  done < "$manifest"

  if command -v fc-cache >/dev/null 2>&1 && [[ -d "$HOME/.local/share/fonts" ]]; then
    info "Refreshing font cache"
    fc-cache -f "$HOME/.local/share/fonts" || true
  fi

  log "Revert summary"
  info "Restored:     $restored path(s)"
  info "Removed:      $removed file(s), $dirs_removed dir(s)"
  if ((skipped > 0)); then
    info "Skipped:      $skipped path(s)"
  fi
  info "Backup kept:  $backup_dir"
  info "Packages, Dux, and the dotfiles checkout were left untouched."
  info "mpv/mpv-conf was NOT reverted; delete ~/.config/mpv manually to reset it."
}

is_protected_path() {
  local rel="$1"
  while :; do
    [[ -z "${PROTECTED_PATHS[$rel]:-}" ]] || return 0
    [[ "$rel" == */* ]] || return 1
    rel="${rel%/*}"
  done
}

cleanup_leftover_repo_file() {
  local src="$1" rel="$2"
  local dest="$HOME/$rel"
  is_protected_path "$rel" && return 0

  if is_repo_link "$dest" "$src"; then
    remove_path "$dest" || return 0
    LEFTOVER_REMOVED=$((LEFTOVER_REMOVED + 1))
    info "removed leftover link: $rel"
  elif [[ -f "$dest" && ! -L "$dest" ]] && cmp -s -- "$src" "$dest"; then
    remove_path "$dest" || return 0
    LEFTOVER_REMOVED=$((LEFTOVER_REMOVED + 1))
    info "removed leftover file: $rel"
  fi
}

cleanup_copy_tree_leftovers() {
  local src_root="$1" rel_root="$2"
  local src rel src_dir rel_dir dest_rel dest

  [[ -d "$DOTFILES_DIR/$src_root" ]] || return 0

  while IFS= read -r -d '' src; do
    rel="${src#"$DOTFILES_DIR/$src_root"/}"
    cleanup_leftover_repo_file "$src" "$rel_root/$rel"
  done < <(find "$DOTFILES_DIR/$src_root" -type f -print0 | sort -z)

  while IFS= read -r rel_dir; do
    if [[ -n "$rel_dir" ]]; then
      dest_rel="$rel_root/$rel_dir"
    else
      dest_rel="$rel_root"
    fi
    is_protected_path "$dest_rel" && continue
    dest="$HOME/$dest_rel"
    if [[ -d "$dest" && ! -L "$dest" ]] && rmdir -- "$dest" 2>/dev/null; then
      LEFTOVER_DIRS_REMOVED=$((LEFTOVER_DIRS_REMOVED + 1))
      info "removed leftover dir: $dest_rel"
    fi
  done < <(
    {
      printf '%s\n' ""
      find "$DOTFILES_DIR/$src_root" -mindepth 1 -type d -printf '%P\n'
    } | sort -r
  )
}

cleanup_leftover_dotfiles() {
  local pkg rel_top pkg_src rel src

  if [[ ! -d "$DOTFILES_DIR" ]]; then
    warn "Dotfiles checkout not found at $DOTFILES_DIR; skipping leftover repo-file cleanup."
    return 0
  fi

  for pkg in "${STOW_PACKAGES[@]}"; do
    rel_top=".config/$pkg"
    pkg_src="$DOTFILES_DIR/$pkg/$rel_top"
    [[ -d "$pkg_src" ]] || continue
    while IFS= read -r -d '' src; do
      rel="${src#"$pkg_src"/}"
      if is_local_stow_file "$pkg" "$rel"; then
        continue
      fi
      cleanup_leftover_repo_file "$src" "$rel_top/$rel"
    done < <(find "$pkg_src" -type f -print0 | sort -z)
  done

  cleanup_copy_tree_leftovers "niri/.config/niri" ".config/niri"
  cleanup_copy_tree_leftovers "fonts/.local/share/fonts" ".local/share/fonts"
}

run_revert_all() {
  local -a backups=()
  local dir i

  for dir in "$HOME"/dotfiles-backup-*; do
    [[ -d "$dir" ]] || continue
    backups+=("$dir")
  done
  if ((${#backups[@]} == 0)); then
    die "No dotfiles backup directory found (~/dotfiles-backup-*)."
  fi

  if ((DRY_RUN)); then
    info "[dry-run] would revert all dotfiles backups (newest first):"
    for ((i = ${#backups[@]} - 1; i >= 0; i--)); do
      info "  ${backups[$i]}"
    done
    info "[dry-run] would remove leftover repo-managed dotfiles not restored from a backup"
    info "[dry-run] mpv/mpv-conf would NOT be reverted; delete ~/.config/mpv manually to reset it"
    return 0
  fi

  for ((i = ${#backups[@]} - 1; i >= 0; i--)); do
    revert_backup "${backups[$i]}"
  done

  LEFTOVER_REMOVED=0
  LEFTOVER_DIRS_REMOVED=0
  log "Cleaning up leftover dotfiles"
  cleanup_leftover_dotfiles

  if command -v fc-cache >/dev/null 2>&1 && [[ -d "$HOME/.local/share/fonts" ]]; then
    info "Refreshing font cache"
    fc-cache -f "$HOME/.local/share/fonts" || true
  fi

  log "Revert-all summary"
  info "Backups reverted:           ${#backups[@]}"
  info "Leftover repo files removed: $LEFTOVER_REMOVED"
  info "Leftover empty dirs removed: $LEFTOVER_DIRS_REMOVED"
  info "Backups kept:               ${#backups[@]} backup(s)"
  info "Packages, Dux, and the dotfiles checkout were left untouched."
  info "mpv/mpv-conf was NOT reverted; delete ~/.config/mpv manually to reset it."
}

run_revert() {
  local target="$REVERT_DIR"
  if [[ -z "$target" ]]; then
    latest_backup
    target="$LATEST_BACKUP"
    [[ -n "$target" ]] || die "No dotfiles backup directory found (~/dotfiles-backup-*)."
  fi

  if ((DRY_RUN)); then
    info "[dry-run] would revert dotfiles from $target"
    return 0
  fi
  revert_backup "$target"
}
