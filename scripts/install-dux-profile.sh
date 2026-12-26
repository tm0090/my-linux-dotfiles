#!/usr/bin/env bash
# Import Dux/DMS config profile archives as new profiles.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROFILE_DIR="${DUX_PROFILE_DIR:-$SCRIPT_DIR/../dux}"
DRY_RUN=0
FORCE=0
declare -a ARCHIVES=()

usage() {
  cat <<'EOF'
Usage: install-dux-profile.sh [options] [ARCHIVE ...]

Import Dux/DMS config profile archives as new profiles.

With no ARCHIVE arguments, every *.tar.gz in the repository's dux/ directory
is considered. The profile name is read from each archive's profile.json;
the archive filename does not need to match the profile name.

Profiles whose names already exist in `dms profile list` are skipped unless
--force is used. Imported profiles are not activated.

Options:
  -n, --dry-run   Validate archives and show what would be imported
      --force     Import even when a profile with the same name exists
  -h, --help      Show this help
EOF
}

info() { printf '  %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

while (($#)); do
  case "$1" in
    -n|--dry-run)
      DRY_RUN=1
      ;;
    --force)
      FORCE=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      while (($#)); do
        ARCHIVES+=("$1")
        shift
      done
      break
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      ARCHIVES+=("$1")
      ;;
  esac
  shift
done

if ((${#ARCHIVES[@]} == 0)); then
  shopt -s nullglob
  ARCHIVES=("$PROFILE_DIR"/*.tar.gz)
  shopt -u nullglob
  if ((${#ARCHIVES[@]} == 0)); then
    info "No Dux profile archives found in $PROFILE_DIR; skipping."
    exit 0
  fi
fi

if ! command -v python3 >/dev/null 2>&1; then
  die "python3 is required to read profile names from Dux archives."
fi

read_profile_name() {
  local archive="$1"
  tar -xOzf "$archive" profile.json 2>/dev/null | python3 -c '
import json
import sys

try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(1)
name = data.get("name") if isinstance(data, dict) else None
if not isinstance(name, str) or not name.strip():
    sys.exit(1)
print(name)
'
}

declare -A EXISTING_NAMES=()
if command -v dms >/dev/null 2>&1; then
  if list_output="$(dms profile list 2>/dev/null)"; then
    while IFS=$'\t' read -r id name; do
      [[ -n "${id:-}" && -n "${name:-}" ]] || continue
      EXISTING_NAMES["$name"]="$id"
    done <<< "$list_output"
  elif ((DRY_RUN)); then
    warn "Could not list existing DMS profiles; continuing dry-run."
  else
    die "Could not list existing DMS profiles with: dms profile list"
  fi
elif ((DRY_RUN == 0)); then
  die "dms command not found. Install Dux before importing Dux profiles."
fi

failed=0
imported=0
skipped=0

for archive in "${ARCHIVES[@]}"; do
  if [[ ! -f "$archive" ]]; then
    warn "Profile archive not found: $archive"
    failed=1
    continue
  fi

  if ! tar -tzf "$archive" >/dev/null 2>&1; then
    warn "Not a valid .tar.gz archive: $archive"
    failed=1
    continue
  fi

  if ! name="$(read_profile_name "$archive")"; then
    warn "Invalid Dux profile archive (missing or invalid profile.json): $archive"
    failed=1
    continue
  fi

  if [[ -n "${EXISTING_NAMES[$name]+x}" && $FORCE -eq 0 ]]; then
    info "Skipping '$name' (already exists as ${EXISTING_NAMES[$name]}): $archive"
    skipped=$((skipped + 1))
    continue
  fi

  if ((DRY_RUN)); then
    info "[dry-run] dms profile import \"$archive\"  # profile: $name"
    continue
  fi

  if output="$(dms profile import "$archive")"; then
    id="$(printf '%s\n' "$output" | tail -n 1)"
    info "Imported '$name' (id: ${id:-unknown}) from $archive"
    EXISTING_NAMES["$name"]="$id"
    imported=$((imported + 1))
  else
    rc=$?
    warn "Failed to import '$name' from $archive (exit $rc)."
    failed=1
  fi
done

info "Dux profiles: $imported imported, $skipped skipped, $failed failed"
if ((failed > 0)); then
  exit 1
fi
