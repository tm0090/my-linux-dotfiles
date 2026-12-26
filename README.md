# Experimental / Beta

> [!WARNING]
> This dotfiles repository and its setup script are **experimental (beta)**
> software. They are provided as-is, may contain bugs, and may change without
> notice. Review the script before running it and use at your own risk.

Run the one-shot setup script:

```bash
curl -fsSL https://raw.githubusercontent.com/tm0090/my-linux-dotfiles/refs/heads/main/setup-new-pc.sh | bash
```

The installer prints its version (for example `dotfiles setup v0.3.0`). You can
also check it with `setup-new-pc.sh --version`.

The interactive menu has separate options:

1. **Full setup** — installs dependencies, restores dotfiles, and installs
   mpv-conf.
2. **Dux + Niri setup** — runs the official Dux installer headless for Niri +
   Kitty, imports Dux profiles, and copies the repo's Niri config.
3. Restore dotfiles only.
4. Install dependencies only.
5–7. Revert dotfiles backups.
8. Exit.

Dux/Niri is intentionally **not** part of full setup. Run full setup first, then
Dux + Niri setup (or `--install` followed by `--dux-setup`).

Revert options and menu choices 5–7 only touch dotfiles/config. They do **not**
revert mpv/mpv-conf; delete `~/.config/mpv` manually if you want to reset mpv.

## Dependency-aware dotfile restore

`setup-new-pc.sh` always clones/syncs the dotfiles repo (needed for Dux profiles
and later reruns), but only restores configs for installed dependencies:

- `fish`, `fastfetch`, and `kitty` are stowed individually only when their
  command is installed.
- `niri` configs are copied only when both `niri` and `dms` are installed.
- The Japanese font and font cache refresh run only when `fc-cache`
  (fontconfig) is installed.
- Dux profiles are imported only when `dms` is available.

Skipped configs are listed in the output and setup summary. Rerun the setup
after installing an app to restore its config.

The setup script's functions live in `scripts/lib/*.sh`. A local checkout loads
them from disk; when the script is piped via `curl | bash`, it downloads the
same modules from this repository into a temporary directory.

## Dux + Niri setup and Dux profile import

Use menu option 2 or run:

```bash
./setup-new-pc.sh --dux-setup
```

This runs the official Dux installer headless with
`--compositor niri --term kitty -y`. After Dux/Niri finishes installing, it
imports any `.tar.gz` Dux/DMS config profile archives found in `dux/` using
`scripts/install-dux-profile.sh`, then copies the repo's Niri config into
`~/.config/niri` (backing up Dux's defaults first when needed). The profile
name is read from each archive's `profile.json`, so neither the archive filename
nor the profile name is hardcoded.

Already-imported profile names are skipped to avoid duplicates. Imported
profiles are not activated automatically—switch to the profile in
**Settings → Appearance → Profiles**. Use `--skip-profile` (or `--no-profile`)
to skip importing the profile. If Dux installation fails, profile import and
Niri config copying are skipped and the command exits non-zero.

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
bash setup-new-pc.sh --install --skip-packages --skip-mpv
```
