#!/bin/bash

# Constants that shouldn't be modified
YES_REGEX='^-?([Yy]([Ee][Ss])?)$'
TEMP_DIR="./tmp"
SSL_CERTIFICATES_PATH="$TEMP_DIR/ssl_certs"
SSH_KEYS_PATH="$TEMP_DIR/ssh_keys"
mkdir -p "$TEMP_DIR" "$SSL_CERTIFICATES_PATH" "$SSH_KEYS_PATH"

ansible_relative_path="./ansible"
ansible_vars_relative_path="$ansible_relative_path/variables"
variables_templates_relative_path="$ansible_vars_relative_path/templates"
ansible_inventories_relative_path="$ansible_relative_path/inventories"

terraform_relative_path="./terraform"
terraform_temp_relative_path="$terraform_relative_path/tmp"
terraform_templates_containers_relative_path="$terraform_relative_path/containers"
terraform_instances_containers_relative_path="$terraform_relative_path/containers/instances"
terraform_templates_vms_relative_path="$terraform_relative_path/vms"
terraform_instances_vms_relative_path="$terraform_relative_path/vms/instances"
export ANSIBLE_CONFIG="$ansible_relative_path/ansible.cfg"
mkdir -p "$terraform_temp_relative_path"

PROXMOX_NETWORK_SUBNET=$(grep -oP 'proxmox_network_subnet: "\K[^"]*' ./ansible/variables/proxmox-infrastructure.yml) #"192.168.4"
PROXMOX_SERVER_IP=$(grep -oP 'proxmox_server_ip: "\K[^"]*' ./ansible/variables/proxmox-infrastructure.yml) #"${PROXMOX_NETWORK_SUBNET}.99"
PROXMOX_SERVER_PORT=$(grep -oP 'proxmox_server_port: "\K[^"]*' ./ansible/variables/proxmox-infrastructure.yml) #"8006"
PROXMOX_USER_ROOT="root"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color
FINAL_MESSAGE_ERROR="
${RED}*******************************************************************************************
There was an error with the last script, review the output and re-run the script as needed.
*******************************************************************************************${NC}"
FINAL_MESSAGE_SUCCESS="${GREEN}*******************************************************************************************
All scripts executed successfully, you can now use the Proxmox web interface
at: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}
*******************************************************************************************${NC}"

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
# $3 is the common name (CN) for the remote server, typically the IP address or hostname
generate-self-signed-root-ssl-certificate() {
    echo "Generating self-signed root SSL certificates at $1..."

    if [[ -f "$1/rootCA.pem" && -f "$1/rootCA.key" ]]; then
        echo -e "${YELLOW}Root CA certificate and key already exist. Skipping generation of new ones.${NC}"
        return
    fi
    openssl genrsa -out "$1/rootCA.key" 4096

    # Create Root CA certificate (valid for 10 years)
    openssl req -x509 -new -nodes -key "$1/rootCA.key" -sha256 -days 3650 -out "$1/rootCA.pem" -subj "/C=DO/ST=Distrito Nacional/L=Santo Domingo/O=Home/OU=CA/CN=Home Root CA"
    cp "$1/rootCA.pem" "$1/rootCA.crt"
    chmod u=rw,go= $1/*

    echo -e "${GREEN}Successfully created root keys:"
    find $1/*rootCA*
    echo -e "${NC}"
}

generate-self-signed-ssl-certificate() {
    # Generate private key for remote server
    echo "Generating private key for remote server..."
    openssl genrsa -out "$1/$2.key" 2048

    # Create extension file with proper Subject Alternative Names
    cat > "$1/$2.ext" <<EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
subjectAltName = @alt_names

[alt_names]
IP.1 = 127.0.0.1
IP.2 = ::1
IP.3 = $3
DNS.1 = localhost
DNS.2 = $2
DNS.3 = $2.local
EOF

    echo "Creating certificate signing request (CSR) for $2 server..."
    openssl req -new -key "$1/$2.key" -out "$1/$2.csr" -subj "/C=DO/ST=Distrito Nacional/L=Santo Domingo/O=Home/OU=$2/CN=$3"

    echo "Signing certificate with Root CA..."
    openssl x509 -req -in "$1/$2.csr" -CA "$1/rootCA.pem" -CAkey "$1/rootCA.key" -CAcreateserial -out "$1/$2.crt" -days 3650 -sha256 -extfile "$1/$2.ext"
    # cp "$1/$2.pem" "$1/$2.crt"
    chmod -R u=rw,go= $1/*

    echo -e "${GREEN}Successfully created $2 keys:"
    find $1/*$2*
    echo -e "${NC}"
}

install-self-signed-ssl-certificate() {
    local cert_path="$1"
    local server_name="$2"
    local user="$3"
    local server_ip="$4"
    local remote_path="$5"
    local local_ssh_key_path="${6:-$SSH_KEYS_PATH/${server_name}_id_ed25519}"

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

    # echo "$Creating full chain PEM file..."
    # cat "${cert_path}/${server_name}.crt" "${cert_path}/rootCA.crt" > "${cert_path}/${server_name}.fullchain.pem"

    echo "Backing up existing certificates on remote server..."
    ssh -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
            # Create backup of existing certificates
            if [[ -f '${remote_path}.pem' ]]; then
                cp '${remote_path}.pem' '${remote_path}/${server_name}.crt.backup_$(date +%Y%m%d_%H%M%S)'
                echo 'Backed up existing certificate'
            fi

            if [[ -f '${remote_path}.key' ]]; then
                cp '${remote_path}.key' '${remote_path}/${server_name}.key.backup_$(date +%Y%m%d_%H%M%S)'
                echo 'Backed up existing private key'
            fi

            # Create temporary files for validation
            mkdir -p /tmp/ssl_validation
    "

    # Copy certificate files to remote server
    scp -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.crt" "${user}@${server_ip}:/tmp/ssl_validation/${server_name}.crt"
    scp -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.key" "${user}@${server_ip}:/tmp/ssl_validation/${server_name}.key"

    # Install SSL certificate on remote server
    ssh -i "$local_ssh_key_path" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
    # Test certificate and key match
    cert_hash=\$(openssl x509 -noout -modulus -in '/tmp/ssl_validation/${server_name}.crt' | openssl md5)
    key_hash=\$(openssl rsa -noout -modulus -in '/tmp/ssl_validation/${server_name}.key' | openssl md5)

    if [[ \"\$cert_hash\" != \"\$key_hash\" ]]; then
        echo -e '${RED}Certificate and private key do not match${NC}'
        rm -rf /tmp/ssl_validation
        exit 1
    fi

    # Move validated files to final location
    cp '/tmp/ssl_validation/${server_name}.crt' '${remote_path}/${server_name}.crt'
    cp '/tmp/ssl_validation/${server_name}.key' '${remote_path}/${server_name}.key'

    # Set proper permissions
    chmod 640 '${remote_path}/${server_name}.crt'
    chmod 640 '${remote_path}/${server_name}.key'
    chown root:www-data '${remote_path}/${server_name}.crt'
    chown root:www-data '${remote_path}/${server_name}.key'

    # Clean up temporary files
    rm -rf /tmp/ssl_validation
    "
}

# install-self-signed-ssl-certificate() {
#     local cert_path="$1"
#     local server_name="$2"
#     local user="$3"
#     local server_ip="$4"
#     local remote_path="${5:-/etc/pve/local/pveproxy-ssl}"

#     echo -e "${YELLOW}Installing SSL certificate on ${server_name}...${NC}"

#     # Validate certificate files exist locally
#     if [[ ! -f "${cert_path}/${server_name}.crt" || ! -f "${cert_path}/${server_name}.key" ]]; then
#         echo -e "${RED}Certificate files not found. Cannot install.${NC}"
#         return 1
#     fi

#     # Validate certificate files are valid
#     if ! openssl x509 -in "${cert_path}/${server_name}.crt" -text -noout > /dev/null 2>&1; then
#         echo -e "${RED}Invalid certificate file. Cannot install.${NC}"
#         return 1
#     fi

#     if ! openssl rsa -in "${cert_path}/${server_name}.key" -check -noout > /dev/null 2>&1; then
#         echo -e "${RED}Invalid private key file. Cannot install.${NC}"
#         return 1
#     fi

#     echo -e "${YELLOW}Creating full chain PEM file...${NC}"
#     cat "${cert_path}/${server_name}.crt" "${cert_path}/rootCA.crt" > "${cert_path}/${server_name}.fullchain.pem"

#     # Create backup and install script on remote server
#     if [[ -n $6 ]]; then
#         ssh -i "$6" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
#             # Create backup of existing certificates
#             if [[ -f '${remote_path}.pem' ]]; then
#                 cp '${remote_path}.pem' '${remote_path}.pem.backup-$(date +%Y%m%d_%H%M%S)'
#                 echo 'Backed up existing certificate'
#             fi

#             if [[ -f '${remote_path}.key' ]]; then
#                 cp '${remote_path}.key' '${remote_path}.key.backup-$(date +%Y%m%d_%H%M%S)'
#                 echo 'Backed up existing private key'
#             fi

#             # Create temporary files for validation
#             mkdir -p /tmp/ssl_validation
#         "
#     else
#         ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
#             # Create backup of existing certificates
#             if [[ -f '${remote_path}.pem' ]]; then
#                 cp '${remote_path}.pem' '${remote_path}.pem.backup-$(date +%Y%m%d_%H%M%S)'
#                 echo 'Backed up existing certificate'
#             fi

#             if [[ -f '${remote_path}.key' ]]; then
#                 cp '${remote_path}.key' '${remote_path}.key.backup-$(date +%Y%m%d_%H%M%S)'
#                 echo 'Backed up existing private key'
#             fi

#             # Create temporary files for validation
#             mkdir -p /tmp/ssl_validation
#         "
#     fi

#     # Copy certificate files to remote server
#     if [[ -n $6 ]]; then
#         scp -i "$6" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.fullchain.pem" "${user}@${server_ip}:/tmp/ssl_validation/${server_name}.pem"
#         scp -i "$6" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.key" "${user}@${server_ip}:/tmp/ssl_validation/${server_name}.key"
#     else
#         scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.fullchain.pem" "${user}@${server_ip}:/tmp/ssl_validation/${server_name}.pem"
#         scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.key" "${user}@${server_ip}:/tmp/ssl_validation/${server_name}.key"
#     fi

#     # Install and validate on remote server
#     if [[ -n $6 ]]; then
#         ssh -i "$6" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
#             # Test certificate and key match
#             cert_hash=\$(openssl x509 -noout -modulus -in '/tmp/ssl_validation/${server_name}.pem' | openssl md5)
#             key_hash=\$(openssl rsa -noout -modulus -in '/tmp/ssl_validation/${server_name}.key' | openssl md5)

#             if [[ \"\$cert_hash\" != \"\$key_hash\" ]]; then
#                 echo -e '${RED}Certificate and private key do not match${NC}'
#                 rm -rf /tmp/ssl_validation
#                 exit 1
#             fi

#             # Move validated files to final location
#             cp '/tmp/ssl_validation/${server_name}.pem' '${remote_path}.pem'
#             cp '/tmp/ssl_validation/${server_name}.key' '${remote_path}.key'

#             # Set proper permissions
#             chmod 640 '${remote_path}.pem'
#             chmod 640 '${remote_path}.key'
#             chown root:www-data '${remote_path}.pem'
#             chown root:www-data '${remote_path}.key'

#             # Clean up temporary files
#             rm -rf /tmp/ssl_validation

#             echo 'SSL certificate files installed successfully'
#         "
#     else
#         ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
#             # Test certificate and key match
#             cert_hash=\$(openssl x509 -noout -modulus -in '/tmp/ssl_validation/${server_name}.pem' | openssl md5)
#             key_hash=\$(openssl rsa -noout -modulus -in '/tmp/ssl_validation/${server_name}.key' | openssl md5)

#             if [[ \"\$cert_hash\" != \"\$key_hash\" ]]; then
#                 echo -e '${RED}Certificate and private key do not match${NC}'
#                 rm -rf /tmp/ssl_validation
#                 exit 1
#             fi

#             # Move validated files to final location
#             cp '/tmp/ssl_validation/${server_name}.pem' '${remote_path}.pem'
#             cp '/tmp/ssl_validation/${server_name}.key' '${remote_path}.key'

#             # Set proper permissions
#             chmod 640 '${remote_path}.pem'
#             chmod 640 '${remote_path}.key'
#             chown root:www-data '${remote_path}.pem'
#             chown root:www-data '${remote_path}.key'

#             # Clean up temporary files
#             rm -rf /tmp/ssl_validation

#             echo 'SSL certificate files installed successfully'
#         "
#     fi

#     # # Test configuration and restart service with rollback
#     # if [[ -n $6 ]]; then
#     #     ssh -i "$6" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
#     #         # Test pveproxy configuration
#     #         if systemctl is-active --quiet pveproxy; then
#     #             echo 'Stopping pveproxy service...'
#     #             systemctl stop pveproxy
#     #             sleep 2
#     #         fi
#     #
#     #         # Test if pveproxy can start with new certificates
#     #         echo 'Testing pveproxy with new certificates...'
#     #         if timeout 10 systemctl start pveproxy; then
#     #             sleep 5
#     #             if systemctl is-active --quiet pveproxy; then
#     #                 echo -e '${GREEN}Proxmox proxy started successfully with new certificates${NC}'
#     #                 # Test if web interface is responding
#     #                 if curl -k -s --max-time 5 https://localhost:8006 > /dev/null 2>&1; then
#     #                     echo -e '${GREEN}Web interface is responding${NC}'
#     #                 else
#     #                     echo -e '${YELLOW}Warning: Web interface may not be fully ready yet${NC}'
#     #                 fi
#     #             else
#     #                 echo -e '${RED}Proxmox proxy failed to start properly${NC}'
#     #                 # Rollback
#     #                 echo 'Rolling back to previous certificates...'
#     #                 if ls '${remote_path}.pem.backup-'* 1> /dev/null 2>&1; then
#     #                     latest_backup_pem=$(ls -t '${remote_path}.pem.backup-'* | head -1)
#     #                     latest_backup_key=$(ls -t '${remote_path}.key.backup-'* | head -1)
#     #                     cp \"$latest_backup_pem\" '${remote_path}.pem'
#     #                     cp \"$latest_backup_key\" '${remote_path}.key'
#     #                     systemctl start pveproxy
#     #                     echo -e '${YELLOW}Rolled back to previous certificates${NC}'
#     #                 fi
#     #                 exit 1
#     #             fi
#     #         else
#     #             echo -e '${RED}Failed to start pveproxy with new certificates${NC}'
#     #             # Rollback
#     #             echo 'Rolling back to previous certificates...'
#     #             if ls '${remote_path}.pem.backup-'* 1> /dev/null 2>&1; then
#     #                 latest_backup_pem=$(ls -t '${remote_path}.pem.backup-'* | head -1)
#     #                 latest_backup_key=$(ls -t '${remote_path}.key.backup-'* | head -1)
#     #                 cp \"$latest_backup_pem\" '${remote_path}.pem'
#     #                 cp \"$latest_backup_key\" '${remote_path}.key'
#     #                 systemctl start pveproxy
#     #                 echo -e '${YELLOW}Rolled back to previous certificates${NC}'
#     #             fi
#     #             exit 1
#     #         fi
#     #     "
#     # else
#     #     ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
#     #         # Test pveproxy configuration
#     #         if systemctl is-active --quiet pveproxy; then
#     #             echo 'Stopping pveproxy service...'
#     #             systemctl stop pveproxy
#     #             sleep 2
#     #         fi
#     #
#     #         # Test if pveproxy can start with new certificates
#     #         echo 'Testing pveproxy with new certificates...'
#     #         if timeout 10 systemctl start pveproxy; then
#     #             sleep 5
#     #             if systemctl is-active --quiet pveproxy; then
#     #                 echo -e '${GREEN}Proxmox proxy started successfully with new certificates${NC}'
#     #                 # Test if web interface is responding
#     #                 if curl -k -s --max-time 5 https://localhost:8006 > /dev/null 2>&1; then
#     #                     echo -e '${GREEN}Web interface is responding${NC}'
#     #                 else
#     #                     echo -e '${YELLOW}Warning: Web interface may not be fully ready yet${NC}'
#     #                 fi
#     #             else
#     #                 echo -e '${RED}Proxmox proxy failed to start properly${NC}'
#     #                 # Rollback
#     #                 echo 'Rolling back to previous certificates...'
#     #                 if ls '${remote_path}.pem.backup-'* 1> /dev/null 2>&1; then
#     #                     latest_backup_pem=$(ls -t '${remote_path}.pem.backup-'* | head -1)
#     #                     latest_backup_key=$(ls -t '${remote_path}.key.backup-'* | head -1)
#     #                     cp \"$latest_backup_pem\" '${remote_path}.pem'
#     #                     cp \"$latest_backup_key\" '${remote_path}.key'
#     #                     systemctl start pveproxy
#     #                     echo -e '${YELLOW}Rolled back to previous certificates${NC}'
#     #                 fi
#     #                 exit 1
#     #             fi
#     #         else
#     #             echo -e '${RED}Failed to start pveproxy with new certificates${NC}'
#     #             # Rollback
#     #             echo 'Rolling back to previous certificates...'
#     #             if ls '${remote_path}.pem.backup-'* 1> /dev/null 2>&1; then
#     #                 latest_backup_pem=$(ls -t '${remote_path}.pem.backup-'* | head -1)
#     #                 latest_backup_key=$(ls -t '${remote_path}.key.backup-'* | head -1)
#     #                 cp \"$latest_backup_pem\" '${remote_path}.pem'
#     #                 cp \"$latest_backup_key\" '${remote_path}.key'
#     #                 systemctl start pveproxy
#     #                 echo -e '${YELLOW}Rolled back to previous certificates${NC}'
#     #             fi
#     #             exit 1
#     #         fi
#     #     "
#     # fi

#     if [[ $? -eq 0 ]]; then
#         echo -e "${GREEN}SSL certificate installed successfully on ${server_name}${NC}"
#         echo -e "${YELLOW}Please import the rootCA.crt file into your browser's trusted certificates${NC}"
#         echo -e "${YELLOW}Certificate location: ${cert_path}/rootCA.crt${NC}"
#         return 0
#     else
#         echo -e "${RED}SSL certificate installation failed${NC}"
#         return 1
#     fi
# }

# Generate SSH key for Ansible to connect to Proxmox
generate-ssh-key() {
    echo "Generating SSH key for $1$2 at $3..."
    if [[ -f "$3/$4" && -f "$3/$4.pub" ]]; then
        echo -e "${YELLOW}SSH key file $3/$4 already exists. Existing keys will be used instead of generating new ones.${NC}"
    else
        ssh-keygen -t ed25519 -C "$1$2" -f "$3/$4" -q -N ""
        chmod -R u=rw,go= "$3/$4"
        chmod -R u=rw,go=r "$3/$4.pub"
        chown $(whoami):$(whoami) "$3/$4"
        chown $(whoami):$(whoami) "$3/$4.pub"

        echo -e "${GREEN}Successfully created SSH keys for $4 at $3:"
        find $3/$4*
        echo -e "${NC}"
    fi

    [[ "$6" =~ $YES_REGEX ]] && ssh-copy-id -o StrictHostKeyChecking=no -i "$3/$4.pub" "$1@$5"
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

    if [[ ! -d "$scriptRootPath/$terraform_temp_relative_path" ]]; then
        echo -e "${RED}Terraform temporary directory not found at: $scriptRootPath/$terraform_temp_relative_path${NC}"
        exit 1
    fi

    if [[ ! -d "$scriptRootPath/$terraform_templates_containers_relative_path" ]]; then
        echo -e "${RED}Terraform templates containers directory not found at: $scriptRootPath/$terraform_templates_containers_relative_path${NC}"
        exit 1
    fi

    if [[ ! -d "$scriptRootPath/$terraform_templates_vms_relative_path" ]]; then
        echo -e "${RED}Terraform templates VMs directory not found at: $scriptRootPath/$terraform_templates_vms_relative_path${NC}"
        exit 1
    fi

    token_id=$(grep -oP "proxmox_api_token_id: \K(.*)" ansible/variables/proxmox-infrastructure.yml)
    if [[ -z "$token_id" || "$token_id" == "" || "$token_id" == "''" || "$token_id" == '""' ]]; then
        echo -e "${RED}Proxmox API token ID is not set in ansible/variables/proxmox-infrastructure.yml.${NC}"
        exit 1
    fi

    token_secret=$(grep -oP "proxmox_api_token_secret: \K(.*)" ansible/variables/proxmox-infrastructure.yml)
    if [[ -z "$token_secret" || "$token_secret" == "" || "$token_secret" == "''" || "$token_secret" == '""' ]]; then
        echo -e "${RED}Proxmox API token secret is not set in ansible/variables/proxmox-infrastructure.yml.${NC}"
        exit 1
    fi
}

install-container() {
    containerName=$1

    echo "Deploying $containerName container using Ansible..."

    container_variables_path="$ansible_vars_relative_path/containers/$containerName-variables.yml"
    container_type=$(grep -oP 'container_type: "\K[^"]*' "$container_variables_path")
    mkdir -p "$terraform_instances_containers_relative_path/$container_type"
    cp $terraform_templates_containers_relative_path/*.tf $terraform_instances_containers_relative_path/$container_type/
    container_ssl_certs_path=$(grep -oP 'container_default_user_home_path: "\K[^"]*' "$container_variables_path")

    # Deploy the container using Terraform
    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/$containerName-variables.yml" \
            ansible/playbooks/containers/install-container.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    # Deploy an SSH key for the container
    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/$containerName-variables.yml" \
            ansible/playbooks/containers/configure-container-ssh.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    # Generate and deploy a self-signed SSL certificate to the container
    if [[ -n "$container_ssl_certs_path" ]]; then
        container_id=$(grep -oP 'container_id: \K\d+' "$container_variables_path")
        generate-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "$container_type" "$proxmox_network_subnet.$container_id"
        if install-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" \
                                            "$container_type" \
                                            "root" \
                                            "$proxmox_network_subnet.$container_id" \
                                            "$container_ssl_certs_path" \
                                            "$SSH_KEYS_PATH/${container_type}_id_ed25519"; then
            echo -e "${GREEN}SSL certificate installation completed successfully${NC}"
        else
            echo -e "${RED}SSL certificate installation failed.${NC}"
        fi
    else
        echo -e "${YELLOW}Skipping SSL certificate generation and installation for $containerName.${NC}"
    fi

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -i "./ansible/inventories/containers/$containerName-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/$containerName-variables.yml" \
            ansible/playbooks/containers/${containerName}-setup.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
}