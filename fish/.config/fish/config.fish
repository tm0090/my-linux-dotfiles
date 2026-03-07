alias 1080='yt-dlp -f "bestvideo[height=1080]+bestaudio/best[height=1080]" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias 720='yt-dlp -f "bestvideo[height=720]+bestaudio/best[height=720]" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias 480='yt-dlp -f "bestvideo[height=480]+bestaudio/best[height=480]" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias yt='yt-dlp -f "bv*+ba/b" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'

alias mp3='yt-dlp -f bestaudio --extract-audio --audio-format mp3 -o "~/Downloads/yt-dlp-videos/audio/%(title)s.%(ext)s"'
alias novideo="scrcpy --no-video --no-control"
alias study='/home/tamim/Documents/study_shortcut.sh'
alias sysupgrade='sudo dnf update -y && sudo dnf upgrade -y'


# ------------------------------------------------------------------------------------- #

function rand_rgb
    # Generates a single random hex code (e.g., #A34CFF)
    printf "#%02x%02x%02x" (random 0 255) (random 0 255) (random 0 255)
end

cd ~

# 1. Generate ONE random hex color
set random_hex_color (rand_rgb)

# 2. Run fastfetch, applying the single random color to the logo's only color slot ($1)
fastfetch --logo-color-1 $random_hex_color

# ------------------------------------------------------------------------------------- #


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
 
 # IBus Configuration

set -gx XMODIFIERS @im=ibus
