#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 0 ]]; then
    echo "Usage: $0 (no arguments)" >&2
    exit 1
fi

extension_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
if [[ -z ${public_repository:-} ]]; then
    echo "This is an overlay template; create an extension with extend-repo.sh first." >&2
    exit 1
fi
if [[ ! -d "$public_repository" ]]; then
    echo "Public repository directory not found: $public_repository" >&2
    exit 1
fi
public_dir=$(cd -- "$public_repository" && pwd -P)
state_dir="${extension_dir}.overlay"
merged_dir="$(dirname -- "$extension_dir")/$(basename -- "$public_dir")-extended-$(basename -- "$extension_dir")"

if [[ ! -f "$public_dir/proxmox/configure-proxmox.sh" ]]; then
    echo "Not a Homelab public repository: $public_dir" >&2
    exit 1
fi
if [[ "$extension_dir" == "$public_dir" || "$extension_dir" == "$public_dir/"* ||
      "$public_dir" == "$extension_dir/"* || "$state_dir" == "$public_dir" ||
      "$state_dir" == "$public_dir/"* ]]; then
    echo "The public repository, extension, and overlay state must be separate directories." >&2
    exit 1
fi
for path in "$extension_dir" "$public_dir" "$state_dir" "$merged_dir"; do
    if [[ "$path" == *[,:\\]* || "$path" == *$'\n'* ]]; then
        echo "Overlay paths cannot contain commas, colons, backslashes, or newlines: $path" >&2
        exit 1
    fi
done
if ! command -v mountpoint >/dev/null 2>&1 || ! command -v mount >/dev/null 2>&1; then
    echo "Linux mount and mountpoint commands are required." >&2
    exit 1
fi

umask 077
if [[ -L "$state_dir" ]]; then
    echo "Overlay state directory must not be a symlink: $state_dir" >&2
    exit 1
fi
if [[ -e "$state_dir" ]]; then
    if [[ ! -d "$state_dir" || ! -f "$state_dir/.homelab-overlay" ]]; then
        echo "Refusing to use an existing unmanaged overlay directory: $state_dir" >&2
        exit 1
    fi
else
    mkdir -- "$state_dir"
    : > "$state_dir/.homelab-overlay"
fi
if [[ -L "$state_dir/merged" ]]; then
    echo "Old overlay mountpoint must not be a symlink: $state_dir/merged" >&2
    exit 1
fi
if [[ -d "$state_dir/merged" ]] && mountpoint -q -- "$state_dir/merged"; then
    echo "Unmount the previous overlay first: $state_dir/merged" >&2
    exit 1
fi
for directory in upper work; do
    if [[ -L "$state_dir/$directory" ]]; then
        echo "Overlay directory must not be a symlink: $state_dir/$directory" >&2
        exit 1
    fi
    mkdir -p -- "$state_dir/$directory"
done
if mountpoint -q -- "$merged_dir"; then
    echo "Overlay mountpoint is already in use: $merged_dir" >&2
    exit 1
fi
if [[ -L "$merged_dir" || ( -e "$merged_dir" && ! -d "$merged_dir" ) ]]; then
    echo "Overlay mountpoint must be a directory, not a file or symlink: $merged_dir" >&2
    exit 1
fi
if [[ -d "$merged_dir" ]]; then
    shopt -s dotglob nullglob
    mountpoint_contents=("$merged_dir"/*)
    shopt -u dotglob nullglob
    if (( ${#mountpoint_contents[@]} )); then
        echo "Overlay mountpoint is not empty: $merged_dir" >&2
        exit 1
    fi
else
    mkdir -- "$merged_dir"
fi

mount_options="lowerdir=$extension_dir:$public_dir,upperdir=$state_dir/upper,workdir=$state_dir/work"
if [[ $EUID -eq 0 ]]; then
    mount -t overlay overlay -o "$mount_options" "$merged_dir"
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
    sudo -A mount -t overlay overlay -o "$mount_options" "$merged_dir"
fi
if ! mountpoint -q -- "$merged_dir"; then
    echo "Overlay mount did not become available: $merged_dir" >&2
    exit 1
fi
printf 'Overlay mounted at: %s\n' "$merged_dir"
