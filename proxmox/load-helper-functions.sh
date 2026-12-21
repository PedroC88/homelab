#!/bin/bash

# Load global helpers
source ../global-helpers.sh

# Constants that shouldn't be modified
TEMP_DIR="./tmp"
mkdir -p "$TEMP_DIR"

ansible_relative_path="./ansible"
ansible_vars_relative_path="$ansible_relative_path/variables"
variables_templates_relative_path="$ansible_vars_relative_path/templates"
ansible_inventories_relative_path="$ansible_relative_path/inventories"

terraform_relative_path="./terraform"
terraform_templates_containers_lxc_relative_path="$terraform_relative_path/lxc"
terraform_instances_containers_lxc_relative_path="$terraform_relative_path/lxc/instances"
terraform_templates_containers_oci_relative_path="$terraform_relative_path/oci"
terraform_instances_containers_oci_relative_path="$terraform_relative_path/oci/instances"
terraform_templates_vms_relative_path="$terraform_relative_path/vms"
terraform_instances_vms_relative_path="$terraform_relative_path/vms/instances"
export ANSIBLE_CONFIG="$ansible_relative_path/ansible.cfg"

PROXMOX_NETWORK_SUBNET=$(grep -oP 'proxmox_network_subnet: "\K[^"]*' ./ansible/variables/proxmox-infrastructure.yml) #"192.168.4"
PROXMOX_SERVER_IP=$(grep -oP 'proxmox_server_ip: "\K[^"]*' ./ansible/variables/proxmox-infrastructure.yml) #"${PROXMOX_NETWORK_SUBNET}.99"
PROXMOX_SERVER_PORT=$(grep -oP 'proxmox_server_port: "\K[^"]*' ./ansible/variables/proxmox-infrastructure.yml) #"8006"
PROXMOX_NODE=$(grep -oP 'proxmox_node: "\K[^"]*' ./ansible/variables/proxmox-infrastructure.yml)
PROXMOX_USER_ROOT="root"

# Update and Fully upgrade current host
update-system() {
    shouldUpgrade=0

    echo "Updating apt package lists..."
    sudo apt update -y

    if [ $# -eq 0 ]; then
        echo "Upgrade packages? [y/N]: "
        read -r response
        echo "Response: $response"
        [[ "$response" =~ $YES_REGEX ]] && shouldUpgrade=1
    else
        [[ "$1" =~ $YES_REGEX ]] && shouldUpgrade=1
    fi

    if [ "$shouldUpgrade" -eq 1 ]; then
        echo "Upgrading installed packages..."
        sudo apt full-upgrade -y
    fi

    sudo apt autoremove -y
    echo -e "${GREEN}System updated successfully.${NC}"
}

# Generate a self-signed SSL certificate for Proxmox that can be trusted in the local computer for the browser to accept HTTPS
# $1 is the path where the SSL certificates will be stored
# $2 is the name of the remote server (e.g., proxmox) this will also be used as the file names
generate-self-signed-root-ssl-certificate() {
    echo "Generating self-signed root SSL certificates at $1..."

    if [[ -e "$1/rootCA.pem" || -L "$1/rootCA.pem" ||
          -e "$1/rootCA.crt" || -L "$1/rootCA.crt" ||
          -e "$1/rootCA.key" || -L "$1/rootCA.key" ]]; then
        if [[ -f "$1/rootCA.pem" && -f "$1/rootCA.key" ]]; then
            echo -e "${YELLOW}Root CA certificate and key already exist. Skipping generation of new ones.${NC}"
            return 0
        fi
        echo "Incomplete root CA in $1; refusing to overwrite." >&2
        return 1
    fi
    openssl genrsa -out "$1/rootCA.key" 4096 || return 1

    # Create Root CA certificate (valid for 1 year)
    openssl req -x509 -new -nodes -key "$1/rootCA.key" -sha256 -days 365 -out "$1/rootCA.pem" -subj "/C=DO/ST=Distrito Nacional/L=Santo Domingo/O=Home/OU=CA/CN=Home Root CA" || return 1
    cp "$1/rootCA.pem" "$1/rootCA.crt" || return 1
    chmod u=rw,go= "$1"/* || return 1

    echo -e "${GREEN}Successfully created root keys:"
    find $1/*rootCA*
    echo -e "${NC}"
}

# $3 is the server IP, or --site followed by one or more DNS names.
generate-self-signed-ssl-certificate() (
    set -euo pipefail

    local cert_dir="${1:?Certificate directory is required}"
    local name="${2:?Certificate name is required}"
    local identity="${3:?Certificate identity or --site is required}"
    shift 2
    local cert_path="$cert_dir/$name.crt"
    local key_path="$cert_dir/$name.key"
    local site=false
    local dns_names=()
    if [[ "$identity" == "--site" ]]; then
        site=true
        shift
        dns_names=("$@")
        if [[ ! "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ || ${#dns_names[@]} -eq 0 ]]; then
            echo "Invalid site certificate name or missing DNS names." >&2
            return 1
        fi
        for dns_name in "${dns_names[@]}"; do
            if [[ ! "$dns_name" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]]; then
                echo "Invalid DNS name for $name: $dns_name" >&2
                return 1
            fi
        done
        identity="${dns_names[0]}"
    fi

    if [[ -e "$cert_path" || -L "$cert_path" || -e "$key_path" || -L "$key_path" ]]; then
        if [[ ! -f "$cert_path" || ! -f "$key_path" ]]; then
            echo "Incomplete certificate pair for $name; refusing to overwrite." >&2
            return 1
        fi
        if [[ "$site" != true ]]; then
            echo "Reusing SSL certificate for $name."
            return 0
        fi
        if ! openssl x509 -in "$cert_path" -noout >/dev/null 2>&1 ||
           ! openssl pkey -in "$key_path" -noout >/dev/null 2>&1; then
            echo "Invalid certificate or key for $name; refusing to overwrite." >&2
            return 1
        fi

        local cert_public_key key_public_key
        cert_public_key=$(openssl x509 -in "$cert_path" -pubkey -noout |
            openssl pkey -pubin -outform DER | sha256sum | cut -d ' ' -f 1)
        key_public_key=$(openssl pkey -in "$key_path" -pubout -outform DER |
            sha256sum | cut -d ' ' -f 1)
        if [[ "$cert_public_key" != "$key_public_key" ]] ||
           ! openssl verify -CAfile "$cert_dir/rootCA.pem" "$cert_path" >/dev/null 2>&1; then
            echo "Certificate/key pair for $name is invalid or not signed by this root CA; refusing to overwrite." >&2
            return 1
        fi

        for dns_name in "${dns_names[@]}"; do
            if ! openssl x509 -in "$cert_path" -noout -checkhost "$dns_name" >/dev/null 2>&1; then
                echo "Existing certificate for $name does not cover $dns_name; refusing to overwrite." >&2
                return 1
            fi
        done
        echo "Reusing site SSL certificate for $name."
        return 0
    fi

    if [[ "$site" == true ]]; then
        mkdir -p -- "$cert_dir" || return 1
        generate-self-signed-root-ssl-certificate "$cert_dir" || return 1
    elif [[ ! -r "$cert_dir/rootCA.pem" || ! -r "$cert_dir/rootCA.key" ]]; then
        echo "Root CA certificate or key missing from $cert_dir; generate the Proxmox SSL certificate first." >&2
        return 1
    fi

    local temp_dir
    temp_dir=$(mktemp -d "$cert_dir/.${name}.XXXXXX") || return 1
    cleanup() {
        rm -f -- "$temp_dir/$name.key" "$temp_dir/$name.csr" "$temp_dir/$name.ext" "$temp_dir/$name.crt"
        rmdir -- "$temp_dir"
    }
    trap cleanup EXIT

    umask 077
    openssl genrsa -out "$temp_dir/$name.key" 2048 || return 1
    {
        printf '[server_extensions]\n'
        printf 'authorityKeyIdentifier=keyid,issuer\n'
        printf 'basicConstraints=CA:FALSE\n'
        if [[ "$site" == true ]]; then
            printf 'keyUsage=digitalSignature,keyEncipherment\n'
            printf 'extendedKeyUsage=serverAuth\n'
        else
            printf 'keyUsage=digitalSignature,nonRepudiation,keyEncipherment,dataEncipherment\n'
        fi
        printf 'subjectAltName=@alt_names\n\n'
        printf '[alt_names]\n'
        if [[ "$site" == true ]]; then
            for index in "${!dns_names[@]}"; do
                printf 'DNS.%s=%s\n' "$((index + 1))" "${dns_names[$index]}"
            done
        else
            printf 'IP.1=127.0.0.1\nIP.2=::1\nIP.3=%s\n' "$identity"
            printf 'DNS.1=localhost\nDNS.2=%s\nDNS.3=%s.local\n' "$name" "$name"
        fi
    } > "$temp_dir/$name.ext" || return 1
    openssl req -new -key "$temp_dir/$name.key" -out "$temp_dir/$name.csr" \
        -subj "/C=DO/ST=Distrito Nacional/L=Santo Domingo/O=Home/OU=$name/CN=$identity" || return 1
    openssl x509 -req -in "$temp_dir/$name.csr" -CA "$cert_dir/rootCA.pem" \
        -CAkey "$cert_dir/rootCA.key" -CAcreateserial -out "$temp_dir/$name.crt" \
        -days 365 -sha256 -extfile "$temp_dir/$name.ext" -extensions server_extensions || return 1
    if [[ "$site" == true ]]; then
        openssl verify -CAfile "$cert_dir/rootCA.pem" "$temp_dir/$name.crt" >/dev/null || return 1
        for dns_name in "${dns_names[@]}"; do
            openssl x509 -in "$temp_dir/$name.crt" -noout -checkhost "$dns_name" >/dev/null || return 1
        done
    fi

    mv -- "$temp_dir/$name.key" "$key_path" || return 1
    mv -- "$temp_dir/$name.crt" "$cert_path" || return 1
    chmod 0600 "$key_path" || return 1
    if [[ "$site" == true ]]; then
        chmod 0644 "$cert_path" || return 1
        echo "Generated site SSL certificate for $name."
    else
        chmod 0600 "$cert_path" || return 1
        echo "Generated SSL certificate for $name."
    fi
)

install-self-signed-ssl-certificate() {
    local cert_path="$1"
    local server_name="$2"
    local user="$3"
    local server_ip="$4"
    local remote_path="$5"
    local local_ssh_key_path="${6:-$SSH_KEYS_PATH/${server_name}_id_ed25519}"
    local install_root_ca="${7:-false}"

    echo "Installing SSL certificate on ${server_name}..."

    # Validate certificate files exist locally
    if [[ ! -f "${cert_path}/${server_name}.crt" || ! -f "${cert_path}/${server_name}.key" ]]; then
        echo -e "${RED}Certificate files not found. Cannot install.${NC}"
        return 1
    fi

    # Validate certificate files are valid
    if ! openssl x509 -in "${cert_path}/${server_name}.crt" -text -noout > /dev/null 2>&1; then
        echo -e "${RED}Invalid certificate file. Cannot install.${NC}"
        return 1
    fi

    if ! openssl rsa -in "${cert_path}/${server_name}.key" -check -noout > /dev/null 2>&1; then
        echo -e "${RED}Invalid private key file. Cannot install.${NC}"
        return 1
    fi

    #echo 'Backing up existing certificates on remote server...'
    ssh -o LogLevel=ERROR -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
            # Create backup of existing certificates
            echo '  Validating ${remote_path}'
            if [[ ! -d '${remote_path}' ]]; then
                echo '  SSL path does not exist. Creating directory and skipping backups...'
                mkdir -p '${remote_path}' -v | sed 's/^/  /' || exit 1
            else
                if [[ -f '${remote_path}/${server_name}.crt' ]]; then
                    cp '${remote_path}/${server_name}.crt' '${remote_path}/${server_name}.crt.backup_$(date +%Y%m%d_%H%M%S)' || exit 1
                    echo '  Backed up existing certificate...'
                else
                    echo '  No pre-existing certificate to backup...'
                fi

                if [[ -f '${remote_path}/${server_name}.pem' ]]; then
                    cp '${remote_path}/${server_name}.pem' '${remote_path}/${server_name}.pem.backup_$(date +%Y%m%d_%H%M%S)' || exit 1
                    echo '  Backed up existing PEM certificate'
                else
                    echo '  No pre-existing PEM certificate to backup...'
                fi

                if [[ -f '${remote_path}/${server_name}.key' ]]; then
                    cp '${remote_path}/${server_name}.key' '${remote_path}/${server_name}.key.backup_$(date +%Y%m%d_%H%M%S)' || exit 1
                    echo '  Backed up existing private key'
                else
                    echo '  No pre-existing private key to backup...'
                fi
            fi

            # Create temporary files for validation
            mkdir -p /tmp/ssl_validation -v | set 's/^/  /' || exit 1" || return 1

    # Copy certificate files to remote server
    echo 'Copying certificate files to tmp location in remote server...'
    scp -o LogLevel=ERROR -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.crt" "${user}@${server_ip}:/tmp/ssl_validation/${server_name}.crt" || return 1
    scp -o LogLevel=ERROR -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.key" "${user}@${server_ip}:/tmp/ssl_validation/${server_name}.key" || return 1

    # Optionally install Root CA certificate to remote server's trusted store
    if [[ "$install_root_ca" == 'true' ]]; then
        echo 'Copying Root CA certificate to tmp location in remote server...'
        scp -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/rootCA.crt" "${user}@${server_ip}:/tmp/ssl_validation/rootCA.crt" || return 1
    fi

    # Install SSL certificate on remote server
    ssh -o LogLevel=ERROR -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
    # Test certificate and key match
    echo '  Validating that certificate and private key match...'
    cert_hash=\$(openssl x509 -noout -modulus -in '/tmp/ssl_validation/${server_name}.crt' | openssl md5)
    key_hash=\$(openssl rsa -noout -modulus -in '/tmp/ssl_validation/${server_name}.key' | openssl md5)

    # If the hashes don't match, exit with error
    if [[ \"\$cert_hash\" != \"\$key_hash\" ]]; then
        echo -e '  ${RED}Certificate and private key do not match${NC}'
        rm -rf /tmp/ssl_validation
        exit 1
    fi

    # Generate PEM certificate from CRT
    echo '  Generating PEM certificate from CRT...'
    openssl x509 -in /tmp/ssl_validation/${server_name}.crt -out /tmp/ssl_validation/${server_name}.pem -outform PEM

    # Move validated files to final location
    echo '  Installing new certificate and key to final location...'
    cp '/tmp/ssl_validation/${server_name}.crt' '${remote_path}/${server_name}.crt'
    cp '/tmp/ssl_validation/${server_name}.pem' '${remote_path}/${server_name}.pem'
    cp '/tmp/ssl_validation/${server_name}.key' '${remote_path}/${server_name}.key'

    # Set proper permissions
    echo '  Setting proper permissions on installed certificate and key...'
    chmod 640 '${remote_path}/${server_name}.crt'
    chmod 640 '${remote_path}/${server_name}.pem'
    chmod 640 '${remote_path}/${server_name}.key'
    chown root:www-data '${remote_path}/${server_name}.crt'
    chown root:www-data '${remote_path}/${server_name}.pem'
    chown root:www-data '${remote_path}/${server_name}.key'

    # Check if the root CA certificate was copied and, if so, add it to the trusted store
    if [[ -f '/tmp/ssl_validation/rootCA.crt' ]]; then
        echo '  Installing Root CA certificate to trusted store...'
        cp '/tmp/ssl_validation/rootCA.crt' /usr/local/share/ca-certificates/
        update-ca-certificates
    fi

    # Clean up temporary files
    echo '  Cleaning up temporary files...'
    rm -rf /tmp/ssl_validation
    " || return 1
}

install-root-ca-certificate() {
    local cert_path="$1"
    local server_ip="$2"
    local local_ssh_key_path="$3"

    if [[ ! -r "${cert_path}/rootCA.crt" ]]; then
        echo "Root CA certificate not found or unreadable: ${cert_path}/rootCA.crt" >&2
        return 1
    fi

    ssh -o LogLevel=ERROR -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        "root@${server_ip}" '
            set -eu
            temp_file=$(mktemp /tmp/homelab-root-ca.XXXXXX)
            trap '\''rm -f -- "$temp_file"'\'' EXIT
            cat > "$temp_file"
            install -m 0644 "$temp_file" /usr/local/share/ca-certificates/rootCA.crt
            update-ca-certificates
        ' < "${cert_path}/rootCA.crt"
}

# Generate SSH key for Ansible to connect to Proxmox
generate-ssh-key() {
    echo "Generating SSH key for $1$2 at $3..."

    suffix="_id_ed25519"
    keyName="$3/$4$suffix"
    if [[ -f "$keyName" && -f "$keyName.pub" ]]; then
        echo -e "${YELLOW}SSH key file $keyName already exists. Existing keys will be used instead of generating new ones.${NC}"
    else
        ssh-keygen -t ed25519 -C "$1$2" -f "$keyName" -q -N ""
        chmod -R u=rw,go= "$keyName"
        chmod -R u=rw,go=r "$keyName.pub"
        chown $(whoami):$(whoami) "$keyName"
        chown $(whoami):$(whoami) "$keyName.pub"

        echo -e "${GREEN}Successfully created SSH keys for $4 at $3:"
        find $3/$4*
        echo -e "${NC}"
    fi

    [[ "$6" =~ $YES_REGEX ]] && ssh-copy-id -o StrictHostKeyChecking=no -i "$keyName.pub" "$1@$5"
}

# Install Ansible via apt and install required Ansible collections
install-ansible() {
    echo "Installing Ansible via apt..."

    sudo apt update -y
    sudo apt install -y software-properties-common
    sudo add-apt-repository --yes --update ppa:ansible/ansible
    sudo apt install -y ansible-core
    sudo apt autoremove -y

    ansible --version
    ansible-galaxy collection install -r "$ansible_vars_relative_path/requirements.yml"
}

# Validate that important paths, required for the execution of the scripts have been created
validate-paths() {
    scriptRootPath=$1

    if [[ ! -d "$scriptRootPath/$TEMP_DIR" ]]; then
        echo -e "${RED}Temporary directory not found at: $scriptRootPath/$TEMP_DIR${NC}"
        exit 1
    fi

    if [[ ! -d "$scriptRootPath/$ansible_relative_path" ]]; then
        echo -e "${RED}Ansible directory not found at: $scriptRootPath/$ansible_relative_path${NC}"
        exit 1
    fi

    if [[ ! -d "$scriptRootPath/$variables_templates_relative_path" ]]; then
        echo -e "${RED}Variables templates directory not found at: $scriptRootPath/$variables_templates_relative_path${NC}"
        exit 1
    fi

    if [[ ! -d "$scriptRootPath/$terraform_relative_path" ]]; then
        echo -e "${RED}Terraform directory not found at: $scriptRootPath/$terraform_relative_path${NC}"
        exit 1
    fi

    if [[ ! -d "$scriptRootPath/$terraform_templates_containers_lxc_relative_path" ]]; then
        echo -e "${RED}Terraform templates containers directory not found at: $scriptRootPath/$terraform_templates_containers_lxc_relative_path${NC}"
        exit 1
    fi

    if [[ ! -d "$scriptRootPath/$terraform_templates_containers_oci_relative_path" ]]; then
        echo -e "${RED}Terraform templates containers directory not found at: $scriptRootPath/$terraform_templates_containers_oci_relative_path${NC}"
        exit 1
    fi

    if [[ ! -d "$scriptRootPath/$terraform_templates_vms_relative_path" ]]; then
        echo -e "${RED}Terraform templates VMs directory not found at: $scriptRootPath/$terraform_templates_vms_relative_path${NC}"
        exit 1
    fi

}

# configure-proxmox.sh sets secret_args to (-e "@<secrets file>") after validation.
# "${secret_args[@]}" passes both array elements separately to ansible-playbook.
deploy-vm() {
    vm_name=${1:-}
    configure_vm=${2:-false}
    if [[ -z "$vm_name" ]]; then
        echo -e "${RED}VM name is required.${NC}"
        exit 1
    fi

    # Set required variables from the VM variables file
    vm_variables_path="$ansible_vars_relative_path/vms/$vm_name-variables.yml"
    if [[ ! -f "$vm_variables_path" ]]; then
        echo -e "${RED}VM variables file not found at: $vm_variables_path${NC}"
        exit 1
    fi
    vm_id=$(sed -nE 's/^[[:space:]]*vm_id:[[:space:]]*([0-9]+)[[:space:]]*(#.*)?$/\1/p' "$vm_variables_path")
    if [[ ! "$vm_id" =~ ^[0-9]+$ ]]; then
        echo "VM ID is missing or invalid in $vm_variables_path." >&2
        return 1
    fi
    vm_type=$(grep -oP 'vm_type: "\K[^"]*' "$vm_variables_path")
    vm_root_user=$(grep -oP 'vm_root_user: "\K[^"]*' "$vm_variables_path")
    if grep -qE '^[[:space:]]*vm_generate_ssl_certificate:' "$vm_variables_path"; then
        vm_generate_ssl_certificate=$(sed -nE 's/^[[:space:]]*vm_generate_ssl_certificate:[[:space:]]*(true|false)[[:space:]]*(#.*)?$/\1/p' "$vm_variables_path")
    else
        vm_generate_ssl_certificate=false
    fi
    if [[ "$vm_generate_ssl_certificate" != "true" && "$vm_generate_ssl_certificate" != "false" ]]; then
        echo "Invalid vm_generate_ssl_certificate in $vm_variables_path; expected true or false." >&2
        return 1
    fi

    if [[ "$vm_generate_ssl_certificate" == "true" ]]; then
        generate-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "$vm_name" "${PROXMOX_NETWORK_SUBNET}.$vm_id" || return 1
    fi

    # Generate the SSH Keys for the VM
    generate-ssh-key "$vm_root_user" "" "${SSH_KEYS_PATH}" "$vm_name" "${PROXMOX_NETWORK_SUBNET}.$vm_id" -no

    # Stage the Terraform scripts for the VM to the default location
    mkdir -p "$terraform_instances_vms_relative_path/$vm_type"
    cp $terraform_templates_vms_relative_path/*.tf $terraform_instances_vms_relative_path/$vm_type/

    # Deploy the VM using Terraform
    echo "Deploying $vm_name VM using Ansible and Terraform..."
    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            -e "@./ansible/variables/vms/$vm_name-variables.yml" \
            ansible/playbooks/vms/install-virtual-machine.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    # Run the VM setup Ansible playbook
    if [[ $configure_vm == true ]]; then
        echo "Configuring $vm_name VM using Ansible..."
        if ! ansible-playbook \
                -i "./ansible/inventories/pve1-inventory.ini" \
                -i "./ansible/inventories/nas-inventory.ini" \
                -i "./ansible/inventories/nginx-inventory.ini" \
                -i "./ansible/inventories/vms/$vm_name-inventory.ini" \
                -e "@./ansible/variables/source-code-variables.yml" \
                -e "@./ansible/variables/proxmox-infrastructure.yml" \
                "${secret_args[@]}" \
                -e "@./ansible/variables/nas-infrastructure.yml" \
                -e "@./ansible/variables/public-domain.yml" \
                -e "@./ansible/variables/containers/nginx-variables.yml" \
                -e "@./ansible/variables/vms/$vm_name-variables.yml" \
                ansible/playbooks/vms/$vm_name-setup.yml; then
            echo -e "$FINAL_MESSAGE_ERROR"
            exit 1
        fi
    fi
}

deploy-container() {
    containerName=$1
    if [[ -z "$containerName" ]]; then
        echo -e "${RED}Container name is required.${NC}"
        exit 1
    fi

    container_variables_path="$ansible_vars_relative_path/containers/$containerName-variables.yml"
    if [[ ! -f "$container_variables_path" ]]; then
        echo -e "${RED}Container variables file not found at: $container_variables_path${NC}"
        exit 1
    fi

    # Extract container variables
    container_type=$(grep -oP 'container_type: "\K[^"]*' "$container_variables_path")
    container_description=$(grep -oP 'container_description: "\K[^"]*' "$container_variables_path")
    container_name=$(grep -oP 'container_name: "\K[^"]*' "$container_variables_path")
    install_root_ca=$(grep -oP 'container_default_install_root_ca: \K(true|false)' "$container_variables_path")

    # Create Shared Inventories
    mkdir -p "$ansible_inventories_relative_path"
    chmod 770 "$ansible_inventories_relative_path"

    shared_containers=("nginx" "monitor")
    for shared_container in "${shared_containers[@]}"; do
        if ! ansible-playbook \
                -e "@./ansible/variables/source-code-variables.yml" \
                -e "@./ansible/variables/proxmox-infrastructure.yml" \
                "${secret_args[@]}" \
                -e "@./ansible/variables/containers/$shared_container-variables.yml" \
                ansible/playbooks/containers/configure-inventories.yml; then
            echo -e "$FINAL_MESSAGE_ERROR"
            exit 1
        fi
    done

    # Deploy the container using Terraform
    echo "Deploying $container_type $container_description using Ansible and Terraform..."
    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            -e "@./ansible/variables/nas-infrastructure.yml" \
            -e "@./ansible/variables/containers/$container_name-variables.yml" \
            ansible/playbooks/containers/deploy-container.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    # Deploy an SSH key for the container
    echo "Configuring SSH access for $container_type container $container_description..."
    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            -e "@./ansible/variables/containers/$container_name-variables.yml" \
            ansible/playbooks/containers/configure-container-ssh.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    if [[ "$install_root_ca" == "true" ]]; then
        container_id=$(grep -oP 'container_id: \K\d+' "$container_variables_path")
        if ! install-root-ca-certificate "$SSL_CERTIFICATES_PATH" \
                                        "${PROXMOX_NETWORK_SUBNET}.$container_id" \
                                        "$SSH_KEYS_PATH/${container_name}_id_ed25519"; then
            echo "Root CA installation failed for $container_name." >&2
            return 1
        fi
    fi

    # Run the container setup Ansible playbook
    echo "Configuring $container_type container $container_description using Ansible..."
    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -i "./ansible/inventories/nas-inventory.ini" \
            -i "./ansible/inventories/nginx-inventory.ini" \
            -i "./ansible/inventories/monitor-inventory.ini" \
            -i "./ansible/inventories/containers/$container_name-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            -e "@./ansible/variables/nas-infrastructure.yml" \
            -e "@./ansible/variables/public-domain.yml" \
            -e "@./ansible/variables/containers/nginx-variables.yml" \
            -e "@./ansible/variables/containers/monitor-variables.yml" \
            -e "@./ansible/variables/containers/$container_name-variables.yml" \
            ansible/playbooks/containers/${container_name}-setup.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
}