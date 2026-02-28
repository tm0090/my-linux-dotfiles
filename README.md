# 🛸 Fedora Dotfiles Setup Guide

 

## 1. Install Required Packages
```bash
sudo dnf install -y git stow fish fastfetch util-linux-user
```

## 2. Initial Git Configuration (run once)
```bash
git config --global user.name  "tm0090"
git config --global user.email "your.email@example.com"
git config --global init.defaultBranch main
git config --global core.editor "nano"    # change to vim/micro/helix if preferred
```

## 3. Clone the Repository
```bash
cd ~
git clone https://github.com/tm0090/my-linux-dotfiles.git
cd my-linux-dotfiles
```

## 4. Expected Folder Structure
```
my-linux-dotfiles/
├── fish/
│   └── .config/
│       └── fish/
│           ├── config.fish
│           ├── conf.d/       (optional)
│           └── functions/    (optional)
├── fastfetch/
│   └── .config/
│       └── fastfetch/
│           └── config.jsonc
└── README.md
```

## 5. Deploy with Stow
Run these from inside the `my-linux-dotfiles` directory:

```bash
# Deploy individual packages
stow fish
stow fastfetch

# OR deploy everything (recommended)
stow --no-folding */

# Set Fish as default shell
chsh -s "$(which fish)"
```

Log out and back in (or open new terminal) for the shell change to take effect.

## 6. Everyday Maintenance
```bash
cd ~/my-linux-dotfiles

# ... edit files ...

git add .
git commit -m "fish: added new aliases + prompt tweak"
git push origin main
```

## 7. Troubleshooting

**Conflict because file already exists?**
```bash
# Example: backup & remove blocking file
mv ~/.config/fish/config.fish ~/.config/fish/config.fish.bak 2>/dev/null || true
stow fish
```

**Undo / remove symlinks (files stay safe)**
```bash
stow -D fish
stow -D fastfetch
# or everything
stow -D */
```

**Re-apply after fixing conflicts**
```bash
stow -R --no-folding fish fastfetch
```

Done.  
