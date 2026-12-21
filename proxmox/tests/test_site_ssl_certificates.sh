#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.." || exit 1
PROXMOX_SERVER_IP=192.0.2.1
PROXMOX_SERVER_PORT=8006
source ./load-helper-functions.sh

test_dir=$(mktemp -d)
cleanup() {
    rm -f -- "$test_dir/rootCA.pem" "$test_dir/rootCA.crt" "$test_dir/rootCA.key" \
        "$test_dir/rootCA.srl" "$test_dir/site.crt" "$test_dir/site.key" \
        "$test_dir/site.csr" "$test_dir/site.ext" "$test_dir/node.crt" \
        "$test_dir/node.key" "$test_dir/node.csr" "$test_dir/node.ext" \
        "$test_dir/failure.crt" "$test_dir/failure.key" "$test_dir/partial.crt" \
        "$test_dir/partial-key.key" "$test_dir/incomplete-ca/rootCA.key"
    [[ ! -d "$test_dir/incomplete-ca" ]] || rmdir -- "$test_dir/incomplete-ca"
    [[ ! -d "$test_dir/no-ca" ]] || rmdir -- "$test_dir/no-ca"
    rmdir -- "$test_dir"
}
trap cleanup EXIT

generate-self-signed-ssl-certificate "$test_dir" site --site app.example.test www.example.test
[[ ! -e "$test_dir/site.csr" && ! -e "$test_dir/site.ext" ]]
openssl verify -CAfile "$test_dir/rootCA.pem" "$test_dir/site.crt" >/dev/null
openssl x509 -in "$test_dir/site.crt" -noout -checkhost app.example.test >/dev/null
openssl x509 -in "$test_dir/site.crt" -noout -checkhost www.example.test >/dev/null
first_cert_hash=$(sha256sum "$test_dir/site.crt" | cut -d ' ' -f 1)
first_key_hash=$(sha256sum "$test_dir/site.key" | cut -d ' ' -f 1)
root_cert_hash=$(sha256sum "$test_dir/rootCA.pem" | cut -d ' ' -f 1)
root_key_hash=$(sha256sum "$test_dir/rootCA.key" | cut -d ' ' -f 1)

generate-self-signed-root-ssl-certificate "$test_dir"
[[ $(sha256sum "$test_dir/rootCA.pem" | cut -d ' ' -f 1) == "$root_cert_hash" ]]
[[ $(sha256sum "$test_dir/rootCA.key" | cut -d ' ' -f 1) == "$root_key_hash" ]]
generate-self-signed-ssl-certificate "$test_dir" site --site app.example.test www.example.test
[[ $(sha256sum "$test_dir/site.crt" | cut -d ' ' -f 1) == "$first_cert_hash" ]]
[[ $(sha256sum "$test_dir/site.key" | cut -d ' ' -f 1) == "$first_key_hash" ]]

if generate-self-signed-ssl-certificate "$test_dir" site --site changed.example.test >/dev/null 2>&1; then
    echo "A site certificate with different DNS names was accepted." >&2
    exit 1
fi
[[ $(sha256sum "$test_dir/site.crt" | cut -d ' ' -f 1) == "$first_cert_hash" ]]
[[ $(sha256sum "$test_dir/site.key" | cut -d ' ' -f 1) == "$first_key_hash" ]]

generate-self-signed-ssl-certificate "$test_dir" node 192.0.2.10
[[ -f "$test_dir/node.crt" && -f "$test_dir/node.key" ]]
[[ ! -e "$test_dir/node.csr" && ! -e "$test_dir/node.ext" ]]
openssl verify -CAfile "$test_dir/rootCA.pem" -verify_ip 192.0.2.10 "$test_dir/node.crt" >/dev/null
openssl x509 -in "$test_dir/node.crt" -noout -checkhost node.local >/dev/null
node_cert_hash=$(sha256sum "$test_dir/node.crt" | cut -d ' ' -f 1)
node_key_hash=$(sha256sum "$test_dir/node.key" | cut -d ' ' -f 1)
generate-self-signed-ssl-certificate "$test_dir" node 192.0.2.11
[[ $(sha256sum "$test_dir/node.crt" | cut -d ' ' -f 1) == "$node_cert_hash" ]]
[[ $(sha256sum "$test_dir/node.key" | cut -d ' ' -f 1) == "$node_key_hash" ]]
(
    openssl() { return 1; }
    generate-self-signed-ssl-certificate "$test_dir" node 192.0.2.10 >/dev/null
)
(
    openssl() { return 1; }
    if generate-self-signed-ssl-certificate "$test_dir" failure 192.0.2.10 >/dev/null 2>&1; then
        echo "Failed certificate generation reported success." >&2
        exit 1
    fi
)
[[ ! -e "$test_dir/failure.crt" && ! -e "$test_dir/failure.key" ]]

printf 'partial certificate\n' > "$test_dir/partial.crt"
if generate-self-signed-ssl-certificate "$test_dir" partial --site app.example.test >/dev/null 2>&1; then
    echo "An incomplete existing certificate pair was overwritten." >&2
    exit 1
fi
printf 'partial key\n' > "$test_dir/partial-key.key"
if generate-self-signed-ssl-certificate "$test_dir" partial-key 192.0.2.10 >/dev/null 2>&1; then
    echo "An incomplete existing IP certificate pair was overwritten." >&2
    exit 1
fi
[[ $(<"$test_dir/partial.crt") == 'partial certificate' ]]
[[ $(<"$test_dir/partial-key.key") == 'partial key' ]]

mkdir "$test_dir/no-ca" "$test_dir/incomplete-ca"
if generate-self-signed-ssl-certificate "$test_dir/no-ca" node 192.0.2.10 >/dev/null 2>&1; then
    echo "A missing root CA was accepted." >&2
    exit 1
fi
printf 'existing root key\n' > "$test_dir/incomplete-ca/rootCA.key"
if generate-self-signed-root-ssl-certificate "$test_dir/incomplete-ca" >/dev/null 2>&1; then
    echo "An incomplete root CA was overwritten." >&2
    exit 1
fi
[[ $(<"$test_dir/incomplete-ca/rootCA.key") == 'existing root key' ]]
[[ ! -e "$test_dir/incomplete-ca/rootCA.pem" ]]

echo "Site SSL certificate tests passed."
