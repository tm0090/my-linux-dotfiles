markdown
# 🛸 Fedora Dotfiles Setup Guide

This repository contains my optimized configuration for a fast, modern terminal experience on **Fedora**. I use **GNU Stow** to manage symlinks, keeping my home directory clean and my configs version-controlled.

---

## 1. Install Required Tools
On Fedora, use `dnf` to grab the essentials:

```bash
sudo dnf install git stow fish fastfetch

```

## 2. Configure Git

If this is a fresh install, set your identity:

```bash
git config --global user.name "tm0090"
git config --global user.email "your.email@example.com"
git config --global init.defaultBranch main

```

## 3. Clone the Repository

```bash
cd ~
git clone [https://github.com/tm0090/my-linux-dotfiles.git](https://github.com/tm0090/my-linux-dotfiles.git)
cd my-linux-dotfiles

```

## 4. Organization Structure

To ensure Stow maps files correctly to `~/.config/`, the folder structure is organized like this:

```text
my-linux-dotfiles/
├── fish/
│   └── .config/
│       └── fish/
│           └── config.fish
└── fastfetch/
    └── .config/
        └── fastfetch/
            └── config.jsonc

```

## 5. Deploy with Stow

From inside the `my-linux-dotfiles` directory, run the following commands. The `-t ~` flag ensures stow targets your home directory correctly:

```bash
# Stow the configurations
stow -t ~ fish
stow -t ~ fastfetch

```

> [!TIP]
> Use `chsh -s /usr/bin/fish` to set Fish as your default interactive shell after stowing. You may need to log out and back in.

## 6. Maintenance Workflow

When you tweak your Fish aliases or Fastfetch layout, push your changes back to GitHub:

```bash
cd ~/my-linux-dotfiles
git add .
git commit -m "Update terminal aesthetics"
git push origin main

```

## 7. Troubleshooting

* **Conflicts:** If Stow complains about existing files, back them up or delete them first:
`mv ~/.config/fish/config.fish ~/.config/fish/config.fish.bak`
* **Removal:** To safely remove the symlinks:
`stow -D -t ~ fish`

 
