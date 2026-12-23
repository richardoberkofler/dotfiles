#!/usr/bin/env python3
"""Merge the repo's Windows Terminal and VS Code settings into the ones on Windows.

Usage: windows.py <repo> <LocalAppData> <Roaming AppData> <VS Code extensions for WSL>
(folders as Linux paths)

Merges instead of copying: the apps rewrite these files themselves, and they hold values that
belong to the machine. Only the settings in the repo are changed; everything else stays.
"""
import copy
import json
import re
import sys
import time
from pathlib import Path

TERMINAL_DIRS = (
    "Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState",
    "Packages/Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe/LocalState",
    "Microsoft/Windows Terminal",
)


def load(path):
    """Read JSON with // and /* */ comments and trailing commas, as both apps allow."""
    string = r'"(?:\\.|[^"\\])*"'
    text = path.read_text(encoding="utf-8-sig")
    text = re.sub(rf"({string})|//[^\n]*|/\*.*?\*/", lambda m: m[1] or "", text, flags=re.S)
    text = re.sub(rf"({string})|,(?=\s*[}}\]])", lambda m: m[1] or "", text)
    return json.loads(text) if text.strip() else {}


def merge(live, repo):
    """Repo values win; objects are merged key by key, lists are replaced."""
    for key, value in repo.items():
        if isinstance(value, dict) and isinstance(live.get(key), dict):
            merge(live[key], value)
        else:
            live[key] = value


def merge_list(live, repo, key):
    """Replace entries that have the same `key`, append new ones, keep the rest."""
    for entry in repo:
        for i, old in enumerate(live):
            if isinstance(old, dict) and old.get(key) == entry.get(key):
                live[i] = entry
                break
        else:
            live.append(entry)


def merge_terminal(live, repo):
    lists = {"schemes": "name", "actions": "id", "keybindings": "keys"}
    profiles = repo["profiles"]
    if isinstance(live.get("profiles"), list):  # an old format: just the list
        live["profiles"] = {"list": live["profiles"]}
    live_profiles = live.setdefault("profiles", {})
    merge(live_profiles.setdefault("defaults", {}), profiles["defaults"])

    # Only profiles this machine has: distros and shells differ between machines
    by_guid = {p.get("guid"): p for p in live_profiles.setdefault("list", [])}
    for profile in profiles["list"]:
        if profile["guid"] in by_guid:
            merge(by_guid[profile["guid"]], profile)

    for name, key in lists.items():
        merge_list(live.setdefault(name, []), repo.get(name, []), key)
    skip = {"profiles", *lists}
    if repo.get("defaultProfile") not in by_guid:
        skip.add("defaultProfile")
    merge(live, {k: v for k, v in repo.items() if k not in skip})


def update(path, repo, merger):
    try:
        live = load(path)
    except ValueError as error:
        print(f"WARNING: {path} isn't valid JSON, left unchanged: {error}", file=sys.stderr)
        return
    before = copy.deepcopy(live)
    merger(live, copy.deepcopy(repo))
    if live == before:
        print(f"Up to date: {path}")
        return
    backup = path.with_name(f"{path.name}.{time.strftime('%Y%m%d-%H%M%S')}.bak")
    backup.write_bytes(path.read_bytes())
    path.write_text(json.dumps(live, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Updated {path} (before: {backup.name})")


def main():
    repo, local, roaming = map(Path, sys.argv[1:4])

    terminal = load(repo / "windows_terminal/settings.json")
    found = [local / d / "settings.json" for d in TERMINAL_DIRS]
    found = [path for path in found if path.is_file()]
    for path in found:
        update(path, terminal, merge_terminal)
    if not found:
        print("No Windows Terminal settings found. Open Windows Terminal once, then rerun install.sh.")

    vscode = load(repo / "vscode/.config/Code/User/settings.json")
    # VS Code installs these in WSL when it connects, if they are installed on Windows
    vscode["remote.defaultExtensionsIfInstalledLocally"] = sys.argv[4].split()
    code = roaming / "Code"
    target = code / "User/settings.json"
    if target.is_file():
        update(target, vscode, merge)
    elif code.is_dir():
        target.parent.mkdir(exist_ok=True)
        target.write_text(json.dumps(vscode, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Created {target}")
    else:
        print("VS Code not found on Windows. Open it once, then rerun install.sh.")


main()
