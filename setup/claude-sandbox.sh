#! /bin/bash
# Creates the folders that claude/.claude/settings.json opens to the sandbox: on Linux, an entry
# for a folder that doesn't exist when a session starts has no effect.
# Sourced by install.sh after setup/mise.sh, because it runs dotnet.

mkdir -p "$HOME/.local/bin" "$HOME/.local/share/uv/python" "$HOME/.cache/uv"

if has_part dotnet; then
  mkdir -p "$HOME"/.dotnet/tools "$HOME"/.local/share/NuGet "$HOME"/.nuget/packages "$HOME"/.templateengine
  # The sandbox can only read ~/.nuget/NuGet, so let dotnet write its default NuGet.Config now
  (cd "$HOME" && "$HOME/.local/bin/mise" exec -- dotnet nuget list source >/dev/null)
fi
