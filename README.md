Run the one-shot setup script:

```bash
curl -fsSL https://raw.githubusercontent.com/tm0090/my-linux-dotfiles/refs/heads/main/setup-new-pc.sh | bash
```

Revert options and menu choices 4–6 only touch dotfiles/config. They do **not**
revert mpv/mpv-conf; delete `~/.config/mpv` manually if you want to reset mpv.
