#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
test_dir=$(mktemp -d)
public="$test_dir/custom public 'checkout'"
extension="$test_dir/private extension"
state="$extension.overlay"
merged="$test_dir/custom public 'checkout'-extended-private extension"

cleanup() {
    rm -f -- "$public/proxmox/configure-proxmox.sh" "$public/proxmox/extend-repo.sh" \
        "$public/proxmox/overlay.sh" "$public/proxmox/overlay-unmount.sh" "$public/.gitignore" "$extension/.gitignore" \
        "$test_dir/.another-public/proxmox/configure-proxmox.sh" \
        "$test_dir/.another-public/proxmox/extend-repo.sh" "$extension/overlay.sh" "$extension/overlay-unmount.sh" \
        "$extension/proxmox/configure-proxmox-extension.yml" \
        "$extension/proxmox/ansible/playbooks/containers/.gitkeep" \
        "$extension/proxmox/ansible/playbooks/vms/.gitkeep" \
        "$extension/proxmox/ansible/variables/containers/.gitkeep" \
        "$extension/proxmox/ansible/variables/vms/.gitkeep" \
        "$test_dir/bad,name/overlay.sh" \
        "$test_dir/bin/mount" "$test_dir/bin/mountpoint" "$test_dir/bin/findmnt" "$test_dir/bin/umount" "$test_dir/bin/sudo" \
        "$test_dir/bin/systemd-ask-password" "$test_dir/askpass" \
        "$test_dir/mounted" "$test_dir/old-mounted" "$test_dir/arguments" "$test_dir/output" \
        "$merged/.existing" \
        "$state/.homelab-overlay" "$state/upper/preserved"
    rmdir -- "$state/upper" "$state/work" "$state/merged" "$state" "$merged" \
        "$public/proxmox" "$public" "$test_dir/.another-public/proxmox" \
        "$test_dir/.another-public" "$extension/proxmox/ansible/playbooks/containers" \
        "$extension/proxmox/ansible/playbooks/vms" "$extension/proxmox/ansible/variables/containers" \
        "$extension/proxmox/ansible/variables/vms" "$extension/proxmox/ansible/playbooks" \
        "$extension/proxmox/ansible/variables" "$extension/proxmox/ansible" "$extension/proxmox" \
        "$extension" "$test_dir/bad,name" "$test_dir/bin" "$test_dir"
}
trap cleanup EXIT

mkdir -p -- "$public/proxmox" "$test_dir/.another-public/proxmox" "$test_dir/bad,name" "$test_dir/bin"
touch -- "$public/proxmox/configure-proxmox.sh" "$public/.gitignore" \
    "$test_dir/.another-public/proxmox/configure-proxmox.sh" \
    "$test_dir/.another-public/proxmox/extend-repo.sh"
cp -- "$repo_dir/proxmox/extend-repo.sh" "$repo_dir/proxmox/overlay.sh" "$repo_dir/proxmox/overlay-unmount.sh" "$public/proxmox/"
bash "$public/proxmox/extend-repo.sh" "private extension" >/dev/null
cp -- "$extension/overlay.sh" "$test_dir/bad,name/overlay.sh"
cat > "$test_dir/bin/mountpoint" <<'EOF'
#!/usr/bin/env bash
if [[ ${@: -1} == "$TEST_OLD_MERGED" ]]; then
    [[ -f "$TEST_OLD_MOUNTED" ]]
else
    [[ -f "$TEST_MOUNTED" ]]
fi
EOF
cat > "$test_dir/bin/mount" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$TEST_ARGUMENTS"
if [[ ${TEST_FAIL_MOUNT:-no} == yes ]]; then
    echo "Simulated mount failure" >&2
    exit 1
fi
touch -- "$TEST_MOUNTED"
EOF
cat > "$test_dir/bin/sudo" <<'EOF'
#!/usr/bin/env bash
[[ $1 == -A ]] || exit 1
printf '%s\n' "${SUDO_ASKPASS:-}" > "$TEST_ASKPASS"
if [[ ${TEST_FAIL_SUDO:-no} == yes ]]; then
    echo "Simulated sudo failure" >&2
    exit 1
fi
shift
exec "$@"
EOF
cat > "$test_dir/bin/findmnt" <<'EOF'
#!/usr/bin/env bash
case "$3" in
    FSTYPE) printf '%s\n' "${TEST_FILESYSTEM:-overlay}" ;;
    OPTIONS) printf '%s\n' "${TEST_OPTIONS:-rw,lowerdir=$TEST_EXTENSION:$TEST_PUBLIC,upperdir=$TEST_STATE/upper,workdir=$TEST_STATE/work}" ;;
    *) exit 1 ;;
esac
EOF
cat > "$test_dir/bin/umount" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$TEST_ARGUMENTS"
if [[ ${TEST_FAIL_UMOUNT:-no} == yes ]]; then
    echo "Simulated unmount failure" >&2
    exit 1
fi
if [[ ${TEST_STILL_MOUNTED:-no} != yes ]]; then
    if [[ ${@: -1} == "$TEST_OLD_MERGED" ]]; then
        rm -- "$TEST_OLD_MOUNTED"
    else
        rm -- "$TEST_MOUNTED"
    fi
fi
EOF
cat > "$test_dir/bin/systemd-ask-password" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x -- "$test_dir/bin/mount" "$test_dir/bin/mountpoint" "$test_dir/bin/findmnt" "$test_dir/bin/umount" "$test_dir/bin/sudo" \
    "$test_dir/bin/systemd-ask-password"
export PATH="$test_dir/bin:$PATH"
export TEST_MOUNTED="$test_dir/mounted" TEST_ARGUMENTS="$test_dir/arguments"
export TEST_OLD_MOUNTED="$test_dir/old-mounted" TEST_OLD_MERGED="$state/merged"
export TEST_EXTENSION="$extension" TEST_PUBLIC="$public" TEST_STATE="$state"
export TEST_ASKPASS="$test_dir/askpass"
export SUDO_ASKPASS="$test_dir/custom-askpass"

output=$(cd / && bash "$extension/overlay.sh")
[[ "$output" == "Overlay mounted at: $merged" ]]
[[ -f "$state/.homelab-overlay" ]]
[[ $(stat -c '%a' "$state") == 700 ]]
grep -Fx -- "lowerdir=$extension:$public,upperdir=$state/upper,workdir=$state/work" "$test_dir/arguments" >/dev/null
grep -Fx -- "$merged" "$test_dir/arguments" >/dev/null
if [[ $EUID -ne 0 ]]; then
    [[ $(<"$test_dir/askpass") == "$test_dir/custom-askpass" ]]
fi

if bash "$extension/overlay.sh" "$public" > "$test_dir/output" 2>&1; then
    echo "An overlay argument was accepted." >&2
    exit 1
fi
grep -qF "no arguments" "$test_dir/output"
if bash "$extension/overlay.sh" > "$test_dir/output" 2>&1; then
    echo "An occupied mountpoint was accepted." >&2
    exit 1
fi
grep -qF "already in use" "$test_dir/output"

rm -- "$test_dir/mounted" "$test_dir/arguments"
mkdir -- "$state/merged"
touch -- "$test_dir/old-mounted"
if bash "$extension/overlay.sh" > "$test_dir/output" 2>&1; then
    echo "An active old mountpoint was accepted." >&2
    exit 1
fi
grep -qF "Unmount the previous overlay first" "$test_dir/output"
[[ ! -e "$test_dir/arguments" ]]
rm -- "$test_dir/old-mounted"
touch -- "$merged/.existing"
if bash "$extension/overlay.sh" > "$test_dir/output" 2>&1; then
    echo "A nonempty mountpoint was accepted." >&2
    exit 1
fi
grep -qF "Overlay mountpoint is not empty" "$test_dir/output"
rm -- "$merged/.existing"
if [[ $EUID -ne 0 ]]; then
    if env -u SUDO_ASKPASS bash "$extension/overlay.sh" </dev/null > "$test_dir/output" 2>&1; then
        echo "A noninteractive run without askpass was accepted." >&2
        exit 1
    fi
    grep -qF "Set SUDO_ASKPASS" "$test_dir/output"
    [[ ! -e "$test_dir/arguments" ]]

    printf -v terminal_command 'env -u SUDO_ASKPASS bash %q' "$extension/overlay.sh"
    script -q -e -c "$terminal_command" /dev/null > "$test_dir/output"
    [[ $(<"$test_dir/askpass") == "$test_dir/bin/systemd-ask-password" ]]
    [[ -f "$test_dir/mounted" ]]
    rm -- "$test_dir/mounted" "$test_dir/arguments"
fi
if TEST_FAIL_MOUNT=yes bash "$extension/overlay.sh" > "$test_dir/output" 2>&1; then
    echo "A failed mount was accepted." >&2
    exit 1
fi
[[ ! -e "$test_dir/mounted" ]]
grep -qF "Simulated mount failure" "$test_dir/output"

if bash "$test_dir/bad,name/overlay.sh" > "$test_dir/output" 2>&1; then
    echo "An unsafe overlay path was accepted." >&2
    exit 1
fi
[[ ! -e "$test_dir/bad,name.overlay" ]]

rm -- "$test_dir/arguments"
mv -- "$public" "$test_dir/moved-public"
if bash "$extension/overlay.sh" > "$test_dir/output" 2>&1; then
    mv -- "$test_dir/moved-public" "$public"
    echo "A missing public repository was accepted." >&2
    exit 1
fi
mv -- "$test_dir/moved-public" "$public"
grep -qF "Public repository directory not found" "$test_dir/output"
[[ ! -e "$test_dir/arguments" ]]

if bash "$extension/overlay-unmount.sh" > "$test_dir/output" 2>&1; then
    echo "Unmount without a mount was accepted." >&2
    exit 1
fi
grep -qF "No overlay is mounted" "$test_dir/output"
if bash "$extension/overlay-unmount.sh" argument > "$test_dir/output" 2>&1; then
    echo "An unmount argument was accepted." >&2
    exit 1
fi
touch -- "$test_dir/mounted" "$test_dir/old-mounted" "$state/upper/preserved"
if bash "$extension/overlay-unmount.sh" > "$test_dir/output" 2>&1; then
    echo "Two occupied mountpoints were accepted." >&2
    exit 1
fi
grep -qF "Both overlay mountpoints" "$test_dir/output"
rm -- "$test_dir/old-mounted"
for bad in filesystem options; do
    if [[ "$bad" == filesystem ]]; then
        export TEST_FILESYSTEM=ext4
    else
        export TEST_OPTIONS="rw,lowerdir=$extension:$public,upperdir=/other,workdir=$state/work"
    fi
    if bash "$extension/overlay-unmount.sh" > "$test_dir/output" 2>&1; then
        echo "An unrelated $bad was accepted." >&2
        exit 1
    fi
    grep -qF "Refusing to unmount" "$test_dir/output"
    unset TEST_FILESYSTEM TEST_OPTIONS
done
[[ ! -e "$test_dir/arguments" ]]
if [[ $EUID -ne 0 ]]; then
    if env -u SUDO_ASKPASS bash "$extension/overlay-unmount.sh" </dev/null > "$test_dir/output" 2>&1; then
        echo "A noninteractive unmount without askpass was accepted." >&2
        exit 1
    fi
    grep -qF "Set SUDO_ASKPASS" "$test_dir/output"
    if TEST_FAIL_SUDO=yes bash "$extension/overlay-unmount.sh" > "$test_dir/output" 2>&1; then
        echo "A failed sudo unmount was accepted." >&2
        exit 1
    fi
    grep -qF "Simulated sudo failure" "$test_dir/output"
    [[ ! -e "$test_dir/arguments" ]]
fi
if TEST_FAIL_UMOUNT=yes bash "$extension/overlay-unmount.sh" > "$test_dir/output" 2>&1; then
    echo "A failed unmount was accepted." >&2
    exit 1
fi
grep -qF "Simulated unmount failure" "$test_dir/output"
if TEST_STILL_MOUNTED=yes bash "$extension/overlay-unmount.sh" > "$test_dir/output" 2>&1; then
    echo "A mount remaining after unmount was accepted." >&2
    exit 1
fi
grep -qF "Overlay is still mounted" "$test_dir/output"
output=$(bash "$extension/overlay-unmount.sh")
[[ "$output" == "Overlay unmounted: $merged" ]]
[[ -f "$state/upper/preserved" ]]
touch -- "$test_dir/old-mounted"
output=$(bash "$extension/overlay-unmount.sh")
[[ "$output" == "Overlay unmounted: $state/merged" ]]
[[ -f "$state/upper/preserved" ]]
rm -- "$test_dir/arguments"

rm -- "$state/.homelab-overlay"
if bash "$extension/overlay.sh" > "$test_dir/output" 2>&1; then
    echo "An unmanaged state directory was accepted." >&2
    exit 1
fi
grep -qF "unmanaged overlay directory" "$test_dir/output"
[[ ! -e "$test_dir/arguments" ]]

echo "Overlay launcher tests passed."
