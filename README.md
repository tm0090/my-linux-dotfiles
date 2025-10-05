# Dotfiles Setup Guide

This guide will help you set up all your dotfiles on a fresh system using Git, GitHub, and GNU Stow.

---

## 1. Install required tools

On **Arch Linux**:
sudo pacman -S git stow

On **Debian/Ubuntu**:
sudo apt update
sudo apt install git stow

---

## 2. Configure Git (if not already configured)

git config --global user.name "Your Name"
git config --global user.email "your.email@example.com"

Optional (for convenience):
git config --global init.defaultBranch main

---

## 3. Clone your dotfiles repository

cd ~
git clone https://github.com/tm0090/my-linux-dotfiles.git
cd dotfiles

*Replace `yourusername` with your GitHub username.*

---

## 4. Organize dotfiles with Stow

Inside your dotfiles repo, structure each config folder like this:

dotfiles/
├── bash/
│   └── .bashrc
├── vim/
│   └── .vimrc
├── nvim/
│   └── .config/nvim/init.vim
└── ... (other configs)

---

## 5. Deploy dotfiles using Stow

For each package (folder) you want to activate:

cd ~/dotfiles
stow bash     # links ~/.bashrc
stow vim      # links ~/.vimrc
stow nvim     # links ~/.config/nvim/init.vim

*This creates symlinks in your home directory pointing to the repo.*

---

## 6. Updating and syncing dotfiles

After making changes:

cd ~/dotfiles
git add .
git commit -m "Update configs"
git push origin main

On a new machine, just clone again and stow the packages.

---

## 7. Notes

- Always stow in your home directory (`~`) unless using `-t` for a custom target.
- To remove symlinks without deleting files in the repo:
stow -D bash
