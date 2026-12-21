#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.." || exit 1
test_dir=$(mktemp -d)
cleanup() {
    rm -f -- "$test_dir/tasks.yml" "$test_dir/playbook.yml" "$test_dir/nginx.conf"
    rmdir -- "$test_dir"
}
trap cleanup EXIT

awk '
    /^- name: / { task = $0 }
    /^  when: / {
        marker = ""
        if (task == "- name: Generating Nginx site configuration file from j2 template (HTTP)") marker = "HTTP"
        if (task == "- name: Creating SSL certificate directory for Nginx") marker = "SSL_DIRECTORY"
        if (task == "- name: Deploying SSL certificates for Nginx") marker = "SSL_CERTIFICATES"
        if (task == "- name: Generating Nginx site configuration file from j2 template (SSL)") marker = "SSL_TEMPLATE"
        if (marker != "") {
            printf "- name: Checking %s\n  ansible.builtin.debug:\n    msg: %s\n%s\n", marker, marker, $0
        }
    }
' ansible/playbooks/containers/templates/nginx-server-add.yml > "$test_dir/tasks.yml"
[[ $(grep -c '^  when:' "$test_dir/tasks.yml") == 4 ]]

cat > "$test_dir/playbook.yml" <<'EOF'
- hosts: localhost
  gather_facts: false
  tasks:
    - ansible.builtin.include_tasks: tasks.yml
EOF

check_mode() {
    local expected=$1
    shift
    local output
    output=$(ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, -c local "$test_dir/playbook.yml" "$@")
    if [[ $expected == http ]]; then
        [[ $output == *'"msg": "HTTP"'* && $output != *'"msg": "SSL_'* ]]
    else
        [[ $output != *'"msg": "HTTP"'* &&
           $output == *'"msg": "SSL_DIRECTORY"'* &&
           $output == *'"msg": "SSL_CERTIFICATES"'* &&
           $output == *'"msg": "SSL_TEMPLATE"'* ]]
    fi
}

check_mode http
check_mode http -e '{"nginx_ssl_enabled": false}'
check_mode ssl -e '{"nginx_ssl_enabled": true}'

ANSIBLE_NOCOLOR=1 ansible localhost -i localhost, -c local -m ansible.builtin.template \
    -a "src=$PWD/ansible/variables/templates/nginx-site.conf.j2 dest=$test_dir/nginx.conf" \
    -e '{"service_name":"test","domain_name":"example.test","service_port":1234,"proxmox_network_subnet":"192.0.2","service_container_id":104,"container_id":100,"origin_protocol":"http"}' >/dev/null
if grep -qi 'ssl' "$test_dir/nginx.conf"; then
    echo "HTTP-only Nginx configuration contains SSL directives." >&2
    exit 1
fi

echo "Nginx SSL opt-in tests passed."
