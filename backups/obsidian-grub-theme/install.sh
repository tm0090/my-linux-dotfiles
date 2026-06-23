#!/usr/bin/env bash
# ╔══════════════════════════════════════════════╗
# ║     Obsidian GRUB Theme — Install Script     ║
# ╚══════════════════════════════════════════════╝
set -e

THEME_NAME="obsidian"
THEME_DIR="/boot/grub/themes/$THEME_NAME"
GRUB_CFG="/etc/default/grub"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── Checks ─────────────────────────────────────
if [[ $EUID -ne 0 ]]; then
  echo "✗  Please run as root: sudo $0"
  exit 1
fi

# Locate the grub config tool — try every known name & path
find_grub_tool() {
  for cmd in \
    grub-mkconfig \
    grub2-mkconfig \
    update-grub \
    /usr/sbin/grub-mkconfig \
    /usr/sbin/grub2-mkconfig \
    /sbin/grub-mkconfig \
    /sbin/grub2-mkconfig \
    /usr/bin/grub-mkconfig \
    /usr/bin/grub2-mkconfig; do
    if command -v "$cmd" &>/dev/null 2>&1 || [ -x "$cmd" ]; then
      echo "$cmd"; return 0
    fi
  done
  return 1
}
GRUB_CMD=$(find_grub_tool) || true

if [[ -z "$GRUB_CMD" ]]; then
  echo ""
  echo "  ✗  Could not find grub-mkconfig or grub2-mkconfig."
  echo ""
  echo "  Theme files were still copied to $THEME_DIR"
  echo ""
  echo "  To finish manually, run ONE of these:"
  echo "    sudo grub-mkconfig -o /boot/grub/grub.cfg"
  echo "    sudo grub2-mkconfig -o /boot/grub2/grub.cfg"
  echo "    sudo update-grub"
  echo ""
  echo "  Or check which GRUB tools you have with:"
  echo "    ls /usr/sbin/grub* /sbin/grub* 2>/dev/null"
  echo ""
  exit 0
fi

echo ""
echo "  Installing Obsidian GRUB Theme…"
echo "  ─────────────────────────────────"

# ── Install files ──────────────────────────────
mkdir -p "$THEME_DIR/icons"
cp "$SCRIPT_DIR/theme.txt"      "$THEME_DIR/"
cp "$SCRIPT_DIR/background.png" "$THEME_DIR/"
cp "$SCRIPT_DIR/selected.png"   "$THEME_DIR/"

if [[ -d "$SCRIPT_DIR/icons" ]]; then
  cp "$SCRIPT_DIR/icons/"*.png "$THEME_DIR/icons/" 2>/dev/null || true
fi

echo "  ✓  Copied theme files to $THEME_DIR"

# ── Update /etc/default/grub ──────────────────
# Remove any existing GRUB_THEME line
sed -i '/^GRUB_THEME=/d' "$GRUB_CFG"
echo "GRUB_THEME=\"$THEME_DIR/theme.txt\"" >> "$GRUB_CFG"
echo "  ✓  Set GRUB_THEME in $GRUB_CFG"

# Optional: ensure GRUB_TIMEOUT is reasonable
if ! grep -q "^GRUB_TIMEOUT=" "$GRUB_CFG"; then
  echo "GRUB_TIMEOUT=5" >> "$GRUB_CFG"
fi

# ── Regenerate GRUB config ─────────────────────
echo "  ↻  Regenerating GRUB config using: $GRUB_CMD"
if [[ "$GRUB_CMD" == *"grub2"* ]]; then
  # Fedora/RHEL — always write to /boot/grub2/grub.cfg (never the EFI wrapper)
  "$GRUB_CMD" -o /boot/grub2/grub.cfg
elif [[ "$GRUB_CMD" == "update-grub" || "$GRUB_CMD" == */update-grub ]]; then
  "$GRUB_CMD"
else
  "$GRUB_CMD" -o /boot/grub/grub.cfg
fi

echo ""
echo "  ✓  Obsidian theme installed successfully!"
echo "  ✓  Restart to see the new boot screen."
echo ""
