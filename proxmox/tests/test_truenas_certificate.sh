#!/usr/bin/env bash
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
PROXMOX_SERVER_IP=192.0.2.1
PROXMOX_SERVER_PORT=8006
source ./load-helper-functions.sh

test_dir=$(mktemp -d) || exit 1
trap 'rm -f -- "$test_dir/vms/trueNAS-variables.yml" "$test_dir/vms/windscribe-variables.yml" "$test_dir/rootCA.pem" "$test_dir/rootCA.key" "$test_dir/trueNAS.crt" "$test_dir/trueNAS.key" "$test_dir/output"; rmdir -- "$test_dir/vms" "$test_dir"' EXIT
mkdir -p "$test_dir/vms"
cp ansible/variables/vms/trueNAS-variables.yml "$test_dir/vms/trueNAS-variables.yml"
cp ansible/variables/vms/windscribe-variables.yml "$test_dir/vms/windscribe-variables.yml"

ansible_vars_relative_path=$test_dir
SSL_CERTIFICATES_PATH=$test_dir
PROXMOX_NETWORK_SUBNET=192.0.2
secret_args=()

generate-ssh-key() { echo "TEST_SSH_KEY"; }
generate-self-signed-ssl-certificate() { echo "TEST_GENERATE $1 $2 $3"; }
install-self-signed-ssl-certificate() { echo "TEST_INSTALL"; return 1; }
ansible-playbook() { echo "TEST_ANSIBLE $*"; }
mkdir() { :; }
cp() { :; }

if deploy-vm trueNAS > "$test_dir/output" 2>&1; then
    echo "Missing root CA was not rejected" >&2
    exit 1
fi
if grep -qE 'TEST_GENERATE|TEST_SSH_KEY|TEST_ANSIBLE' "$test_dir/output"; then
    echo "Deployment started despite missing root CA" >&2
    exit 1
fi
printf 'CA\n' > "$test_dir/rootCA.pem"
printf 'CA key\n' > "$test_dir/rootCA.key"
deploy-vm trueNAS > "$test_dir/output" || exit 1
grep -qF "TEST_GENERATE $test_dir trueNAS 192.0.2.100" "$test_dir/output" || exit 1
grep -qF "TEST_ANSIBLE" "$test_dir/output" || exit 1
if grep -qE 'TEST_INSTALL|trueNAS-setup.yml' "$test_dir/output"; then
    echo "Unexpected certificate installation or VM setup" >&2
    exit 1
fi
[[ $vm_id == 100 ]] || exit 1

printf 'existing certificate\n' > "$test_dir/trueNAS.crt"
deploy-vm trueNAS > "$test_dir/output" || exit 1
if grep -qF "TEST_GENERATE" "$test_dir/output"; then
    echo "Existing certificate was overwritten" >&2
    exit 1
fi
[[ $(<"$test_dir/trueNAS.crt") == "existing certificate" ]] || exit 1
rm -f -- "$test_dir/trueNAS.crt"
printf 'existing key\n' > "$test_dir/trueNAS.key"
deploy-vm trueNAS > "$test_dir/output" || exit 1
if grep -qF "TEST_GENERATE" "$test_dir/output"; then
    echo "Existing key was overwritten" >&2
    exit 1
fi
rm -f -- "$test_dir/trueNAS.key"

deploy-vm windscribe true > "$test_dir/output" || exit 1
if grep -qF "TEST_GENERATE" "$test_dir/output"; then
    echo "Certificate generated without opting in" >&2
    exit 1
fi
grep -qF "windscribe-setup.yml" "$test_dir/output" || exit 1

printf '\nvm_generate_ssl_certificate: false\n' >> "$test_dir/vms/windscribe-variables.yml"
deploy-vm windscribe > "$test_dir/output" || exit 1
if grep -qF "TEST_GENERATE" "$test_dir/output"; then
    echo "Certificate generated with opt-in disabled" >&2
    exit 1
fi
sed -i 's/^vm_generate_ssl_certificate: false$/vm_generate_ssl_certificate: true/' "$test_dir/vms/windscribe-variables.yml"
deploy-vm windscribe > "$test_dir/output" || exit 1
grep -qF "TEST_GENERATE $test_dir windscribe 192.0.2.106" "$test_dir/output" || exit 1

sed -i 's/^vm_id: 100$/vm_id: invalid/' "$test_dir/vms/trueNAS-variables.yml"
if deploy-vm trueNAS > "$test_dir/output" 2>&1; then
    echo "Invalid VM ID was not rejected" >&2
    exit 1
fi
if grep -qE 'TEST_GENERATE|TEST_SSH_KEY|TEST_ANSIBLE' "$test_dir/output"; then
    echo "Deployment started despite invalid VM ID" >&2
    exit 1
fi
sed -i 's/^vm_id: invalid$/vm_id: 100/; s/^vm_generate_ssl_certificate: true$/vm_generate_ssl_certificate: invalid/' "$test_dir/vms/trueNAS-variables.yml"
if deploy-vm trueNAS > "$test_dir/output" 2>&1; then
    echo "Invalid VM certificate setting was not rejected" >&2
    exit 1
fi

sed -i 's/^vm_generate_ssl_certificate: invalid$/vm_generate_ssl_certificate: true/' "$test_dir/vms/trueNAS-variables.yml"
generate-self-signed-ssl-certificate() { echo "TEST_GENERATE_FAILURE"; return 1; }
if deploy-vm trueNAS > "$test_dir/output" 2>&1; then
    echo "Certificate generation failure was not propagated" >&2
    exit 1
fi
if grep -qE 'TEST_SSH_KEY|TEST_ANSIBLE' "$test_dir/output"; then
    echo "Deployment started despite certificate generation failure" >&2
    exit 1
fi
echo "VM certificate tests passed."
