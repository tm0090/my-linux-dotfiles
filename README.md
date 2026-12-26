# Experimental / Beta

> [!WARNING]
> This dotfiles repository and its setup script are **experimental (beta)**
> software. They are provided as-is, may contain bugs, and may change without
> notice. Review the script before running it and use at your own risk.

Run the one-shot setup script:

```bash
curl -fsSL https://raw.githubusercontent.com/tm0090/my-linux-dotfiles/refs/heads/main/setup-new-pc.sh | bash
```

The installer prints its version (for example `dotfiles setup v0.5.0`). You can
also check it with `setup-new-pc.sh --version`.

The interactive menu has these options:

1. **Full setup** — installs dependencies, restores dotfiles, installs
   mpv-conf, then installs Dux + Niri, activates the Dux profile, copies the
   Niri config, and requests Dux Greeter and Dux Search from the official Dux
   installer. Dux Greeter configures greetd for the login screen.
2. **Dux + Niri setup only** — runs the Dux stage by itself for later installs
   or reruns, including the Dux profile, Niri config, Dux Greeter, and Dux
   Search.
3. Restore dotfiles only.
4. Install dependencies only.
5–7. Revert dotfiles backups.
8. Exit.

Use `--skip-dux` with `--install` to skip the Dux/Niri/Greeter/Search stage. The
full setup includes Dux by default; menu option 2 (or `--dux-setup`) remains
available to install or rerun only that stage.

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
- Dux profiles are imported/activated only when `dms` is available.

Skipped configs are listed in the output and setup summary. Rerun the setup
after installing an app to restore its config.

The setup script's functions live in `scripts/lib/*.sh`. A local checkout loads
them from disk; when the script is piped via `curl | bash`, it downloads the
same modules from this repository into a temporary directory.

## Dux + Niri setup and Dux profile import

The full setup (menu option 1 or `./setup-new-pc.sh --install`) includes this
stage automatically. To run only Dux/Niri later or rerun it, use menu option 2
or:

```bash
./setup-new-pc.sh --dux-setup
```

The official Dux installer runs headless with
`--compositor niri --term kitty --dux-greeter --dux-search -y`. This installs
Dux Shell with Niri and Kitty, requests the optional Dux Greeter and Dux Search
components, and configures Dux Greeter with greetd for Niri. Dux Greeter
changes the system login-screen setup; review the installer output, and if it
reports a greeter setup warning, run `dms-greeter install` before rebooting.
Dux Search's user indexing service is set up by the official installer where
supported. Other optional Dux components (calendar and files) are not enabled.

After Dux/Niri finishes installing, setup imports and activates any `.tar.gz`
Dux/DMS profile archives found in `dux/` using
`scripts/install-dux-profile.sh`, syncs the selected profile to the login
screen with `dms-greeter sync --yes`, then copies the repo's Niri config into
`~/.config/niri` (backing up Dux's defaults first when needed). The profile
name is read from each archive's `profile.json`, so neither the archive
filename nor the profile name is hardcoded.

Already-imported profile names are skipped to avoid duplicates, then the
profile is activated. If DMS is already running with profile support ready,
activation uses `dms ipc call config-profile apply`; otherwise the helper writes
the profile into DMS's `settings.json`/`session.json` (stopping and restarting
`dms.service` if it was running) so it is active on the next login. The active
profile drives DMS's generated files under `~/.config/niri/dms/` on startup.
Use `--skip-profile` (or `--no-profile`) to skip profiles. Use `--skip-dux`
with full setup if you do not want to install Dux, Greeter, and Search. If Dux
installation fails, profile import/activation, Greeter sync, and Niri config
copying are skipped and the command exits non-zero. A Greeter sync failure is
reported in the setup summary and also returns a non-zero status.

Run the helper directly with:

```bash
./scripts/install-dux-profile.sh
./scripts/install-dux-profile.sh --dry-run
./scripts/install-dux-profile.sh --force
```

`--force` imports even when a profile with the same name already exists.
`--no-activate` imports/keeps the profile without making it active. Explicit
archive paths can also be passed as arguments.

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

## License

MIT — see [LICENSE](LICENSE).

## Credits

This setup builds on the work of these open-source projects. Thanks to their
maintainers and contributors:

### Desktop and shell

- [Dux Shell / DMS](https://github.com/duxlabs-dev/dux-shell) — desktop shell,
  DMS CLI, config profiles, and dynamic theming, installed via the
  [official Dux installer](https://install.duxlabs.dev)
- [Dux Greeter](https://github.com/duxlabs-dev/dux-greeter) — greetd login
  screen, installed and configured by this setup's Dux installer flags
- [Dux Search](https://github.com/duxlabs-dev/dux-search) — file search and
  user indexing service, installed by this setup's Dux installer flags
- [Niri](https://github.com/YaLTeR/niri) — scrollable-tiling Wayland compositor
- [Kitty](https://github.com/kovidgoyal/kitty) — GPU-based terminal emulator
- [Quickshell](https://quickshell.org/) — shell framework used by Dux Shell
- [Matugen](https://github.com/InioX/matugen) — wallpaper-based Material You
  color generation used by Dux for dynamic themes
- [KDL](https://kdl.dev/) — configuration language used by Niri

### Terminal, prompt, and dotfile management

- [bash](https://www.gnu.org/software/bash/) — setup scripts and `.bashrc`
- [fish shell](https://github.com/fish-shell/fish-shell) — interactive shell and
  configs
- [Fastfetch](https://github.com/fastfetch-cli/fastfetch) — system information
  and shell greeting
- [GNU Stow](https://www.gnu.org/software/stow/) — symlink management for
  dotfiles
- [Git](https://git-scm.com/) — dotfiles repository management
- [GitHub CLI](https://cli.github.com/) — Git credential helper used by the
  `.gitconfig`
- [curl](https://curl.se/) — installer downloads
- [Info-ZIP UnZip](https://infozip.sourceforge.net/UnZip.html) — archive
  extraction for mpv-conf
- [Python](https://www.python.org/) — helper scripts for Dux profile archive
  metadata and settings/session merging
- [fontconfig](https://gitlab.freedesktop.org/fontconfig/fontconfig) — font
  cache and font management
- [Mochiy Pop One](https://github.com/fontdasu/Mochiypop) — bundled Japanese
  font by The MochiyPop Project Authors, licensed under the SIL Open Font
  License 1.1 (also available on
  [Google Fonts](https://fonts.google.com/specimen/Mochiy+Pop+One))
- [systemd](https://systemd.io/) — manages the DMS user service and session

### Media, Android, and audio

- [mpv](https://mpv.io/) — media player
- [mpv-conf](https://github.com/tm0090/mpv-conf) — mpv configuration and
  installer
- [yt-dlp](https://github.com/yt-dlp/yt-dlp) — video and audio downloader
- [FFmpeg](https://ffmpeg.org/) — media codecs and tools
- [scrcpy](https://github.com/Genymobile/scrcpy) — Android screen mirroring and
  control
- [Android SDK Platform Tools (adb)](https://developer.android.com/tools/releases/platform-tools)
  — Android device communication
- [Waydroid](https://github.com/waydroid/waydroid) — Android container used by
  the fish helper functions
- [PulseAudio](https://gitlab.freedesktop.org/pulseaudio/pulseaudio) — `pactl`
  audio control
