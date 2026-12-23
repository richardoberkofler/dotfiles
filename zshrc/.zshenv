# Ubuntu's /etc/zsh/zshrc would run compinit before ~/.zshrc does. Each run then finds the
# other's completion dump outdated and rebuilds it, on every shell start.
skip_global_compinit=1
