# Provisioning secrets and SSH keys across machines (incl. WSL + 1Password)

Research for the ticket "How do others provision secrets and SSH keys across machines, including WSL with 1Password?" on the dotfiles improvement map. It feeds the decisions "How are secrets and SSH keys provisioned on a new machine?", "How should git identities, signing and aliases be set up?" and "How do machines differ: machine-local config and a configs-only install without sudo?".

Machines in scope: a WSL work laptop (1Password for Windows), Arch, Ubuntu, and SSH hosts without sudo. Constraint: the repo is public and holds no secrets and no personal or work identifiers.

Sources are numbered and listed at the end. Claims marked **(inferred)** are my reading of the sources, not something a source states. Claims marked **(unverified)** come from user reports and need a test on the real machine.

## Short answer

- **Keys live in 1Password, not on disk**, wherever the desktop app runs (WSL via Windows, Arch, Ubuntu). The agent signs and authenticates; private keys never reach the machine [1][6]. Keys are split **per identity (forge/account)**, not per machine: 1Password's own multi-identity example is one key for personal git and one for work git [3]. Per-machine keys mainly exist so a lost machine can be revoked on its own; with an agent-held key that job moves to 1Password itself **(inferred)**.
- **SSH hosts without sudo get no keys at all**: they borrow the laptop's agent through agent forwarding, scoped to those hosts only [2]. An on-disk key generated on the host is the fallback where forwarding is refused.
- **WSL has two workable shapes.** (a) The official one: hand every SSH call to Windows `ssh.exe` and sign with `op-ssh-sign-wsl.exe` [1]. It works, but git, scripts and signature verification each need their own setting, and the shell alias reaches none of them. (b) A community relay (`wsl2-ssh-agent`, `npiperelay`+`socat`) exposes the Windows agent as a Unix socket in WSL. Then WSL behaves like native Linux: Linux `ssh`, `ssh-keygen` and git config all work unchanged [11] **(inferred; unsupported by 1Password)**.
- **Bootstrap**: the repo is public, so it can be **cloned over HTTPS without any credential**. Keys then become a post-install step instead of a prerequisite. That needs the global `url.<ssh>.insteadOf https://github.com/` changed to `pushInsteadOf`, so fetches stay anonymous HTTPS and only pushes need a key [12].
- **Machine-local, never committed**: the signer path (it contains the Windows username), the work email, the work signing key and `allowed_signers` entries with work emails, and SSH host aliases. Git already reads `~/.gitconfig` *after* `~/.config/git/config`, so `~/.gitconfig` is a ready-made machine-local layer [13]. 1Password's "Edit Automatically" writes there too [3].
- **Other secrets** (tokens, API keys): `op run` / `op inject` with committed `op://` references are the 1Password-native pattern [7][8]. chezmoi wraps the same `op` calls in templates and can point at `op.exe` [9][10]. direnv has no secret integration of its own [16].

## Where this repo stands today

Read from the repo on `main`:

1. `git/.config/git/config` sets `gpg.format = ssh`, `commit.gpgsign = true` and `tag.gpgsign = true`, but no `user.signingkey` and no `gpg.ssh.program`. Signing therefore only works on machines that add those outside the committed file. The map notes an uncommitted per-host split for this.
2. `zshrc/.zshrc` aliases `ssh`, `ssh-add` and `op` to their `.exe` versions under WSL. **Aliases only apply in interactive zsh**: git does not see them (it runs `ssh` unless `core.sshCommand` / `GIT_SSH_COMMAND` say otherwise [14]), and neither do bash scripts or tools that run `op` themselves. 1Password's WSL guide sets `core.sshCommand ssh.exe` for exactly this reason [1].
3. `install.sh` runs under bash and checks `ssh -o BatchMode=yes -T git@github.com` before cloning. On a WSL machine whose only key is in 1Password for Windows, that is the Linux `ssh` with no agent, so **the check fails even though `ssh.exe -T git@github.com` would succeed** **(inferred)**.
4. `install.sh` is fetched with `curl` from `raw.githubusercontent.com` over HTTPS, but then insists on an SSH clone. The global `url."git@github.com:".insteadOf = https://github.com/` would also turn any later HTTPS clone into SSH. CI already works around this with `GIT_CONFIG_GLOBAL=/dev/null` in `.github/ci/check-install.sh`.
5. README step 2 generates an unprotected, per-machine on-disk key (`ssh-keygen -t ed25519`) and uploads it by hand.

## Patterns compared

### Where private keys live

| Pattern | How it works | Good for | Costs |
|---|---|---|---|
| On-disk key per machine | `ssh-keygen` on each machine, upload each public key | headless hosts, no password manager | N keys to upload and rotate; a key is only as safe as its disk and passphrase |
| Password-manager agent (1Password) | Agent serves keys from the vault; clients ask for each use [6] | desktops with the app (Windows/WSL, Arch, Ubuntu) | needs the GUI app unlocked. Linux build must not be Flatpak/Snap [5]. Windows agent takes over the system pipe, so the built-in OpenSSH agent service has to be disabled [5] |
| Agent forwarding | `ssh -A` / `ForwardAgent yes` exposes the local agent on the remote host [2] | SSH hosts without sudo or app | any process of your user on the remote can use an *authorised* key during the session; scope to trusted hosts, never `Host *` [2]. Server must allow it (`AllowAgentForwarding`) [2] |
| Encrypted key in the dotfiles repo | chezmoi + age: an age key, passphrase-encrypted, committed; `chezmoi init` asks for the passphrase once [15] | people without a password manager | the private key file ends up on disk on every machine |

**Authorisation model (1Password):** by default, approving a request authorises that application (and its subprocesses) to use that key until 1Password locks. It can be tightened to per terminal session or per request [6]. Under WSL, every new WSL session or tab asks again [1]. A forwarded agent prompts on the local machine [2].

**Six-key limit:** OpenSSH servers stop after about six offered keys ("Too many authentication failures"). The fix is pinning a public key per host with `IdentityFile <key>.pub` + `IdentitiesOnly yes`; the private key stays in 1Password [3]. On Windows the 1Password agent "will authenticate for all hosts" [3], so any pinning goes in the Windows `%USERPROFILE%\.ssh\config` [1].

### Per host vs. per forge

- 1Password's multi-account recipe is one key per identity, with host aliases (`personalgit`, `workgit`), each pinned via `IdentityFile …pub` + `IdentitiesOnly yes` [3].
- An alternative to host aliases is the repo's existing approach: per-forge `includeIf "hasconfig:remote.*.url:…"` [12]. Included files may not themselves define remote URLs [12].
- GitHub: one key can do authentication and signing, but **must be uploaded twice**, once per type (`gh ssh-key add KEY --type signing`) [17]. GitLab: one upload with usage type "Authentication & Signing" [18].
- Revoking vs. deleting differs on GitLab: revoking a signing key marks past commits **Unverified**; deleting it does not [18]. GitHub keeps a verification record per commit that persists through key rotation or revocation [19].
- Verified badge needs the committer email to match a verified account email [3][18].

**(inferred)** For this repo, that suggests two keys in 1Password (personal GitHub, work GitLab), each used for both auth and signing. Per-machine keys are only for machines that can't reach the agent.

### Commit signing and `allowed_signers`

- `user.signingkey` takes a path to a private key, a path to a **public** key when the private key is in an agent, or a literal `key::ssh-ed25519 …` [20]. With a literal key, git calls the signer with `-U` (key held in the agent) [21].
- `gpg.ssh.program` defaults to `ssh-keygen` [22]. 1Password can set it to its own signer, "so you don't have to set `SSH_AUTH_SOCK`". The setting is optional [3]. **(inferred)** On native Linux with `SSH_AUTH_SOCK` / `IdentityAgent` pointing at `~/.1password/agent.sock` [5], plain `ssh-keygen` signs through the agent, so the shared config can leave `gpg.ssh.program` unset.
- **git uses the same `gpg.ssh.program` for verification** (`-Y find-principals`, `-Y verify`, `-Y check-novalidate`) [21]. If that program is 1Password's signer, local verification depends on the signer supporting those modes. Users report that it doesn't (see WSL section).
- `gpg.ssh.allowedSignersFile`: lines of `principal(s) public-key`. It can live outside the repo ("every developer maintains their own trust store"), and supports `valid-after`/`valid-before` (OpenSSH ≥ 8.8) [22]. 1Password says it can be shared or committed like `CODEOWNERS` [3]. Here it would contain the work email, so it is machine-local, or it is generated at install time **(inferred)**.
- `gpg.ssh.defaultKeyCommand` (e.g. `ssh-add -L`) is used when `user.signingkey` is unset, and picks the first key [22]. With two identities in the agent that is fragile **(inferred)**.

### How dotfile managers handle other secrets

| Approach | Mechanism | Notes |
|---|---|---|
| `op run` | env vars whose values are `op://vault/item/field` refs, or `--env-file`; resolved only for the subprocess [7] | output masked by default (`--no-masking` exists); other same-user processes can read a process's env [7] |
| `op inject` | template with `op://` refs → resolved file (`-i tpl -o out`) [8] | commit the template, never the output; delete the output when done; `--strict` for automation [8] |
| chezmoi + 1Password | template functions `onepasswordRead "op://…"`, `onepassword`, `onepasswordDocument`, `onepasswordDetailsFields` [9]; modes account / connect / service [9] | `onepassword.command` (default `op`) can be set to `op.exe` under WSL [10]; interactive sign-in prompt by default [9]. The chezmoi author's own dotfiles keep personal secrets in 1Password and `eval $(op signin)` before applying [23] |
| chezmoi + age | encrypted files in the source repo; passphrase-protected age key bootstraps [15] | puts decrypted files on disk |
| direnv | no built-in secret store [16]; `.envrc` can call `op read` / `op run` itself **(inferred)** | `source_env`/`source_up` files bypass the allow check [16] |
| Untracked local files | `*.local` overrides read by the tracked config (thoughtbot: `~/dotfiles-local/gitconfig.local`, `zshrc.local`) [24] | the simplest way to keep identifiers out of a public repo |

Under WSL the CLI has to be **Windows `op.exe`**: desktop-app integration (biometric unlock) authenticates to the Windows app and "isn't available to a CLI binary installed inside the Linux side of WSL" [4]. The repo's `op` alias covers interactive use only. Scripts and chezmoi need `op.exe` on `PATH` or `onepassword.command = "op.exe"` [10] **(inferred)**.

## WSL + 1Password: what works and what breaks

The official integration forwards *the whole SSH request* to Windows `ssh.exe`, not the agent socket. SSH host config therefore lives on Windows in `%USERPROFILE%\.ssh\config`, not in WSL [1].

| Task | Official route (`ssh.exe`) | Notes |
|---|---|---|
| Interactive `ssh` / `ssh-add -l` | works via `alias ssh=ssh.exe` [1] | needs WSL interop enabled; fallback path `/mnt/c/Windows/System32/OpenSSH/ssh-add.exe` [1] |
| git fetch/push over SSH | needs `core.sshCommand = ssh.exe` [1]; the alias does not apply [14] | `GIT_SSH_COMMAND` overrides `core.sshCommand` [14] |
| bash scripts (e.g. `install.sh`) | **breaks**: plain `ssh` is Linux ssh with no agent **(inferred)** | call `ssh.exe` when `$WSL_DISTRO_NAME` is set, or avoid SSH during bootstrap |
| Commit signing | works with `gpg.ssh.program = /mnt/c/Users/<WindowsUser>/AppData/Local/Microsoft/WindowsApps/op-ssh-sign-wsl.exe` (1Password ≥ 8.11.18). Older path `…/AppData/Local/1Password/app/8/op-ssh-sign-wsl` gives "cannot run" after upgrading [1] | needs Git ≥ 2.34, x64 Windows 10+, **no Arm** [1]. Path contains the Windows username, so machine-local |
| Local verification (`git log --show-signature`) | **likely breaks**: git runs `gpg.ssh.program` for verify too [21]; users report verification breaking with the 1Password signer; in a relay setup, removing the `program` line made both signing and verification work [25] **(unverified)** | workaround: one-off `git -c gpg.ssh.program=ssh-keygen log --show-signature` **(inferred)** |
| `op` CLI | use Windows `op.exe` [4] | alias already in `.zshrc`; scripts need PATH |
| Agent forwarding to SSH hosts | `ssh.exe -A` is reported to forward the 1Password agent [26] **(unverified)**; 1Password's forwarding guide only lists Mac/Linux and mentions the WSL integration [2] | `ForwardAgent` entries would go in the *Windows* ssh config [1]; test with `ssh-add -l` on the remote [2] |
| Signing on the SSH host | `~/.gitconfig` is not forwarded; set `gpg.format ssh`, `user.signingkey`, `commit.gpgsign` on the remote [2]. With a forwarded agent and default `ssh-keygen`, a literal `key::` signing key works (`-U`) [21] **(inferred)** | the WSL signer path must not leak into the shared config, or the SSH host gets a path that doesn't exist **(inferred)** |

**Relay alternative.** `wsl2-ssh-agent` creates `~/.ssh/wsl2-ssh-agent.sock` in WSL and forwards through `PowerShell.exe` to the Windows agent pipe. Install is a user-level binary download (AUR package on Arch), enabled with `eval $(wsl2-ssh-agent)` [11]. 1Password listens on that same pipe [5], so it should serve 1Password keys **(inferred; the tool doesn't mention 1Password)**. Then:

- Linux `ssh`, git, `ssh-keygen` signing and verification, and Linux-side `ForwardAgent` all use one `SSH_AUTH_SOCK`.
- No `.exe` aliases or `core.sshCommand`, and the SSH config stays in the repo / Linux home.
- WSL becomes the same as native Linux with `SSH_AUTH_SOCK=~/.1password/agent.sock` [5] **(inferred)**.

Costs: a third-party bridge that 1Password doesn't support, needs the Windows agent pipe and PowerShell reachable, and has old-agent protocol quirks [11]. `npiperelay`+`socat` is the older variant of the same idea [25].

## SSH hosts without sudo

- Preferred: agent forwarding scoped to those hosts, e.g. `Host <pattern>` + `ForwardAgent yes`, never `Host *` [2]. No key ever lands on the host. Under the official WSL route this entry lives in the Windows ssh config [1].
- Git signing on the host: set the signing config on the host (it isn't forwarded) [2]. Leave `gpg.ssh.program` at `ssh-keygen` and use a literal or `.pub` signing key [20][21] **(inferred)**.
- Pulling the dotfiles: anonymous HTTPS clone of the public repo needs no key at all (see bootstrap).
- If forwarding is refused (`AllowAgentForwarding no` [2]): generate a host-local key with a passphrase and register it as an authentication key only **(inferred)**.

## The bootstrap problem

Getting keys onto a fresh machine before the dotfiles are cloned over SSH:

| Option | How | Fits |
|---|---|---|
| **A. HTTPS first, SSH for push** | `git clone https://github.com/<owner>/dotfiles` (public, no auth); in the git config replace `url."git@github.com:".insteadOf` with `pushInsteadOf`, so fetch stays HTTPS and pushes go over SSH [12] | every machine incl. no-sudo hosts and CI (which could drop its `GIT_CONFIG_GLOBAL=/dev/null` workaround **(inferred)**); keys become a post-install step |
| B. Password manager first | WSL: 1Password for Windows already present; use `ssh.exe` (or the relay) before cloning [1]. Arch/Ubuntu desktop: install the 1Password app (not Flatpak/Snap), enable the agent, point `SSH_AUTH_SOCK`/`IdentityAgent` at `~/.1password/agent.sock` [5] | desktops only; `install.sh`'s SSH check would need to know about `ssh.exe` on WSL |
| C. `gh auth login` | browser/device flow; with `--git-protocol ssh` it finds or generates a key and uploads it [27]; token in the system keyring, plain-text fallback [27] | machines where an on-disk key is acceptable; doesn't use 1Password |
| D. Encrypted secrets in the repo (chezmoi + age) | passphrase once at `chezmoi init` [15] | only if switching to chezmoi; private keys end up on disk |
| E. Today's README | `ssh-keygen` per machine, upload by hand | works anywhere; on-disk keys, manual upload, fails the WSL check if keys are only in 1Password |

**(inferred)** A removes the chicken-and-egg problem without picking a key strategy. Each machine type then gets its keys afterwards: 1Password agent on desktops, forwarding on SSH hosts. `install.sh` only needs SSH when pushing.

## What stays out of the public repo

Per the map's constraint, and the sources above:

- Signer path with the Windows username [1]
- Work email and work signing key, plus `allowed_signers` lines with work emails [22]
- SSH host aliases and hostnames (Windows `%USERPROFILE%\.ssh\config` under the official WSL route [1], else `~/.ssh/config.d/*` or similar **(inferred)**)
- Tokens: stay in `gh`/`glab` stores or 1Password, referenced as `op://…` if a file needs them [7][8]

Safe to commit **(inferred)**: `gpg.format = ssh`, `commit.gpgsign`, the personal GitHub noreply identity (already committed), an `include`/`includeIf` of a machine-local file, and `op://` references (they name vault items, not secrets [8]). Vault and item names can themselves be identifying, so keep them generic.

Layering mechanics: git reads `$XDG_CONFIG_HOME/git/config` and then `~/.gitconfig`, last value wins [13]. A machine-local `~/.gitconfig` therefore overrides the stowed config without any include. An explicit `[include]` of e.g. `~/.config/git/local` is the alternative, and keeps the order explicit **(inferred)**.

## Open questions to test on the real machines

1. Does `ssh.exe -A <host>` from WSL forward the 1Password agent (`ssh-add -l` on the host)? [26] is a user report only.
2. Does `git log --show-signature` fail with `gpg.ssh.program = op-ssh-sign-wsl.exe`? [21] shows git calls the program for verification; [25] reports failure.
3. Does `wsl2-ssh-agent` serve 1Password keys and trigger the 1Password prompt? It should, since both use the same pipe [5][11], but neither source confirms it.
4. Do the SSH hosts in use allow agent forwarding (`AllowAgentForwarding`)?

## Sources

1. 1Password Developer: SSH agent, WSL integration — https://www.1password.dev/ssh/integrations/wsl/
2. 1Password Developer: SSH agent forwarding — https://www.1password.dev/ssh/agent/forwarding/
3. 1Password Developer: Sign Git commits with SSH — https://www.1password.dev/ssh/git-commit-signing/ ; Advanced use cases (six-key limit, per-identity keys) — https://www.1password.dev/ssh/agent/advanced/
4. 1Password Developer: CLI app integration (WSL tip) — https://www.1password.dev/cli/app-integration/
5. 1Password Developer: Get started with SSH (Linux socket, Windows pipe, Flatpak/Snap) — https://www.1password.dev/ssh/get-started/
6. 1Password Developer: SSH agent security model / authorisation — https://www.1password.dev/ssh/agent/security/ ; agent overview — https://www.1password.dev/ssh/agent/
7. 1Password Developer: `op run` — https://www.1password.dev/cli/secrets-environment-variables/
8. 1Password Developer: `op inject` — https://www.1password.dev/cli/secrets-config-files/
9. chezmoi: 1Password integration — https://www.chezmoi.io/user-guide/password-managers/1password/
10. chezmoi: configuration variables (`onepassword.command`) — https://www.chezmoi.io/reference/configuration-file/variables/
11. mame/wsl2-ssh-agent README — https://github.com/mame/wsl2-ssh-agent
12. git: `url.<base>.insteadOf` / `pushInsteadOf` — https://github.com/git/git/blob/master/Documentation/config/url.adoc ; `includeIf hasconfig:remote.*.url` — https://git-scm.com/docs/git-config#_conditional_includes
13. git-config FILES (read order, last wins) — https://github.com/git/git/blob/master/Documentation/git-config.adoc
14. git: `core.sshCommand` — https://github.com/git/git/blob/master/Documentation/config/core.adoc
15. chezmoi: encryption FAQ (age key bootstrap) — https://www.chezmoi.io/user-guide/frequently-asked-questions/encryption/
16. direnv stdlib — https://direnv.net/man/direnv-stdlib.1.html
17. GitHub Docs: Adding a new SSH key (auth vs signing, upload twice) — https://docs.github.com/en/authentication/connecting-to-github-with-ssh/adding-a-new-ssh-key-to-your-github-account
18. GitLab Docs: Sign commits with SSH keys — https://docs.gitlab.com/user/project/repository/signed_commits/ssh/
19. GitHub Docs: About commit signature verification — https://docs.github.com/en/authentication/managing-commit-signature-verification/about-commit-signature-verification
20. git: `user.signingKey` — https://github.com/git/git/blob/master/Documentation/config/user.adoc
21. git source `gpg-interface.c` (sign with `-U` for literal keys; verify via `fmt->program`) — https://github.com/git/git/blob/master/gpg-interface.c
22. git: `gpg.*` config (`gpg.ssh.program` default, `allowedSignersFile`, `defaultKeyCommand`) — https://github.com/git/git/blob/master/Documentation/config/gpg.adoc
23. twpayne/dotfiles README (chezmoi author; secrets in 1Password) — https://github.com/twpayne/dotfiles
24. thoughtbot/dotfiles README (`~/dotfiles-local/*.local`) — https://github.com/thoughtbot/dotfiles
25. Community (secondary, user reports): Xebia, signing with 1Password in WSL and containers (npiperelay+socat) — https://xebia.com/blog/elevate-your-git-security-signing-github-commits-with-1password-in-windows-wsl-and-containers/ ; 1Password Community thread "Windows SSH agent + WSL2 Git: commit remains unsigned" — https://1password.community/discussion/143631/windows-ssh-agent-wsl2-git-1password-ssh-prompt-appears-but-commit-remains-unsigned
26. 1Password Community, "SSH Agent Forwarding - From Windows" (user report: `ssh.exe -A` works; seen via search summary, the page itself returned 404 when fetched) — https://1password.community/discussion/141206/ssh-agent-forwarding-from-windows
27. GitHub CLI manual: `gh auth login` — https://cli.github.com/manual/gh_auth_login
