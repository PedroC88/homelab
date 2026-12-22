#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || -z ${1:-} || $1 == "." || $1 == ".." || $1 == */* ]]; then
    echo "Usage: $0 <directory-name>" >&2
    echo "The name must be a single directory name next to the repository." >&2
    exit 1
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
repo_dir=$(cd -- "$script_dir/.." && pwd -P)
extension_dir="$(dirname -- "$repo_dir")/$1"

if ! mkdir -- "$extension_dir"; then
    echo "Could not create extension directory: $extension_dir" >&2
    exit 1
fi

cp -- "$repo_dir/.gitignore" "$extension_dir/.gitignore"
for script in overlay.sh overlay-unmount.sh; do
    {
        printf '#!/usr/bin/env bash\npublic_repository=%q\n' "$repo_dir"
        tail -n +2 -- "$script_dir/$script"
    } > "$extension_dir/$script"
    chmod 755 -- "$extension_dir/$script"
done

for directory in \
    proxmox/ansible/playbooks/containers \
    proxmox/ansible/playbooks/vms \
    proxmox/ansible/playbooks/proxmox/firewalls-extension \
    proxmox/ansible/playbooks/proxmox/updates-extension \
    proxmox/ansible/variables/containers \
    proxmox/ansible/variables/vms; do
    mkdir -p -- "$extension_dir/$directory"
    touch -- "$extension_dir/$directory/.gitkeep"
done

touch -- "$extension_dir/proxmox/configure-proxmox-extension.yml"

cat > "$extension_dir/proxmox/ansible/variables/secrets-extension.example.yml" <<'EOF'
# Copy this file to secrets-extension.yml in this directory and run chmod 600 on it.
# Add extension secret variables and their values to that ignored file; never commit it.
{}
EOF

cat > "$extension_dir/proxmox/ansible/variables/deploy-firewall-extension.yml" <<'EOF'
# Add extension firewall enable flags here, defaulting to false.
{}
EOF
cat > "$extension_dir/proxmox/ansible/variables/update-services-extension.yml" <<'EOF'
# Add extension update enable flags here, defaulting to false.
{}
EOF
cat > "$extension_dir/proxmox/ansible/playbooks/proxmox/deploy-firewall-extension-pre.yml" <<'EOF'
# Add optional preparation tasks for base firewall rules here.
[]
EOF
cat > "$extension_dir/proxmox/ansible/playbooks/proxmox/update-services-extension-preflight.yml" <<'EOF'
# Add optional validation tasks to run before any updates here.
[]
EOF

echo "Extension directory created: $extension_dir"
echo "Initialize and push its Git repository separately."
