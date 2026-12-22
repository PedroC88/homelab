#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 0 ]]; then
    echo "Usage: $0 (no arguments)" >&2
    exit 1
fi

extension_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
if [[ -z ${public_repository:-} || ! -d "$public_repository" ]]; then
    echo "Configured public repository directory not found: ${public_repository:-<unset>}" >&2
    exit 1
fi
public_dir=$(cd -- "$public_repository" && pwd -P)
state_dir="${extension_dir}.overlay"
merged_dir="$(dirname -- "$extension_dir")/$(basename -- "$public_dir")-extended-$(basename -- "$extension_dir")"
old_merged_dir="$state_dir/merged"

for path in "$extension_dir" "$public_dir" "$state_dir" "$merged_dir"; do
    if [[ "$path" == *[,:\\]* || "$path" == *$'\n'* ]]; then
        echo "Overlay paths cannot contain commas, colons, backslashes, or newlines: $path" >&2
        exit 1
    fi
done
if [[ -L "$state_dir" || -L "$old_merged_dir" || -L "$merged_dir" ]]; then
    echo "Overlay state and mountpoint directories must not be symlinks." >&2
    exit 1
fi
if ! command -v mountpoint >/dev/null 2>&1 || ! command -v findmnt >/dev/null 2>&1 ||
   ! command -v umount >/dev/null 2>&1; then
    echo "Linux mountpoint, findmnt, and umount commands are required." >&2
    exit 1
fi

current_mounted=false
old_mounted=false
if mountpoint -q -- "$merged_dir"; then current_mounted=true; fi
if mountpoint -q -- "$old_merged_dir"; then old_mounted=true; fi
if $current_mounted && $old_mounted; then
    echo "Both overlay mountpoints are occupied; resolve them manually: $merged_dir and $old_merged_dir" >&2
    exit 1
elif $current_mounted; then
    target=$merged_dir
elif $old_mounted; then
    target=$old_merged_dir
else
    echo "No overlay is mounted at $merged_dir or $old_merged_dir." >&2
    exit 1
fi

filesystem=$(findmnt -n -o FSTYPE --mountpoint "$target")
options=$(findmnt -n -o OPTIONS --mountpoint "$target")
if [[ "$filesystem" != overlay ||
      ",$options," != *",lowerdir=$extension_dir:$public_dir,"* ||
      ",$options," != *",upperdir=$state_dir/upper,"* ||
      ",$options," != *",workdir=$state_dir/work,"* ]]; then
    echo "Refusing to unmount an unrelated filesystem: $target" >&2
    exit 1
fi

if [[ $EUID -eq 0 ]]; then
    umount -- "$target"
else
    if [[ -z ${SUDO_ASKPASS:-} ]]; then
        if [[ -t 0 ]] && command -v systemd-ask-password >/dev/null 2>&1; then
            export SUDO_ASKPASS
            SUDO_ASKPASS=$(command -v systemd-ask-password)
        else
            echo "Set SUDO_ASKPASS to an askpass program, or run interactively with systemd-ask-password installed." >&2
            exit 1
        fi
    fi
    sudo -A umount -- "$target"
fi
if mountpoint -q -- "$target"; then
    echo "Overlay is still mounted: $target" >&2
    exit 1
fi
printf 'Overlay unmounted: %s\n' "$target"
