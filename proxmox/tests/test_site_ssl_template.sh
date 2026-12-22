#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.." || exit 1
test_dir=$(mktemp -d)
fixture="$test_dir/proxmox"
cert_dir="$test_dir/tmp/ssl_certs"
templates="$fixture/ansible/variables/templates"
cleanup() {
    for name in firefly chartin_sites chartin_sites-umami monitor torrents paperless_ngx n8n pbs; do
        rm -f -- "$cert_dir/$name.crt" "$cert_dir/$name.key"
    done
    rm -f -- "$cert_dir/rootCA.crt" "$cert_dir/rootCA.pem" "$cert_dir/rootCA.key" \
        "$cert_dir/rootCA.srl" "$test_dir/global-helpers.sh" "$test_dir/playbook.yml" \
        "$test_dir/failure-output" "$fixture/load-helper-functions.sh" \
        "$fixture/ansible/variables/proxmox-infrastructure.yml" \
        "$templates/generate-site-ssl-certificates.sh.j2"
    rmdir -- "$templates" "$fixture/ansible/variables" "$fixture/ansible" \
        "$fixture/tmp" "$fixture" "$cert_dir" "$test_dir/tmp/ssh_keys" \
        "$test_dir/tmp" "$test_dir"
}
trap cleanup EXIT

mkdir -p "$templates" "$fixture/tmp" "$cert_dir" "$test_dir/tmp/ssh_keys"
cp ../global-helpers.sh "$test_dir/global-helpers.sh"
cp load-helper-functions.sh "$fixture/load-helper-functions.sh"
cp ansible/variables/proxmox-infrastructure.yml "$fixture/ansible/variables/proxmox-infrastructure.yml"
cp ansible/variables/templates/generate-site-ssl-certificates.sh.j2 "$templates/"
printf '\n' >> "$fixture/load-helper-functions.sh"
cat >> "$fixture/load-helper-functions.sh" <<'EOF'
install-self-signed-ssl-certificate() {
    printf 'TEST_INSTALL %s %s %s %s %s\n' "$2" "$3" "$4" "$5" "$6"
    [[ ${TEST_INSTALL_FAILURE:-false} != true ]]
}
EOF

cat > "$test_dir/playbook.yml" <<'EOF'
- hosts: localhost
  gather_facts: false
  tasks:
EOF
awk '
    /^    - name: / {
        if (copying) exit
        if ($0 == "    - name: Generating and installing requested SSL certificates") copying = 1
    }
    copying { print }
' ansible/playbooks/containers/configure-container-ssh.yml >> "$test_dir/playbook.yml"
cat >> "$test_dir/playbook.yml" <<'EOF'
    - ansible.builtin.debug:
        var: container_ssl_certificate_result.stdout
      when: container_ssl_certificate_result is not skipped
EOF

run_service() {
    local service=$1
    shift
    ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, -c local "$test_dir/playbook.yml" \
        -e "@$PWD/ansible/variables/proxmox-infrastructure.yml" \
        -e "@$PWD/ansible/variables/containers/$service-variables.yml" \
        -e "ssl_certs_dir=$cert_dir" \
        -e "ssh_keys_dir=$test_dir/tmp/ssh_keys" \
        -e "variable_templates_dir=$templates" \
        -e "public_domain_name_chartin=example.test" "$@"
}

output=$(run_service ai)
[[ $output == *"skipping: [localhost]"* ]]
[[ -z $(find "$cert_dir" -maxdepth 1 -type f -print -quit) ]]
output=$(run_service ai -e '{"site_ssl_certificates": false}')
[[ $output == *"skipping: [localhost]"* ]]
[[ -z $(find "$cert_dir" -maxdepth 1 -type f -print -quit) ]]
output=$(run_service cloudflare)
[[ $output == *"skipping: [localhost]"* ]]
[[ -z $(find "$cert_dir" -maxdepth 1 -type f -print -quit) ]]

output=$(run_service firefly)
[[ $output == *"Generated site SSL certificate for firefly."* && $output != *"TEST_INSTALL"* ]]
openssl verify -CAfile "$cert_dir/rootCA.pem" -verify_hostname firefly.example.test "$cert_dir/firefly.crt" >/dev/null
firefly_hash=$(sha256sum "$cert_dir/firefly.crt" "$cert_dir/firefly.key")
output=$(run_service firefly)
[[ $output == *"Reusing site SSL certificate for firefly."* ]]
[[ $(sha256sum "$cert_dir/firefly.crt" "$cert_dir/firefly.key") == "$firefly_hash" ]]

if [[ -f ansible/variables/containers/chartin_sites-variables.yml ]]; then
    output=$(run_service chartin_sites)
    [[ $output == *"Generated site SSL certificate for chartin_sites."* ]]
    [[ $output == *"Generated site SSL certificate for chartin_sites-umami."* && $output != *"TEST_INSTALL"* ]]
    openssl verify -CAfile "$cert_dir/rootCA.pem" -verify_hostname analytics.corredorescharter.com "$cert_dir/chartin_sites-umami.crt" >/dev/null
fi

for service in monitor torrents paperless_ngx n8n pbs; do
    container_id=$(sed -nE 's/^container_id: *([0-9]+).*/\1/p' "ansible/variables/containers/$service-variables.yml")
    case "$service" in
        monitor|pbs) home=/home/pedro ;;
        torrents) home=/var/lib/qbittorrent ;;
        paperless_ngx) home=/var/lib/paperless ;;
        n8n) home=/var/lib/n8n ;;
    esac
    output=$(run_service "$service")
    [[ $output == *"TEST_INSTALL $service root 192.168.4.$container_id $home/.ssl $test_dir/tmp/ssh_keys/${service}_id_ed25519"* ]]
    openssl verify -CAfile "$cert_dir/rootCA.pem" -verify_ip "192.168.4.$container_id" "$cert_dir/$service.crt" >/dev/null
done

monitor_hash=$(sha256sum "$cert_dir/monitor.crt" "$cert_dir/monitor.key")
output=$(run_service monitor)
[[ $output == *"Reusing SSL certificate for monitor."* && $output == *"TEST_INSTALL monitor "* ]]
[[ $(sha256sum "$cert_dir/monitor.crt" "$cert_dir/monitor.key") == "$monitor_hash" ]]

if TEST_INSTALL_FAILURE=true run_service n8n > "$test_dir/failure-output" 2>&1; then
    echo "Certificate installation failure was not propagated." >&2
    exit 1
fi

rm -- "$cert_dir/monitor.key"
if run_service monitor > "$test_dir/failure-output" 2>&1; then
    echo "An incomplete certificate pair was accepted." >&2
    exit 1
fi
if grep -q 'TEST_INSTALL monitor' "$test_dir/failure-output"; then
    echo "Certificate installation ran after generation failed." >&2
    exit 1
fi

echo "Shared SSL certificate template tests passed."
