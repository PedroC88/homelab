#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
test_dir=$(mktemp -d)
fixture="$test_dir/Homelab"
extension="$test_dir/private extension"

cleanup() {
    rm -f -- "$fixture/proxmox/extend-repo.sh" "$fixture/proxmox/overlay.sh" "$fixture/proxmox/overlay-unmount.sh" "$fixture/.gitignore" \
        "$extension/.gitignore" "$extension/overlay.sh" "$extension/overlay-unmount.sh" "$extension/existing-file" \
        "$extension/proxmox/configure-proxmox-extension.yml" \
        "$extension/proxmox/ansible/playbooks/containers/.gitkeep" \
        "$extension/proxmox/ansible/playbooks/vms/.gitkeep" \
        "$extension/proxmox/ansible/variables/containers/.gitkeep" \
        "$extension/proxmox/ansible/variables/vms/.gitkeep" \
        "$test_dir/output"
    rmdir -- "$extension/proxmox/ansible/playbooks/containers" \
        "$extension/proxmox/ansible/playbooks/vms" \
        "$extension/proxmox/ansible/variables/containers" \
        "$extension/proxmox/ansible/variables/vms" \
        "$extension/proxmox/ansible/playbooks" "$extension/proxmox/ansible/variables" \
        "$extension/proxmox/ansible" "$extension/proxmox" "$extension" \
        "$fixture/proxmox" "$fixture" "$test_dir"
}
trap cleanup EXIT

mkdir -p -- "$fixture/proxmox"
cp -- "$repo_dir/proxmox/extend-repo.sh" "$fixture/proxmox/extend-repo.sh"
cp -- "$repo_dir/proxmox/overlay.sh" "$fixture/proxmox/overlay.sh"
cp -- "$repo_dir/proxmox/overlay-unmount.sh" "$fixture/proxmox/overlay-unmount.sh"
cp -- "$repo_dir/.gitignore" "$fixture/.gitignore"

cd /
bash "$fixture/proxmox/extend-repo.sh" "private extension"
cmp -- "$fixture/.gitignore" "$extension/.gitignore"
cmp -- <(tail -n +2 "$fixture/proxmox/overlay.sh") <(tail -n +3 "$extension/overlay.sh")
[[ -x "$extension/overlay.sh" ]]
cmp -- <(tail -n +2 "$fixture/proxmox/overlay-unmount.sh") <(tail -n +3 "$extension/overlay-unmount.sh")
[[ -x "$extension/overlay-unmount.sh" ]]
[[ ! -e "$extension/.git" ]]
[[ -f "$extension/proxmox/configure-proxmox-extension.yml" ]]
[[ ! -s "$extension/proxmox/configure-proxmox-extension.yml" ]]
for directory in \
    proxmox/ansible/playbooks/containers \
    proxmox/ansible/playbooks/vms \
    proxmox/ansible/variables/containers \
    proxmox/ansible/variables/vms; do
    [[ -f "$extension/$directory/.gitkeep" ]]
done

echo "keep" > "$extension/existing-file"
if bash "$fixture/proxmox/extend-repo.sh" "private extension" > "$test_dir/output" 2>&1; then
    echo "Existing extension directory was accepted." >&2
    exit 1
fi
[[ $(<"$extension/existing-file") == "keep" ]]

for invalid_name in "" "." ".." "../escape" "nested/name" "/absolute"; do
    if bash "$fixture/proxmox/extend-repo.sh" "$invalid_name" > "$test_dir/output" 2>&1; then
        echo "Invalid directory name was accepted: $invalid_name" >&2
        exit 1
    fi
done
if bash "$fixture/proxmox/extend-repo.sh" > "$test_dir/output" 2>&1 ||
    bash "$fixture/proxmox/extend-repo.sh" one two > "$test_dir/output" 2>&1; then
    echo "Invalid argument count was accepted." >&2
    exit 1
fi

echo "Extension skeleton tests passed."
