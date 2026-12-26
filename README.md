Run the one-shot setup script:

```bash
curl -fsSL https://raw.githubusercontent.com/tm0090/my-linux-dotfiles/refs/heads/main/setup-new-pc.sh | bash
```

Revert options and menu choices 4–6 only touch dotfiles/config. They do **not**
revert mpv/mpv-conf; delete `~/.config/mpv` manually if you want to reset mpv.

## Dux profile import

Full setup imports any `.tar.gz` Dux/DMS config profile archives found in `dux/`
after restoring dotfiles, using `scripts/install-dux-profile.sh`. The profile
name is read from each archive's `profile.json`, so neither the archive filename
nor the profile name is hardcoded.

Already-imported profile names are skipped to avoid duplicates. Imported
profiles are not activated automatically—switch to the profile in
**Settings → Appearance → Profiles**. Use `--skip-profile` (or `--no-profile`)
to disable this stage.

Run the helper directly with:

```bash
./scripts/install-dux-profile.sh
./scripts/install-dux-profile.sh --dry-run
./scripts/install-dux-profile.sh --force
```

`--force` imports even when a profile with the same name already exists.
Explicit archive paths can also be passed as arguments.

## Manual dependency installation

### Arch Linux / CachyOS

```bash
sudo pacman -Syu --needed git stow curl unzip fontconfig fish fastfetch kitty mpv yt-dlp ffmpeg scrcpy android-tools libpulse python
```

### Fedora

Install the corresponding Fedora packages manually:

```bash
sudo dnf upgrade
sudo dnf install git stow curl unzip fontconfig fish fastfetch kitty mpv yt-dlp ffmpeg scrcpy android-tools pulseaudio-utils python3
```

Package names can vary slightly between Fedora releases. The Fedora names above are starting points; use `dnf search <package>` to confirm availability if a package is unavailable.

The setup script's interactive package stage is designed for Arch-based systems. On Fedora, install dependencies manually, then use the setup script with package installation skipped:

```bash
curl -fsSL https://raw.githubusercontent.com/tm0090/my-linux-dotfiles/refs/heads/main/setup-new-pc.sh -o setup-new-pc.sh
bash setup-new-pc.sh --install --skip-packages --skip-mpv --no-dux
```
