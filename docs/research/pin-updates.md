# How can pinned plugins and tools get automatic update PRs?

Research for wayfinder ticket #31 (map #28). Gathered 2026-12-02. Research only: nothing here is configured or enabled.

## Answer in short

- **Renovate can cover every pin in this repo. Dependabot covers only the GitHub Actions.** Renovate's `regex` custom manager matches each pin format, and its built-in `github-actions` manager reads the workflow. Dependabot has no way to match version strings in arbitrary files.
- **Commit pins (zinit, its plugins, TPM)** use the `git-refs` datasource as digest updates: the commit is `currentDigest` and the branch it follows is `currentValue`. **Tag pins (tmux plugins)** use `github-tags`. **ccusage** uses `npm`.
- **CI already proves most bumps:** `check-install.sh` checks the zinit commits and the tmux tags after a real install. Update PRs need no new CI. One choice remains: how Renovate runs. The hosted app needs no token. The self-hosted action needs a PAT or a GitHub App token, or else CI must be approved by hand on every PR.
- **A merged bump doesn't reach existing machines.** Every installer here runs only "if missing". Tracking pins automatically only helps if the installers also converge on the pinned version (see "Interaction with existing machines").
- **The `latest` installs** (lazygit, atuin, starship, the Nerd Font, plus uv, bun and Claude Code) can be pinned as `FOO_VERSION=` lines with a `# renovate: datasource=github-releases …` comment. All four named upstreams accept a fixed version. The heavier alternative is a tool manager with a manifest that Renovate already understands (mise, as one dotfiles repo does).

## The pins today

| Pin | Where | Format | Notes |
|---|---|---|---|
| zinit itself | `zshrc/.zshrc` | `git clone …/zinit` + `checkout -q <sha>` | default branch `main` |
| 5 zinit plugins | `zshrc/.zshrc` | `ver'<sha>' owner/repo` (in a `for` block) or `zinit ice ver'<sha>'` + next line `zinit light owner/repo` | all default branch `master` |
| TPM | `setup/common.sh` | `git clone …/tpm` + `checkout -q <sha>` | `master` |
| 5 tmux plugins | `tmux/.config/tmux/tmux.conf` | `set -g @plugin "owner/repo#vX.Y.Z"` | TPM can't pin commits (comment in tmux.conf) |
| ccusage | `setup/common.sh` | `bun add -g ccusage@20.1.2` | npm package |
| Actions | `.github/workflows/ci.yml` | `actions/checkout@v7`, `gitleaks/gitleaks-action@v3` (major tags) | plus `container: ubuntu:26.04` and `runs-on: ubuntu-latest` |

Snapshot on 2026-12-02 (GitHub API): every commit pin equals the HEAD of its default branch, tmux-sensible, -yank, -resurrect and -continuum are at their newest tags, ccusage 20.1.2 is npm `latest`. `catppuccin/tmux` is behind (`v2.1.3` pinned, `v2.3.2` released). So the first run would raise one PR. Commit pins would then move with every upstream commit.

Unpinned, from `latest`, in `setup/ubuntu.sh`: lazygit (release redirect, `ubuntu.sh:44`), atuin (installer from `releases/latest`, `:56`), starship (`starship.rs/install.sh`, `:81`), JetBrainsMono Nerd Font (`releases/latest`, `:87`). Also unpinned in `setup/common.sh`: uv, Claude Code and bun installers. `gh` comes from GitHub's apt repo (always newest). On Arch everything is from pacman/AUR, which is rolling and not pinnable in a useful way.

## Renovate: what each pin format needs

### Mechanism (primary sources)

- A `regex` custom manager needs `managerFilePatterns` and `matchStrings`. The named groups must provide `currentValue` **or** `currentDigest`, `depName` or `packageName`, and `datasource`. Each can also come from a `*Template` field ([regex manager docs][regex]).
- Matching is per file, not per line, with RE2 (no lookahead, no backreferences). `^`/`$` anchor to the whole file ([regex]).
- `git-refs`: "To fetch the latest _digest_ of a reference instead of the named reference: put the named reference in `currentValue` and match on the `currentDigest`". The documented example uses `currentValueTemplate: "master"` with `packageNameTemplate: "https://github.com/googleapis/googleapis"` ([git-refs docs][git-refs]). It has no release timestamps, so `minimumReleaseAge` can't apply to commit pins ([git-refs datasource page][git-refs-page], [minimum release age][mra]).
- In the source, `getDigest()` returns the commit of the ref named `newValue` among tags and heads. With no value it returns the remote's `HEAD` ([`git-refs/base.ts`][git-refs-base]). The lookup still raises a `digest` update when only `currentDigest` is set ([`lookup/index.ts`][lookup]). So leaving `currentValue` out would track the default branch. That path isn't documented, so the sketch below names the branch.
- `github-tags` takes `owner/repo` ([github-tags]); `github-releases` likewise ([github-releases]).
- Handlebars helpers such as `equals` are available in templates ([templates]).

### Config sketch

The `matchStrings` below were run (as Python `re`, with the same syntax) against this repo's files. They extract all 5 zinit plugins, zinit, TPM, all 5 tmux plugins and ccusage with the right names and values (`.scratch` test, not committed). Renovate itself was not run: there's no Node here. Run `renovate --platform=local` (dry-run lookup on a local directory, [local platform][local]) and `renovate-config-validator` ([config validation][validate]) before using it.

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["config:recommended"],
  "customManagers": [
    {
      "customType": "regex",
      "description": "zinit plugins pinned with ver'<commit>' (for-syntax and ice + light)",
      "managerFilePatterns": ["/^zshrc/\\.zshrc$/"],
      "matchStrings": [
        "ver'(?<currentDigest>[0-9a-f]{40})' (?<depName>[\\w.-]+/[\\w.-]+)",
        "zinit ice ver'(?<currentDigest>[0-9a-f]{40})'\\s*\\nzinit light (?<depName>[\\w.-]+/[\\w.-]+)"
      ],
      "packageNameTemplate": "https://github.com/{{{depName}}}",
      "datasourceTemplate": "git-refs",
      "currentValueTemplate": "master"
    },
    {
      "customType": "regex",
      "description": "git clone + checkout of a commit: zinit itself (.zshrc) and TPM (setup/common.sh)",
      "managerFilePatterns": ["/^zshrc/\\.zshrc$/", "/^setup/common\\.sh$/"],
      "matchStrings": [
        "git clone https://github\\.com/(?<depName>[\\w.-]+/[\\w.-]+) [^\\n]*\\n[^\\n]*checkout -q (?<currentDigest>[0-9a-f]{40})"
      ],
      "packageNameTemplate": "https://github.com/{{{depName}}}",
      "datasourceTemplate": "git-refs",
      "currentValueTemplate": "{{#if (equals depName 'zdharma-continuum/zinit')}}main{{else}}master{{/if}}"
    },
    {
      "customType": "regex",
      "description": "TPM plugins pinned to a release tag",
      "managerFilePatterns": ["/^tmux/\\.config/tmux/tmux\\.conf$/"],
      "matchStrings": ["set -g @plugin \"(?<depName>[^\"#]+)#(?<currentValue>[^\"]+)\""],
      "datasourceTemplate": "github-tags"
    },
    {
      "customType": "regex",
      "description": "Global bun packages (ccusage)",
      "managerFilePatterns": ["/^setup/[^/]+\\.sh$/"],
      "matchStrings": ["bun\"? add -g (?<depName>[@\\w/.-]+?)@(?<currentValue>\\d[^\\s\"]*)"],
      "datasourceTemplate": "npm"
    },
    {
      "customType": "regex",
      "description": "Release binaries: `# renovate:` comment above a FOO_VERSION= line (only once the latest installs are pinned)",
      "managerFilePatterns": ["/^setup/[^/]+\\.sh$/"],
      "matchStrings": [
        "# renovate: datasource=(?<datasource>\\S+) depName=(?<depName>\\S+)(?: extractVersion=(?<extractVersion>\\S+))?\\s+[A-Za-z0-9_]+_VERSION=[\"']?(?<currentValue>[^\\s\"']+)"
      ]
    }
  ],
  "packageRules": [
    {
      "description": "Plugins run on every shell start: batch commit bumps into one monthly PR",
      "matchDatasources": ["git-refs"],
      "groupName": "shell and tmux plugin commits",
      "schedule": ["* * 1 * *"]
    },
    {
      "description": "The CI container is the Ubuntu release under test: only LTS releases, and only on purpose",
      "matchManagers": ["github-actions"],
      "matchDepTypes": ["container"],
      "matchPackageNames": ["ubuntu"],
      "allowedVersions": "/^\\d*[02468]\\.04$/",
      "dependencyDashboardApproval": true
    }
  ]
}
```

Notes on the sketch:

- **Hard-coded branch names.** The zinit-plugin manager assumes `master` for all plugins (true today). The clone manager special-cases zinit's `main`. If a plugin renames its branch, `getDigest` finds no ref and the dep stops updating. Renovate shows this on the Dependency Dashboard instead of failing CI. Alternatives: (a) drop `currentValueTemplate` and rely on the undocumented HEAD path; (b) add a `# renovate: branch=<name>` comment that the regex captures as `currentValue`. Real configs do (b): `prometheus-community/helm-charts` uses `renovate: git-refs=<url> branch=<name>` ([config][prom]). Babel uses one manager per dependency with `currentValueTemplate` ([config][babel]). A comment can't sit inside the zinit `for … \` continuation, but it can sit above the block or on `zinit ice` lines.
- **Commit pins are noisy.** Every upstream commit is a new digest. The `packageRules` group batches them into one monthly PR. A lighter option: switch the plugins that publish tags to tag pins (`fast-syntax-highlighting` v1.56, `zsh-autosuggestions` v0.7.1, `zsh-completions` 0.36.0, `fzf-tab` v1.3.0) and use `github-tags`, as `k5-mot/dotfiles` does with `zinit ice ver"<tag>"` ([config][k5]). `zsh-fzf-history-search` has no tags and must stay a commit pin. Mixing would need a change to CI's zinit check, which today greps the HEAD commit in `.zshrc`.
- **Actions** need no custom manager. The built-in `github-actions` manager updates `uses:` refs: `@v7` stays a major-tag ref and bumps to `@v8`. It can switch to SHA + `# vX.Y.Z` comment via `helpers:pinGitHubActionDigests` if wanted ([github-actions manager][gha]). It also extracts `jobs.<id>.container` as a docker dependency ([`extract.ts`][gha-extract]). That's why the sketch limits `ubuntu:26.04` to LTS tags behind dashboard approval: the CI container stands for the machines, and a 26.10 bump isn't a routine update. `runs-on: ubuntu-latest` is not a versioned runner, so it is skipped.
- **Real dotfile repos** do the same things: `jeckhart/dotfiles` and `k5-mot/dotfiles` match `@plugin '…#<tag>'` with `github-tags` ([jeckhart][jeckhart], [k5][k5]). `MrChrisRodriguez/devenv` pins `ZINIT_COMMIT` with `git-refs` ([config][devenv]). Two of these put the SHA in `currentValue`, not `currentDigest` (devenv, and jeckhart's sheldon manager). Going by `getDigest()`, a SHA isn't a ref name, so that probably never finds an update. Use the documented `currentDigest` + branch form.

## Dependabot: what it can and can't do

- The `package-ecosystem` values are a fixed list of package managers (`github-actions`, `gitsubmodule`, `npm`, `docker`, `pre-commit`, `terraform`, …). There's no regex or custom-file option ([supported ecosystems][dbeco]). I found no first-party sign that one is planned.
- So for this repo Dependabot can bump **only the `uses:` lines in `ci.yml`**. It can't see zinit `ver''`, the `git checkout` commits, tmux `#tag`, or the inline `bun add -g ccusage@…` (the `npm` ecosystem needs a `package.json`). I didn't check whether it touches `container:` images.
- The one way to cover plugins would be vendoring them as **git submodules** (`gitsubmodule` ecosystem). That changes how plugins are installed, and Dependabot only does version updates for submodules, not security updates ([dbeco]).
- Workflows triggered by Dependabot on `push`/`pull_request` "are treated as if they were opened from a repository fork": read-only `GITHUB_TOKEN`, and only Dependabot secrets ([troubleshooting][dbtrouble]). CI here only needs `contents: read` and `GITHUB_TOKEN` for gitleaks. gitleaks-action needs no license key for repos under a personal account ([gitleaks-action][gitleaks]). So CI would run unchanged.

## How update PRs interact with this repo's CI

What `check-install.sh` already proves for a bump, after the real `install.sh` in a fresh `ubuntu:26.04`:

| Pin | Proven by CI today |
|---|---|
| zinit + plugins | `zsh -i -c` clones them; the script then checks each clone's `HEAD` appears in `.zshrc` (`check-install.sh`, "zinit and its plugins are at their pinned commits"). Proves the new commit exists and is what got installed. A plugin that loads with errors but doesn't exit non-zero would pass. |
| tmux plugins | `install_plugins`, then each plugin's `HEAD` must carry the pinned tag. |
| TPM | Only indirectly: `install_plugins` from the pinned TPM must work. |
| ccusage | `ccusage --version` runs; not compared against the pin (`bun add` installs exactly the pin anyway). |
| Actions | The workflow runs with the new action. |
| `latest` installs | Nothing ties CI to a version: CI tests whatever is newest *today*. An upstream release can turn `main` red with no commit (the starship warnings check is made for exactly that). Pinning them would make these breaks show up in an update PR instead. |

So the shell-level gate already exists. What's left to decide:

- **How Renovate runs.**
  - *Mend Renovate Community Cloud* (the GitHub app): free for public and private repos, runs about every 4 hours ([Mend hosted][mend], [installing][onboard]). Its PR branches live in this repo, so CI runs on `push` and `pull_request` (twice per update with the current `on:` triggers).
  - *Self-hosted* `renovatebot/github-action` on a cron: needs a PAT (`public_repo`, plus the `workflow` scope to touch `ci.yml`) or a GitHub App token. With the plain `GITHUB_TOKEN`, "workflows run on RenovateBot's PRs will need to be manually approved", and "Allow GitHub Actions to create and approve pull requests" must be on ([github-action README][rga]). With a manual approval step, CI is no longer an automatic gate.
- **Automerge.** Off by default. Renovate's own automerge waits for passing checks; `ignoreTests` turns that off ([automerge concepts][automerge]). With the default `platformAutomerge=true`, GitHub merges once branch rules are met. If no status checks are required, "GitHub might automerge PRs with failing tests" ([`automerge`][opts-automerge], [`platformAutomerge`][opts-platform]). `main` has no branch protection or rulesets today (`gh api …/branches/main` → `protected: false`; `…/rules/branches/main` → `[]`). Any automerge should come after making `lint` and `install-ubuntu` required checks.
- **Validating the config in CI.** `npx --yes --package renovate -- renovate-config-validator` fails on warnings or errors ([validate]). It would fit the `lint` job.

## Interaction with existing machines

A merged bump changes a file in the repo. Nothing on an existing machine notices:

- **zinit plugins:** the repo's own comment says to change the hash and then run `zinit update <plugin>` (`zshrc/.zshrc:31`). The clone at `~/.zinit/plugins` stays as it is.
- **zinit itself, TPM, ccusage:** installed only when missing (`[[ ! -f ~/.zinit/bin/zinit.zsh ]]`, `[ ! -d …/tpm ]`, `[ ! -x …/ccusage ]`).
- **tmux plugins:** TPM's `install_plugins` skips installed plugins ("Already installed", [`install_plugins.sh`][tpm-install]). The first clone is `git clone -b <tag> --single-branch` ([same file][tpm-install]), and a clone of a tag is on a detached HEAD. TPM's update runs `git pull` ([`update_plugin.sh`][tpm-update]), which won't move it to a new tag.
- **lazygit, atuin, starship, font:** same "only if missing" checks.

The map requires a migration path for every change ("rerunning `install.sh`"). So automated update PRs only help if the installers also *converge*: compare the installed version or commit with the pin and reinstall or check out on mismatch. That work goes with the update hand-off. Without it, Renovate keeps the repo current while the machines drift.

## Options for the `latest` installs

1. **Pin a version variable plus a Renovate comment** (the last manager in the sketch). Each upstream accepts a fixed version:
   - lazygit: the script already builds the URL from `lazygit_version`. Set `LAZYGIT_VERSION=0.67.0` and drop the redirect lookup. Tags are `v0.67.0`, so the comment needs `extractVersion=^v(?<version>.+)$` (or keep the `v` in the variable).
   - starship: `install.sh` takes `-v, --version` ("Install a specific version of starship (e.g. v1.2.3)") and builds `…/download/${VERSION}/…` ([starship install.sh][starship]).
   - atuin: the cargo-dist installer at `releases/download/vX/atuin-installer.sh` has its version baked in (`APP_VERSION="18.25.1"`, artifacts from `releases/download/v18.25.1`, [installer][atuin]). Pin the installer URL's tag. Watch for atuin's non-version `weekly` tag: use `github-releases`, not `github-tags`.
   - Nerd Font: `releases/download/v3.5.1/JetBrainsMono.tar.xz` (latest today is v3.5.1).
   - Optional: once versions are fixed, a SHA-256 per artifact could be checked as well. Renovate wouldn't update those without extra work (the devenv config above leaves its checksums to a human for this reason).
   - Same pattern works for uv, bun and Claude Code if wanted. Claude Code updates itself, so pinning only its *first* install changes little.
2. **A tool manager with a manifest Renovate understands natively.** Renovate has a `mise` manager (`mise.toml`, `.config/mise/config.toml`, …, [mise manager][mise]). `k5-mot/dotfiles` uses it for its tools, with patch updates grouped and minor/major off ([config][k5]). This also gives sudo-free installs on SSH hosts and the same versions on Arch and Ubuntu. But it's a bigger decision, tied to the map's open "package manifest" and no-sudo questions.
3. **Use distro packages where fresh enough.** Ubuntu ≥ 25.04 already ships atuin and glab (`ubuntu.sh` uses them when available). apt's lazygit (0.57) and starship (1.22) are too old for the configs (comments in `ubuntu.sh`). This doesn't pin anything; it moves the version choice to the distro.
4. **Keep `latest`** and accept that CI tests "newest today". A scheduled CI run (cron) would at least catch upstream breakage before the next real install. Not researched further.

## Not covered / open

- Renovate wasn't run against the repo (no Node in this environment). The regexes were checked with Python only, so `git-refs` lookups, the `equals` template and the PR diffs are unverified until a `renovate --platform=local` run.
- Non-Renovate tools (updatecli, nvchecker, a home-made cron workflow) weren't researched. A home-made workflow that opens PRs with `GITHUB_TOKEN` has the same manual-approval catch as the self-hosted action.
- Whether Dependabot's `github-actions` ecosystem updates `container:` images wasn't checked.

## Sources

[regex]: https://docs.renovatebot.com/modules/manager/regex/ "Renovate: regex custom manager (source: lib/modules/manager/custom/regex/readme.md)"
[git-refs]: https://github.com/renovatebot/renovate/blob/main/lib/modules/datasource/git-refs/readme.md
[git-refs-page]: https://docs.renovatebot.com/modules/datasource/git-refs/
[git-refs-base]: https://github.com/renovatebot/renovate/blob/main/lib/modules/datasource/git-refs/base.ts
[lookup]: https://github.com/renovatebot/renovate/blob/main/lib/workers/repository/process/lookup/index.ts
[github-tags]: https://docs.renovatebot.com/modules/datasource/github-tags/
[github-releases]: https://docs.renovatebot.com/modules/datasource/github-releases/
[templates]: https://docs.renovatebot.com/templates/
[mra]: https://docs.renovatebot.com/key-concepts/minimum-release-age/
[local]: https://docs.renovatebot.com/modules/platform/local/
[validate]: https://docs.renovatebot.com/config-validation/
[gha]: https://docs.renovatebot.com/modules/manager/github-actions/
[gha-extract]: https://github.com/renovatebot/renovate/blob/main/lib/modules/manager/github-actions/extract.ts
[mise]: https://docs.renovatebot.com/modules/manager/mise/
[automerge]: https://docs.renovatebot.com/key-concepts/automerge/
[opts-automerge]: https://docs.renovatebot.com/configuration-options/#automerge
[opts-platform]: https://docs.renovatebot.com/configuration-options/#platformautomerge
[mend]: https://docs.renovatebot.com/mend-hosted/overview/
[onboard]: https://docs.renovatebot.com/getting-started/installing-onboarding/
[rga]: https://github.com/renovatebot/github-action#token
[dbeco]: https://docs.github.com/en/code-security/dependabot/ecosystems-supported-by-dependabot/supported-ecosystems-and-repositories
[dbtrouble]: https://docs.github.com/en/code-security/dependabot/troubleshooting-dependabot/troubleshooting-dependabot-on-github-actions
[gitleaks]: https://github.com/gitleaks/gitleaks-action
[tpm-install]: https://github.com/tmux-plugins/tpm/blob/master/scripts/install_plugins.sh
[tpm-update]: https://github.com/tmux-plugins/tpm/blob/master/scripts/update_plugin.sh
[starship]: https://github.com/starship/starship/blob/master/install/install.sh
[atuin]: https://github.com/atuinsh/atuin/releases/latest/download/atuin-installer.sh
[k5]: https://github.com/k5-mot/dotfiles/blob/HEAD/.github/renovate.json
[jeckhart]: https://github.com/jeckhart/dotfiles/blob/HEAD/renovate.json
[devenv]: https://github.com/MrChrisRodriguez/devenv/blob/HEAD/renovate.json
[prom]: https://github.com/prometheus-community/helm-charts/blob/HEAD/renovate.json
[babel]: https://github.com/babel/babel/blob/HEAD/renovate.json

- Renovate docs: [regex custom manager][regex], [`customManagers` options](https://docs.renovatebot.com/configuration-options/#custommanagers), [git-refs][git-refs-page], [github-tags][github-tags], [github-releases][github-releases], [github-actions manager][gha], [mise manager][mise], [templates][templates], [minimum release age][mra], [automerge][automerge], [`automerge`][opts-automerge], [`platformAutomerge`][opts-platform], [local platform][local], [config validation][validate], [Mend hosted][mend], [installing/onboarding][onboard]
- Renovate source: [`git-refs/base.ts`][git-refs-base], [`lookup/index.ts`][lookup], [`github-actions/extract.ts`][gha-extract], [renovatebot/github-action README][rga]
- GitHub docs: [Dependabot supported ecosystems][dbeco], [Dependabot on GitHub Actions][dbtrouble]
- Upstream code: [TPM `install_plugins.sh`][tpm-install], [TPM `update_plugin.sh`][tpm-update], [starship `install.sh`][starship], [atuin installer][atuin], [gitleaks-action][gitleaks]
- Real-world configs: [k5-mot/dotfiles][k5], [jeckhart/dotfiles][jeckhart], [MrChrisRodriguez/devenv][devenv], [prometheus-community/helm-charts][prom], [babel/babel][babel]
- This repo: `zshrc/.zshrc`, `tmux/.config/tmux/tmux.conf`, `setup/common.sh`, `setup/ubuntu.sh`, `.github/workflows/ci.yml`, `.github/ci/check-install.sh`
