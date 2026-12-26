
# My Custom fish shell configuration # By Tam # Created - 16/12/2025


# ------------------------------------------------------------------------------------- #

# {yt-dlp alias for quick video/audio downloads and others}

alias 1080='yt-dlp -f "bestvideo[height=1080]+bestaudio/best[height=1080]" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias 720='yt-dlp -f "bestvideo[height=720]+bestaudio/best[height=720]" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias 480='yt-dlp -f "bestvideo[height=480]+bestaudio/best[height=480]" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias yt='yt-dlp -f "bv*+ba/b" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias mp3='yt-dlp -f bestaudio --extract-audio --audio-format mp3 -o "~/Downloads/yt-dlp-videos/audio/%(title)s.%(ext)s"'
alias novideo="scrcpy --no-video --no-control"
alias study='$HOME/Documents/study_shortcut.sh'
alias bangla='ibus start'
alias downloader-ftp='python3 $HOME/Documents/Projects/downloaderv3.py'
alias movieload='python3 $HOME/Documents/Projects/H5ai_managerv2_bytm.py'
alias renamer='python3 $HOME/Documents/Projects/smart-renamer.py'

# ------------------------------------------------------------------------------------- #

# alias gamerecord='scrcpy --video-codec=h264 --video-codec-options=color-format=1,color-matrix=1 --max-size=1920 --video-bit-rate=20M --max-fps=90 --record=output.mp4'

 alias gamerecord='scrcpy --video-codec=h264 --video-encoder=c2.qti.avc.encoder --video-codec-options=bitrate-mode=2,color-standard=1 --max-size=1920 --video-bit-rate=40M --max-fps=60 --no-playback --stay-awake --record=$HOME/Downloads/test_40m.mkv'



# ------------------------------------------------------------------------------------- #

# {Alias for safe system updates}

alias fastup='sudo dnf upgrade --refresh'
alias fullup='sudo dnf upgrade --refresh  ; flatpak update -y ; flatpak uninstall --unused -y'



#  sudo dnf offline-upgrade download --refresh && sudo dnf offline-upgrade reboot

# ------------------------------------------------------------------------------------- #



# ------------------------------------------------------------------------------------- #

# {Fastfetch random name/logo color as the fish greeting}
# Override fish_greeting so fish's default welcome text is not shown.

function rand_rgb
    # Generates a single random hex code (e.g., #A34CFF)
    printf "#%02x%02x%02x" (random 0 255) (random 0 255) (random 0 255)
end

function fish_greeting
    # 1. Generate ONE random hex color
    set -l random_hex_color (rand_rgb)

    # 2. Run fastfetch, applying the single random color to the logo's only color slot ($1)
    fastfetch --logo-color-1 $random_hex_color
end

# Detect the distribution once; CachyOS's Pure prompt already shows durations.
set -g __dotfiles_os_id ""
if test -r /etc/os-release
    set -g __dotfiles_os_id (string match --regex --groups-only '^ID="?([^\"]+)"?$' (cat /etc/os-release))
end

# Show long command durations in Fish's right prompt outside CachyOS/Pure.
function fish_right_prompt
    if test "$__dotfiles_os_id" = cachyos
        return
    end

    if functions -q _pure_prompt_command_duration
        return
    end

    set -l duration_threshold_ms 5000
    if not set -q CMD_DURATION; or test "$CMD_DURATION" -lt "$duration_threshold_ms"
        return
    end

    set -l total_seconds (math --scale=0 "$CMD_DURATION / 1000")
    set -l days (math --scale=0 "$total_seconds / 86400")
    set -l hours (math --scale=0 "$total_seconds / 3600 % 24")
    set -l minutes (math --scale=0 "$total_seconds / 60 % 60")
    set -l seconds (math --scale=0 "$total_seconds % 60")
    set -l duration_parts

    test "$days" -gt 0; and set -a duration_parts "$days"d
    test "$hours" -gt 0; and set -a duration_parts "$hours"h
    test "$minutes" -gt 0; and set -a duration_parts "$minutes"m
    test "$seconds" -gt 0; and set -a duration_parts "$seconds"s

    set_color yellow
    printf '%s' (string join ' ' $duration_parts)
    set_color normal
end

if status is-interactive
    cd ~
end

# ------------------------------------------------------------------------------------- #



# ------------------------------------------------------------------------------------- #

# -{Git_hub backup script}-

 function dotpush --description 'Automates git add, commit, and push for dotfiles.'
    # 1. Argument Check (A more concise way)
    if not count $argv > 0
        echo "Usage: dotpush <commit-message>"
        return 1
    end

    # 2. Navigate and Handle Errors Concisely
    # The 'and' chain ensures 'git add' only runs if 'cd' succeeds.
    cd ~/dotfiles
    or begin
        echo "Error: Directory ~/dotfiles not found."
        return 1
    end

    # 3. Git Operations
    git add .
    git commit -m "$argv[1]"
    git push

    echo "Dotfiles updated and pushed successfully!"
end

# ------------------------------------------------------------------------------------- #
 
 


