# dotfiles

## Prerequisites

Install sudo, git & openssh

### Arch Linux

```bash
pacman -Sy --noconfirm sudo git openssh
```

### Ubuntu

```bash
sudo apt-get install -y git openssh-client
```

### SSH access to GitHub

The repo is cloned over SSH, so set up a key first:

```bash
ssh-keygen -t ed25519 -C "$(whoami)@$(hostname)"
cat ~/.ssh/id_ed25519.pub   # add at https://github.com/settings/keys
ssh -T git@github.com       # should greet you by username
```

## Install

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/richardoberkofler/dotfiles/main/install.sh)"
```

Works on Arch Linux and Ubuntu, natively or under WSL. The installer stops early if `ssh -T git@github.com` doesn't authenticate.
