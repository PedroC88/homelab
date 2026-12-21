#!/usr/bin/env bash
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
PROXMOX_SERVER_IP=192.0.2.1
PROXMOX_SERVER_PORT=8006
source ./load-helper-functions.sh

ansible-playbook() { :; }
mkdir() { :; }
chmod() { :; }
secret_args=()

check_deployment() (
    local name=$1 expected_leaf=$2 expected_ca=$3 output container_id
    container_id=$(grep -oP 'container_id: \K\d+' "$ansible_vars_relative_path/containers/$name-variables.yml")
    generate-self-signed-ssl-certificate() { echo "TEST_GENERATE $2"; }
    install-self-signed-ssl-certificate() {
        echo "TEST_INSTALL_LEAF $2"
        if [[ $7 == true ]]; then echo "TEST_INSTALL_CA $4"; fi
    }
    install-root-ca-certificate() { echo "TEST_INSTALL_CA $2"; }

    output=$(deploy-container "$name") || {
        echo "Deployment failed for $name" >&2
        return 1
    }
    if [[ $expected_leaf == true ]]; then
        [[ $output == *"TEST_GENERATE $name"* && $output == *"TEST_INSTALL_LEAF $name"* ]] || {
            echo "Expected leaf generation and installation for $name" >&2
            return 1
        }
    elif [[ $output == *"TEST_GENERATE "* || $output == *"TEST_INSTALL_LEAF "* ]]; then
        echo "Unexpected leaf generation or installation for $name" >&2
        return 1
    fi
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
for name in ai openrgb monitor gethomepage torrents plex firefly_integrator; do
    check_deployment "$name" false false || exit 1
done
for name in arr nginx; do
    check_deployment "$name" false true || exit 1
done
check_deployment cloudflare true true || exit 1
for name in charter_nextcloud chartin_sites firefly n8n paperless_ngx pbs; do
    check_deployment "$name" true false || exit 1
done

(
    generate-self-signed-ssl-certificate() { :; }
    install-self-signed-ssl-certificate() { :; }
    install-root-ca-certificate() { return 1; }
    if deploy-container arr >/dev/null 2>&1; then
        echo "Root CA installation failure was not propagated" >&2
        exit 1
    fi
) || exit 1

ca_dir=$(mktemp -d) || exit 1
trap 'rm -f -- "$ca_dir/rootCA.crt" "$ca_dir/containers/ai-variables.yml"; rmdir -- "$ca_dir/containers" 2>/dev/null || :; rmdir -- "$ca_dir"' EXIT
command mkdir -p "$ca_dir/containers"
cp ansible/variables/containers/ai-variables.yml "$ca_dir/containers/ai-variables.yml"
printf '\ncontainer_generate_ssl_certificate: false\n' >> "$ca_dir/containers/ai-variables.yml"
(
    ansible_vars_relative_path=$ca_dir
    check_deployment ai false false
) || exit 1
sed -i 's/^container_generate_ssl_certificate: false$/container_generate_ssl_certificate:/' \
    "$ca_dir/containers/ai-variables.yml"
(
    ansible_vars_relative_path=$ca_dir
    if deploy-container ai >/dev/null 2>&1; then
        echo "Invalid certificate setting was not rejected" >&2
        exit 1
    fi
) || exit 1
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
