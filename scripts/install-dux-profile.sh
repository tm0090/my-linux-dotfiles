#!/usr/bin/env bash
# Import and activate Dux/DMS config profile archives.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROFILE_DIR="${DUX_PROFILE_DIR:-$SCRIPT_DIR/../dux}"
DRY_RUN=0
FORCE=0
NO_ACTIVATE=0
declare -a ARCHIVES=()

usage() {
  cat <<'EOF'
Usage: install-dux-profile.sh [options] [ARCHIVE ...]

Import Dux/DMS config profile archives and activate them.

With no ARCHIVE arguments, every *.tar.gz in the repository's dux/ directory
is considered. The profile name is read from each archive's profile.json;
the archive filename does not need to match the profile name.

Profiles whose names already exist in `dms profile list` are skipped unless
--force is used. Profiles are then activated: through the running DMS shell
when available, otherwise by updating DMS settings/session so the profile is
active on the next login.

Options:
  -n, --dry-run   Validate archives and show what would be imported/activated
      --force     Import even when a profile with the same name exists
      --no-activate  Import/keep the profile without activating it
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
    --no-activate)
      NO_ACTIVATE=1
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

dms_service_active() {
  command -v systemctl >/dev/null 2>&1 &&
    systemctl --user is-active --quiet dms.service 2>/dev/null
}

activate_dux_profile() {
  local id="$1" name="$2"
  local ipc_out=""

  if ((DRY_RUN)); then
    info "[dry-run] would activate '$name' (id: $id)"
    return 0
  fi

  # Prefer the live shell: it applies the profile and rewrites DMS/Niri files.
  if command -v dms >/dev/null 2>&1; then
    if ipc_out="$(timeout 10 dms ipc call config-profile apply "$id" 2>/dev/null)" &&
      [[ "$ipc_out" == SUCCESS:* ]]; then
      info "Activated '$name' ($id) via DMS"
      return 0
    fi
  fi

  # Offline activation: stop a running shell so it cannot overwrite the files,
  # merge the profile into DMS settings/session, then start the shell again.
  local restart_dms=0
  if dms_service_active; then
    restart_dms=1
    info "Stopping DMS shell to apply the profile offline"
    if ! systemctl --user stop dms.service 2>/dev/null; then
      warn "Could not stop dms.service; cannot safely activate '$name' offline."
      return 1
    fi
  fi

  local merge_rc=0
  python3 - "$id" <<'PY' || merge_rc=$?
import json
import os
import pathlib
import sys
import tempfile

pid = sys.argv[1]
home = pathlib.Path(os.path.expanduser("~"))
config_home = pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or (home / ".config"))
state_home = pathlib.Path(os.environ.get("XDG_STATE_HOME") or (home / ".local" / "state"))
profile_path = config_home / "dms" / "profiles" / pid / "profile.json"
settings_path = config_home / "dms" / "settings.json"
session_path = state_home / "dms" / "session.json"


def fail(message):
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(1)


if not profile_path.is_file():
    fail(f"profile not found: {profile_path}")
try:
    profile = json.loads(profile_path.read_text())
except Exception as exc:
    fail(f"cannot read {profile_path}: {exc}")
if not isinstance(profile, dict):
    fail(f"invalid profile file: {profile_path}")


def read_object(path):
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text())
    except Exception as exc:
        fail(f"cannot parse {path}: {exc}")
    if not isinstance(data, dict):
        fail(f"unexpected JSON in {path}")
    return data


def write_object(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        mode = path.stat().st_mode & 0o777
    except FileNotFoundError:
        mode = 0o644
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".dotfiles-", text=True)
    try:
        with os.fdopen(fd, "w") as fh:
            json.dump(data, fh, indent=2)
            fh.write("\n")
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


settings = read_object(settings_path)
session = read_object(session_path)
profile_settings = profile.get("settings") or {}
profile_session = profile.get("session") or {}
if not isinstance(profile_settings, dict) or not isinstance(profile_session, dict):
    fail(f"invalid settings/session in {profile_path}")

if "configVersion" not in settings and "configVersion" in profile:
    settings["configVersion"] = profile["configVersion"]
settings.update(profile_settings)

if "configVersion" not in session and "sessionConfigVersion" in profile:
    session["configVersion"] = profile["sessionConfigVersion"]
session.update(profile_session)
session["activeConfigProfile"] = pid

order = session.get("configProfileOrder")
if not isinstance(order, list):
    order = []
order = [entry for entry in order if isinstance(entry, str)]
if pid not in order:
    order.insert(0, pid)
session["configProfileOrder"] = order

write_object(settings_path, settings)
write_object(session_path, session)
PY
  if ((merge_rc != 0)); then
    warn "Failed to activate '$name' ($id) in DMS settings/session."
    if ((restart_dms)); then
      systemctl --user start dms.service >/dev/null 2>&1 || true
    fi
    return 1
  fi
  info "Activated '$name' ($id) in DMS settings (applies on next login)"

  if ((restart_dms)); then
    info "Restarting DMS shell to load the active profile"
    if ! systemctl --user start dms.service 2>/dev/null; then
      warn "DMS shell was stopped but dms.service could not be restarted; log out/in to apply the profile."
      return 1
    fi
    local current="" attempt
    for attempt in 1 2 3 4 5 6 7 8 9 10; do
      current="$(timeout 10 dms ipc call config-profile current 2>/dev/null || true)"
      if [[ "$current" == "$id"$'\t'"$name" ]]; then
        info "Verified active Dux profile: $name"
        return 0
      fi
      sleep 1
    done
    warn "DMS restarted, but the active profile could not be verified yet; log out/in if needed."
  fi
  return 0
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
activated=0
declare -a TARGET_IDS=()
declare -a TARGET_NAMES=()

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
    TARGET_IDS+=("${EXISTING_NAMES[$name]}")
    TARGET_NAMES+=("$name")
    skipped=$((skipped + 1))
    continue
  fi

  if ((DRY_RUN)); then
    info "[dry-run] dms profile import \"$archive\"  # profile: $name"
    TARGET_IDS+=("")
    TARGET_NAMES+=("$name")
    continue
  fi

  if output="$(dms profile import "$archive")"; then
    id="$(printf '%s\n' "$output" | tail -n 1)"
    info "Imported '$name' (id: ${id:-unknown}) from $archive"
    EXISTING_NAMES["$name"]="$id"
    TARGET_IDS+=("$id")
    TARGET_NAMES+=("$name")
    imported=$((imported + 1))
  else
    rc=$?
    warn "Failed to import '$name' from $archive (exit $rc)."
    failed=1
  fi
done

info "Dux profiles: $imported imported, $skipped skipped, $failed failed"

if ((NO_ACTIVATE)); then
  info "Dux profile activation: skipped (--no-activate)"
elif ((${#TARGET_NAMES[@]} == 0)); then
  info "Dux profile activation: none"
elif ((DRY_RUN)); then
  for i in "${!TARGET_NAMES[@]}"; do
    if [[ -n "${TARGET_IDS[$i]}" ]]; then
      info "[dry-run] would activate '${TARGET_NAMES[$i]}' (id: ${TARGET_IDS[$i]})"
    else
      info "[dry-run] would activate '${TARGET_NAMES[$i]}' (new profile)"
    fi
  done
  info "Dux profile activation: dry-run"
else
  declare -A SEEN_ACTIVATE_IDS=()
  for i in "${!TARGET_NAMES[@]}"; do
    id="${TARGET_IDS[$i]}"
    name="${TARGET_NAMES[$i]}"
    if [[ -z "$id" ]]; then
      warn "Could not resolve the imported id for profile '$name'."
      failed=1
      continue
    fi
    if [[ -n "${SEEN_ACTIVATE_IDS[$id]+x}" ]]; then
      continue
    fi
    SEEN_ACTIVATE_IDS["$id"]=1
    if activate_dux_profile "$id" "$name"; then
      activated=$((activated + 1))
    else
      failed=1
    fi
  done
  info "Dux profile activation: $activated activated"
fi

if ((failed > 0)); then
  exit 1
fi
