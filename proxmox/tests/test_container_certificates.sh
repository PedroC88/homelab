#!/usr/bin/env bash
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
PROXMOX_SERVER_IP=192.0.2.1
PROXMOX_SERVER_PORT=8006
source ./load-helper-functions.sh

ansible-playbook() {
    if [[ ${TEST_SSH_SETUP_FAILURE:-false} == true && $* == *configure-container-ssh.yml* ]]; then
        return 1
    fi
}
mkdir() { :; }
chmod() { :; }
secret_args=()

check_deployment() (
    local name=$1 expected_ca=$2 output container_id
    container_id=$(grep -oP 'container_id: \K\d+' "$ansible_vars_relative_path/containers/$name-variables.yml")
    install-root-ca-certificate() { echo "TEST_INSTALL_CA $2"; }

    output=$(deploy-container "$name") || {
        echo "Deployment failed for $name" >&2
        return 1
    }
    if [[ $expected_ca == true ]]; then
        [[ $output == *"TEST_INSTALL_CA ${PROXMOX_NETWORK_SUBNET}.${container_id}"* ]] || {
            echo "Expected root CA installation for $name" >&2
            return 1
        }
    elif [[ $output == *"TEST_INSTALL_CA "* ]]; then
        echo "Unexpected root CA installation for $name" >&2
        return 1
    fi
)

PROXMOX_NETWORK_SUBNET=192.0.2
for name in ai openrgb gethomepage plex firefly_integrator firefly monitor torrents n8n paperless_ngx pbs; do
    check_deployment "$name" false || exit 1
done
for name in chartin_sites charter_nextcloud; do
    if [[ -f "$ansible_vars_relative_path/containers/$name-variables.yml" ]]; then
        check_deployment "$name" false || exit 1
    fi
done
for name in arr nginx cloudflare; do
    check_deployment "$name" true || exit 1
done
(
    install-root-ca-certificate() { echo "TEST_INSTALL_CA"; }
    if output=$(TEST_SSH_SETUP_FAILURE=true deploy-container cloudflare 2>&1); then
        echo "SSH setup failure was not propagated" >&2
        exit 1
    fi
    if [[ $output == *"TEST_INSTALL_CA"* ]]; then
        echo "Root CA installation ran after SSH setup failed" >&2
        exit 1
    fi
) || exit 1

(
    install-root-ca-certificate() { return 1; }
    if deploy-container arr >/dev/null 2>&1; then
        echo "Root CA installation failure was not propagated" >&2
        exit 1
    fi
) || exit 1

ca_dir=$(mktemp -d) || exit 1
trap 'rm -f -- "$ca_dir/rootCA.crt"; rmdir -- "$ca_dir"' EXIT
printf 'test CA\n' > "$ca_dir/rootCA.crt"
ssh() {
    local input remote arg
    for arg in "$@"; do remote=$arg; done
    bash -n <<< "$remote" || return 1
    input=$(cat)
    [[ $* == *"root@192.0.2.113"* && $input == "test CA" ]] || return 1
    return "${TEST_SSH_STATUS:-0}"
}
install-root-ca-certificate "$ca_dir" 192.0.2.113 test-key || exit 1
if TEST_SSH_STATUS=1 install-root-ca-certificate "$ca_dir" 192.0.2.113 test-key; then
    echo "SSH failure was not propagated" >&2
    exit 1
fi
rm -f -- "$ca_dir/rootCA.crt"
if install-root-ca-certificate "$ca_dir" 192.0.2.113 test-key 2>/dev/null; then
    echo "Missing CA file was not rejected" >&2
    exit 1
fi
echo "Container certificate tests passed."
