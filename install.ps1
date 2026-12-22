<#
.SYNOPSIS
  Sets up native Windows: installs the tools with WinGet, then applies the configs with chezmoi.
  Run it in PowerShell 7 or Windows PowerShell, without admin rights. Safe to rerun.
#>
param(
    [switch]$SkipPackages  # only apply the configs
)

$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot

$packages = @(
    'Git.Git'
    'Microsoft.PowerShell'
    'Microsoft.WindowsTerminal'
    'Microsoft.VisualStudioCode'
    'twpayne.chezmoi'
    'Starship.Starship'
    'ajeetdsouza.zoxide'
    'junegunn.fzf'
    'eza-community.eza'
    'sharkdp.bat'
    'sharkdp.fd'
    'BurntSushi.ripgrep.MSVC'
    'dandavison.delta'
    'JesseDuffield.lazygit'
    'GitHub.cli'
    'GLab.GLab'
    'astral-sh.uv'
    'DEVCOM.JetBrainsMonoNerdFont'
)

if (-not $SkipPackages) {
    $failed = @()
    foreach ($id in $packages) {
        winget list --id $id --exact --accept-source-agreements *> $null
        if ($LASTEXITCODE -eq 0) { continue }
        Write-Host "[*] Installing $id"
        winget install --id $id --exact --source winget --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) { $failed += $id }
    }
    # A managed machine may block some packages; the configs are still useful without them
    if ($failed) { Write-Warning "Not installed: $($failed -join ', ')" }

    # Pick up what the installers added to PATH
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
        [Environment]::GetEnvironmentVariable('Path', 'User')
}

if (-not (Get-Command chezmoi -ErrorAction Ignore)) {
    throw 'chezmoi not found. Install it (winget install twpayne.chezmoi), open a new terminal and rerun.'
}

$firstRun = -not (Test-Path "$HOME/.config/chezmoi/chezmoi.toml")
chezmoi init --source $repo
if ($LASTEXITCODE -ne 0) { throw 'chezmoi init failed' }

if ($firstRun) {
    # Keep what was there before the first apply. Later on, chezmoi asks before it
    # overwrites a file that changed on this machine.
    foreach ($target in (chezmoi managed --include=files,symlinks --path-style=absolute)) {
        if (Test-Path -LiteralPath $target) {
            Write-Host "Backing up $target -> $target.bak"
            Move-Item -LiteralPath $target "$target.bak" -Force
        }
    }
}

Write-Host '[*] Applying configs'
chezmoi apply
if ($LASTEXITCODE -ne 0) { throw 'chezmoi apply failed' }

# Windows PowerShell and PowerShell 7 have separate profiles; this covers the one running now
$line = '. "$HOME/.config/powershell/profile.ps1"'
if (-not (Test-Path $PROFILE)) { New-Item -ItemType File -Force $PROFILE | Out-Null }
if (-not (Select-String -Path $PROFILE -SimpleMatch $line -Quiet)) { Add-Content $PROFILE $line }

Write-Host '[*] Done. Open a new terminal.'
