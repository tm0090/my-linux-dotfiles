# Obsidian — GRUB2 Dark Theme

A clean, minimal dark GRUB bootloader theme with a deep charcoal background, subtle teal grid overlay, and sharp cyan accent colors.

## Preview

Dark background · Teal accent bar on selection · Monochrome muted entries · Countdown timer

## Files

```
obsidian-grub-theme/
├── theme.txt          ← main theme config
├── background.png     ← 1920×1080 dark bg with grid
├── selected.png       ← selection highlight bar
├── icons/
│   ├── linux.png
│   ├── gnu-linux.png
│   ├── windows.png
│   ├── osx.png
│   ├── recovery.png
│   └── usb.png
├── install.sh         ← one-command installer
└── README.md
```

## Install

```bash
sudo bash install.sh
```

That's it. The script copies files, updates `/etc/default/grub`, and runs `update-grub`.

## Manual Install

```bash
sudo mkdir -p /boot/grub/themes/obsidian
sudo cp -r * /boot/grub/themes/obsidian/

# Add to /etc/default/grub:
GRUB_THEME="/boot/grub/themes/obsidian/theme.txt"

sudo update-grub   # or: sudo grub-mkconfig -o /boot/grub/grub.cfg
```

## Customization

Edit `theme.txt` to tweak:
- `color` values (hex) on any `+ label` block
- `selected_item_color` for highlighted text
- `item_height` / `item_spacing` for menu density
- Replace `background.png` with your own 1920×1080 image

## Compatibility

Tested with GRUB 2.06+ on Ubuntu, Arch, Fedora, and Debian.
For EFI systems the theme directory may be `/boot/efi/EFI/grub/themes/obsidian` — adjust the install path accordingly.
