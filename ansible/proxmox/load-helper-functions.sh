#!/bin/bash

# Constants that shouldn't be modified
YES_REGEX='^-?([Yy]([Ee][Ss])?)$'
TEMP_FOLDER="./tmp"
SSL_CERTIFICATES_PATH="$TEMP_FOLDER/ssl_certs"
SSH_KEYS_PATH="$TEMP_FOLDER/ssh_keys"
# ANSIBLE_SSH_PRIVATE_KEY_PATH="${TEMP_FOLDER}/ansible_ssh"
# ANSIBLE_SSH_PRIVATE_KEY_ROOT_FILE="${ANSIBLE_SSH_PRIVATE_KEY_PATH}/ansible-ssh-root-key"
# ANSIBLE_SSH_PRIVATE_KEY_USER_FILE="${ANSIBLE_SSH_PRIVATE_KEY_PATH}/ansible-ssh-user-key"
# rm -rf "$ANSIBLE_SSH_PRIVATE_KEY_PATH" && mkdir -p "$ANSIBLE_SSH_PRIVATE_KEY_PATH"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

# Update and Fully upgrade current host
update-system() {
    shouldUpgrade=0

    echo "Updating apt package lists..."
    apt update -y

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
        apt full-upgrade -y
    fi

    apt autoremove -y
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
    local remote_path="${5:-/etc/pve/local/pveproxy-ssl}"

    echo -e "${YELLOW}Installing SSL certificate on ${server_name}...${NC}"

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

    echo -e "${YELLOW}Creating full chain PEM file...${NC}"
    cat "${cert_path}/${server_name}.crt" "${cert_path}/rootCA.crt" > "${cert_path}/${server_name}.fullchain.pem"

    # Create backup and install script on remote server
    ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
        # Create backup of existing certificates
        if [[ -f '${remote_path}.pem' ]]; then
            cp '${remote_path}.pem' '${remote_path}.pem.backup-\$(date +%Y%m%d_%H%M%S)'
            echo 'Backed up existing certificate'
        fi

        if [[ -f '${remote_path}.key' ]]; then
            cp '${remote_path}.key' '${remote_path}.key.backup-\$(date +%Y%m%d_%H%M%S)'
            echo 'Backed up existing private key'
        fi

        # Create temporary files for validation
        mkdir -p /tmp/ssl_validation
    "

    # Copy certificate files to remote server
    scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.fullchain.pem" "${user}@${server_ip}:/tmp/ssl_validation/pveproxy-ssl.pem"
    scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${cert_path}/${server_name}.key" "${user}@${server_ip}:/tmp/ssl_validation/pveproxy-ssl.key"

    # Install and validate on remote server
    ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
        # Test certificate and key match
        cert_hash=\$(openssl x509 -noout -modulus -in '/tmp/ssl_validation/pveproxy-ssl.pem' | openssl md5)
        key_hash=\$(openssl rsa -noout -modulus -in '/tmp/ssl_validation/pveproxy-ssl.key' | openssl md5)

        if [[ \"\$cert_hash\" != \"\$key_hash\" ]]; then
            echo -e '${RED}Certificate and private key do not match${NC}'
            rm -rf /tmp/ssl_validation
            exit 1
        fi

        # Move validated files to final location
        cp '/tmp/ssl_validation/pveproxy-ssl.pem' '${remote_path}.pem'
        cp '/tmp/ssl_validation/pveproxy-ssl.key' '${remote_path}.key'

        # Set proper permissions
        chmod 640 '${remote_path}.pem'
        chmod 640 '${remote_path}.key'
        chown root:www-data '${remote_path}.pem'
        chown root:www-data '${remote_path}.key'

        # Clean up temporary files
        rm -rf /tmp/ssl_validation

        echo 'SSL certificate files installed successfully'
    "

    # Test configuration and restart service with rollback
    ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${user}@${server_ip}" "
        # Test pveproxy configuration
        if systemctl is-active --quiet pveproxy; then
            echo 'Stopping pveproxy service...'
            systemctl stop pveproxy
            sleep 2
        fi

        # Test if pveproxy can start with new certificates
        echo 'Testing pveproxy with new certificates...'
        if timeout 10 systemctl start pveproxy; then
            sleep 5
            if systemctl is-active --quiet pveproxy; then
                echo -e '${GREEN}Proxmox proxy started successfully with new certificates${NC}'
                # Test if web interface is responding
                if curl -k -s --max-time 5 https://localhost:8006 > /dev/null 2>&1; then
                    echo -e '${GREEN}Web interface is responding${NC}'
                else
                    echo -e '${YELLOW}Warning: Web interface may not be fully ready yet${NC}'
                fi
            else
                echo -e '${RED}Proxmox proxy failed to start properly${NC}'
                # Rollback
                echo 'Rolling back to previous certificates...'
                if ls '${remote_path}.pem.backup-'* 1> /dev/null 2>&1; then
                    latest_backup_pem=\$(ls -t '${remote_path}.pem.backup-'* | head -1)
                    latest_backup_key=\$(ls -t '${remote_path}.key.backup-'* | head -1)
                    cp \"\$latest_backup_pem\" '${remote_path}.pem'
                    cp \"\$latest_backup_key\" '${remote_path}.key'
                    systemctl start pveproxy
                    echo -e '${YELLOW}Rolled back to previous certificates${NC}'
                fi
                exit 1
            fi
        else
            echo -e '${RED}Failed to start pveproxy with new certificates${NC}'
            # Rollback
            echo 'Rolling back to previous certificates...'
            if ls '${remote_path}.pem.backup-'* 1> /dev/null 2>&1; then
                latest_backup_pem=\$(ls -t '${remote_path}.pem.backup-'* | head -1)
                latest_backup_key=\$(ls -t '${remote_path}.key.backup-'* | head -1)
                cp \"\$latest_backup_pem\" '${remote_path}.pem'
                cp \"\$latest_backup_key\" '${remote_path}.key'
                systemctl start pveproxy
                echo -e '${YELLOW}Rolled back to previous certificates${NC}'
            fi
            exit 1
        fi
    "

    if [[ $? -eq 0 ]]; then
        echo -e "${GREEN}SSL certificate installed successfully on ${server_name}${NC}"
        echo -e "${YELLOW}Please import the rootCA.crt file into your browser's trusted certificates${NC}"
        echo -e "${YELLOW}Certificate location: ${cert_path}/rootCA.crt${NC}"
        return 0
    else
        echo -e "${RED}SSL certificate installation failed${NC}"
        return 1
    fi
}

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

    apt update -y
    apt install -y software-properties-common
    add-apt-repository --yes --update ppa:ansible/ansible
    apt install -y ansible-core
    apt autoremove -y

    ansible --version
    ansible-galaxy collection install -r ./variables/requirements.yml
}

# This is a temporary function to copy the tmp folder into another one to pull the cert and trust them on my workstation, no automated calls to it
copy-temp-folder-with-more-permissions() {
    echo "Copying temporary folder to $1 with more permissions..."
    if [[ -d "./tmp" ]]; then
        cp -r "./tmp" "./tmp_backup"
        chmod -R u=rwX,go=rX "./tmp_backup"
        chown -R $(whoami):$(whoami) "./tmp_backup"
        echo -e "${GREEN}Temporary folder copied successfully to $1.${NC}"
    else
        echo -e "${RED}Temporary folder does not exist: $TEMP_FOLDER${NC}"
    fi
}