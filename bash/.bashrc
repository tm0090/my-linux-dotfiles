# .bashrc

# Source global definitions
if [ -f /etc/bashrc ]; then
    . /etc/bashrc
fi

# User specific environment
if ! [[ "$PATH" =~ "$HOME/.local/bin:$HOME/bin:" ]]; then
    PATH="$HOME/.local/bin:$HOME/bin:$PATH"
fi
export PATH

# Uncomment the following line if you don't like systemctl's auto-paging feature:
# export SYSTEMD_PAGER=

# User specific aliases and functions
if [ -d ~/.bashrc.d ]; then
    for rc in ~/.bashrc.d/*; do
        if [ -f "$rc" ]; then
            . "$rc"
        fi
    done
fi
unset rc

alias 1080='yt-dlp -f "bestvideo[height=1080]+bestaudio/best[height=1080]" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias 720='yt-dlp -f "bestvideo[height=720]+bestaudio/best[height=720]" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias 480='yt-dlp -f "bestvideo[height=480]+bestaudio/best[height=480]" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'
alias yt='yt-dlp -f "bv*+ba/b" -o "~/Downloads/yt-dlp-videos/%(title)s.%(ext)s"'

alias mp3='yt-dlp -f bestaudio --extract-audio --audio-format mp3 -o "~/Downloads/yt-dlp-videos/audio/%(title)s.%(ext)s"'

# Reset the directory to the home directory on startup
cd ~
COLOR="$(shuf -n1 -e red green blue yellow magenta cyan white)"; fastfetch --logo-color-1 "$COLOR" --logo-color-2 "$COLOR" --logo-color-3 "$COLOR" --logo-color-4 "$COLOR" --logo-color-5 "$COLOR" --logo-color-6 "$COLOR" --logo-color-7 "$COLOR" --logo-color-8 "$COLOR" --logo-color-9 "$COLOR"

# Auto git add, commit, and push for dotfiles
dotpush() {
    # Check if a message is provided
    if [ -z "$1" ]; then
        echo "Please provide a commit message."
        return 1
    fi

    # Navigate to your dotfiles repo
    cd ~/dotfiles || return 1

    # Stage all changes
    git add .

    # Commit with your message
    git commit -m "$1"

    # Push to remote
    git push

    echo "Dotfiles updated and pushed successfully!"
}

# Added by LM Studio CLI (lms)
export PATH="$PATH:/home/tamim/.lmstudio/bin"
# End of LM Studio CLI section

. "$HOME/.local/bin/env"
