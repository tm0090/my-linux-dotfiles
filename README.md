🛸 Fedora Dotfiles Setup GuideThis repository contains my optimized configuration for a fast, modern terminal experience on Fedora. I use GNU Stow to manage symlinks, keeping my home directory clean and my configs version-controlled.1. Install Required ToolsOn Fedora, use dnf to grab the essentials:sudo dnf install git stow fish fastfetch
2. Configure GitIf this is a fresh install, set your identity:git config --global user.name "tm0090"
git config --global user.email "your.email@example.com"
git config --global init.defaultBranch main
3. Clone the Repositorycd ~
git clone [https://github.com/tm0090/my-linux-dotfiles.git](https://github.com/tm0090/my-linux-dotfiles.git)
cd my-linux-dotfiles
4. Organization StructureTo ensure Stow maps files correctly to ~/.config/, the folder structure is organized like this:my-linux-dotfiles/
├── fish/
│   └── .config/
│       └── fish/
│           └── config.fish
└── fastfetch/
    └── .config/
        └── fastfetch/
            └── config.jsonc
5. Deploy with StowDeploy the configurations by "stowing" the packages. From inside the my-linux-dotfiles directory, run:stow fish       # Links ~/.config/fish
stow fastfetch  # Links ~/.config/fastfetch
[!TIP]Use chsh -s /usr/bin/fish to set Fish as your default interactive shell after stowing.6. Maintenance WorkflowWhen you tweak your Fish aliases or Fastfetch layout:cd ~/my-linux-dotfiles
git add .
git commit -m "Update terminal aesthetics"
git push origin main
7. TroubleshootingConflicts: If Stow complains about existing files, back them up first:mv ~/.config/fish/config.fish ~/.config/fish/config.fish.bakRemoval: To safely remove the symlinks without deleting your actual config files:stow -D fish
