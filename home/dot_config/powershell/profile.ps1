# Loaded by $PROFILE, which install.ps1 points here ($PROFILE itself can sit in OneDrive).

# --- History and completion, close to the zsh setup ---
if (Get-Module -ListAvailable PSReadLine) {
    Set-PSReadLineOption -HistoryNoDuplicates -HistorySearchCursorMovesToEnd
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
    Set-PSReadLineKeyHandler -Key Ctrl+p -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key Ctrl+n -Function HistorySearchForward
}

# --- Aliases ---
Set-Alias cls Clear-Host
if (Get-Command eza -ErrorAction Ignore) {
    function ll { eza -l -g --icons --git @args }
    function llt { eza -1 --icons --tree --git-ignore --group-directories-first @args }
}
if (Get-Command fd -ErrorAction Ignore) {
    $env:FZF_DEFAULT_COMMAND = 'fd --type f --hidden --exclude .git'
}

# --- Prompt, then zoxide: it hooks the prompt, so it comes last ---
if (Get-Command starship -ErrorAction Ignore) {
    Invoke-Expression (& starship init powershell | Out-String)
}
if (Get-Command zoxide -ErrorAction Ignore) {
    Invoke-Expression (& zoxide init powershell --cmd cd | Out-String)
}
