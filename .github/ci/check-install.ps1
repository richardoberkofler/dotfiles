# Run by CI on Windows after install.ps1 -SkipPackages: checks what it applied.
$ErrorActionPreference = 'Stop'
$repo = Resolve-Path "$PSScriptRoot/../../home"
$terminal = 'AppData/Local/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json'

# target in $HOME -> file in home/
$expected = @{
    '.config/git/config'                      = 'dot_config/git/config'
    '.config/git/github'                      = 'dot_config/git/github'
    '.config/git/ignore'                      = 'dot_config/git/ignore'
    '.config/starship.toml'                   = 'dot_config/starship.toml'
    '.config/powershell/profile.ps1'          = 'dot_config/powershell/profile.ps1'
    'AppData/Local/lazygit/config.yml'        = 'dot_config/lazygit/config.yml'
    'AppData/Roaming/Code/User/settings.json' = 'dot_config/Code/User/settings.json'
    $terminal                                 = $terminal
}
foreach ($target in $expected.Keys) {
    $a = (Get-FileHash "$HOME/$target").Hash
    $b = (Get-FileHash "$repo/$($expected[$target])").Hash
    if ($a -ne $b) { throw "$target differs from $($expected[$target])" }
}

# Linux-only configs, and the Claude Code settings that would stop it from starting here
foreach ($target in '.zshrc', '.config/tmux/tmux.conf', '.claude/settings.json') {
    if (Test-Path "$HOME/$target") { throw "$target shouldn't be on Windows" }
}

if ((Get-Content "$HOME/.config/starship.toml.bak") -ne '# planted by CI') { throw 'starship.toml was not backed up' }

$lines = @(Select-String -Path $PROFILE -SimpleMatch '.config/powershell/profile.ps1')
if ($lines.Count -ne 1) { throw "`$PROFILE loads the profile $($lines.Count) times, expected once" }
. "$HOME/.config/powershell/profile.ps1"

chezmoi verify
if ($LASTEXITCODE -ne 0) { throw 'chezmoi verify failed' }
Write-Host '[*] All checks passed'
