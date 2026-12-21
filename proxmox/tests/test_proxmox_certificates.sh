#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.." || exit 1
test_dir=$(mktemp -d)
cleanup() {
    rm -f -- "$test_dir/global-helpers.sh" "$test_dir/proxmox/configure-proxmox.sh" \
        "$test_dir/proxmox/load-helper-functions.sh" "$test_dir/proxmox/load-deployments.py" \
        "$test_dir/proxmox/configure-proxmox.yml" \
        "$test_dir/proxmox/configure-proxmox-extension.yml" \
        "$test_dir/proxmox/ansible/variables/proxmox-infrastructure.yml" \
        "$test_dir/proxmox/ansible/variables/secrets.yml"
    rmdir -- "$test_dir/proxmox/ansible/variables" "$test_dir/proxmox/ansible" \
        "$test_dir/proxmox/tmp" "$test_dir/proxmox" "$test_dir/tmp/ssl_certs" \
        "$test_dir/tmp/ssh_keys" "$test_dir/tmp" "$test_dir"
}
trap cleanup EXIT

mkdir -p "$test_dir/proxmox/ansible/variables"
cp global-helpers.sh "$test_dir/global-helpers.sh"
cp proxmox/configure-proxmox.sh proxmox/load-helper-functions.sh proxmox/load-deployments.py "$test_dir/proxmox/"
printf '\n' >> "$test_dir/proxmox/load-helper-functions.sh"
cat >> "$test_dir/proxmox/load-helper-functions.sh" <<'EOF'
ansible-playbook() { :; }
generate-self-signed-root-ssl-certificate() { :; }
generate-self-signed-ssl-certificate() { echo "GENERATE $2 $3"; }
install-self-signed-ssl-certificate() { echo "INSTALL $2 $6"; }
ssh() { :; }
curl() { return 1; }
EOF
cat > "$test_dir/proxmox/configure-proxmox.yml" <<'EOF'
skipSilently: yes
generateProxmoxSslCert: yes
EOF
cat > "$test_dir/proxmox/ansible/variables/proxmox-infrastructure.yml" <<'EOF'
proxmox_network_subnet: "192.0.2"
proxmox_server_ip: "192.0.2.1"
proxmox_server_port: "8006"
proxmox_node: "pve-test"
EOF
: > "$test_dir/proxmox/ansible/variables/secrets.yml"

output=$(cd "$test_dir/proxmox" && bash ./configure-proxmox.sh 2>&1) || :
[[ "$output" == *"GENERATE pve-test 192.0.2.1"* ]]
[[ "$output" == *"INSTALL pve-test $test_dir/tmp/ssh_keys/proxmox_id_ed25519"* ]]

printf 'generateProxmoxSslCert: no\n' > "$test_dir/proxmox/configure-proxmox-extension.yml"
output=$(cd "$test_dir/proxmox" && bash ./configure-proxmox.sh 2>&1) || :
[[ "$output" != *"GENERATE "* ]]

sed -i 's/^generateProxmoxSslCert: yes/generateProxmoxSslCert: no/' "$test_dir/proxmox/configure-proxmox.yml"
printf 'generateProxmoxSslCert: yes\n' > "$test_dir/proxmox/configure-proxmox-extension.yml"
output=$(cd "$test_dir/proxmox" && bash ./configure-proxmox.sh 2>&1) || :
[[ "$output" == *"GENERATE pve-test 192.0.2.1"* ]]

sed -i 's/^generateProxmoxSslCert: no/generateProxmoxSslCert: yes/' "$test_dir/proxmox/configure-proxmox.yml"
: > "$test_dir/proxmox/configure-proxmox-extension.yml"
output=$(cd "$test_dir/proxmox" && bash ./configure-proxmox.sh 2>&1) || :
[[ "$output" == *"GENERATE pve-test 192.0.2.1"* ]]

rm -- "$test_dir/proxmox/configure-proxmox-extension.yml"
mkdir -- "$test_dir/proxmox/configure-proxmox-extension.yml"
if output=$(cd "$test_dir/proxmox" && bash ./configure-proxmox.sh 2>&1); then
    echo "An invalid extension settings file was accepted." >&2
    exit 1
fi
[[ "$output" == *"is not a readable file"* ]]
[[ "$output" != *"GENERATE "* ]]
rmdir -- "$test_dir/proxmox/configure-proxmox-extension.yml"

sed -i '/^proxmox_node:/d' "$test_dir/proxmox/ansible/variables/proxmox-infrastructure.yml"
if output=$(cd "$test_dir/proxmox" && bash ./configure-proxmox.sh 2>&1); then
    echo "Missing node name was not rejected." >&2
    exit 1
fi
[[ "$output" == *"Proxmox node name is missing"* ]]
[[ "$output" != *"GENERATE "* ]]

printf 'proxmox_node: "pve-test"\n' >> "$test_dir/proxmox/ansible/variables/proxmox-infrastructure.yml"
printf 'generate-self-signed-ssl-certificate() { return 1; }\n' >> "$test_dir/proxmox/load-helper-functions.sh"
if output=$(cd "$test_dir/proxmox" && bash ./configure-proxmox.sh 2>&1); then
    echo "Certificate generation failure was not propagated." >&2
    exit 1
fi
[[ "$output" == *"Failed to generate the SSL certificate for pve-test"* ]]
[[ "$output" != *"INSTALL "* ]]

printf 'generate-self-signed-root-ssl-certificate() { return 1; }\ngenerate-self-signed-ssl-certificate() { echo "GENERATE"; }\n' >> "$test_dir/proxmox/load-helper-functions.sh"
if output=$(cd "$test_dir/proxmox" && bash ./configure-proxmox.sh 2>&1); then
    echo "Root CA generation failure was not propagated." >&2
    exit 1
fi
[[ "$output" == *"Failed to generate or reuse the root CA"* ]]
[[ "$output" != *"GENERATE"* ]]

echo "Proxmox certificate naming tests passed."
