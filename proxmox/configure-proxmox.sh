#!/bin/bash

source ./load-helper-functions.sh

if read -p "Do you want to update this system before starting? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    if sudo update-system -yes; then
        echo -e "${GREEN}System update completed successfully${NC}"
    else
        echo -e "${RED}System update failed.${NC}"
        exit 1
    fi
else
    echo -e "${YELLOW}Skipping system update.${NC}"
fi

# Generate and install self-signed SSL certificate
if read -p "Do you want to generate a self-signed SSL certificate and install it on the remote server? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    generate-self-signed-root-ssl-certificate "$SSL_CERTIFICATES_PATH"
    generate-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "proxmox" "$PROXMOX_SERVER_IP"

    if install-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "proxmox" "$PROXMOX_USER_ROOT" "$PROXMOX_SERVER_IP" "/etc/pve/local/pveproxy-ssl"; then
        echo -e "${GREEN}SSL certificate installation completed successfully${NC}"
        echo -e "${GREEN}Web UI should be accessible at: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}${NC}"
    else
        echo -e "${RED}SSL certificate installation failed. Web UI should still be accessible with the previous certificate.${NC}"
    fi
else
    echo -e "${YELLOW}Skipping SSL certificate generation.${NC}"
fi

# Generate and install SSH keys for the Proxmox root user
if read -p "Do you want to generate SSH keys for the Proxmox root user? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    if generate-ssh-key "${PROXMOX_USER_ROOT}" "@pam" "${SSH_KEYS_PATH}" "proxmox" "${PROXMOX_SERVER_IP}" -yes; then
        echo -e "${GREEN}SSH key generation completed successfully${NC}"
    else
        echo -e "${RED}SSH key generation failed.${NC}"
    fi
else
    echo -e "${YELLOW}Skipping SSH key generation.${NC}"
fi

if curl -k -s --max-time 10 "https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}" > /dev/null 2>&1; then
    echo -e "${GREEN}Web UI is accessible at: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}${NC}"
else
    echo -e "${YELLOW}Web UI may still be starting up. Please wait a moment and try accessing: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}${NC}"
    exit 1
fi

if read -p "Do you want to install Ansible on this system? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    if $(sudo install-ansible); then
        echo -e "${GREEN}Ansible installation completed successfully${NC}"
    else
        echo -e "${RED}Ansible installation failed.${NC}"
        exit 1
    fi
else
    echo -e "${YELLOW}Skipping Ansible installation.${NC}"
fi

# Define and validate configuration variables and directories
scriptRootPath=$(pwd)
terraform_dir="$scriptRootPath/terraform"

if [[ ! -d "$TEMP_DIR" ]]; then
    echo -e "${RED}Temporary directory not found at: $TMP_DIR${NC}"
    exit 1
fi

if [[ ! -d "$terraform_dir" ]]; then
    echo -e "${RED}Terraform directory not found at: $terraform_dir${NC}"
    exit 1
fi

ansible_dir="$scriptRootPath/ansible"
if [[ ! -d "$ansible_dir" ]]; then
    echo -e "${RED}Ansible directory not found at: $ansible_dir${NC}"
    exit 1
fi

variables_templates_dir="$scriptRootPath/ansible/variables/templates"
if [[ ! -d "$variables_templates_dir" ]]; then
    echo -e "${RED}Variables templates directory not found at: $variables_templates_dir${NC}"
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

# Update source-code-variables.yml with the defined paths
sed -i -E "s#temp_dir:.*#temp_dir: $scriptRootPath/$TEMP_DIR#" ansible/variables/source-code-variables.yml
sed -i -E "s#terraform_dir:.*#terraform_dir: $terraform_dir#" ansible/variables/source-code-variables.yml
sed -i -E "s#ansible_dir:.*#ansible_dir: $ansible_dir#" ansible/variables/source-code-variables.yml
sed -i -E "s#variable_templates_dir:.*#variable_templates_dir: $variables_templates_dir#" ansible/variables/source-code-variables.yml
sed -i -E "s#ansible_ssh_private_key_file=.*#ansible_ssh_private_key_file=$SSH_KEYS_PATH/proxmox#" ansible/inventories/inventory-root.ini

# Deploy the Plex container using Ansible
if read -p "Do you want to deploy the Plex container? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    echo -e "${YELLOW}Deploying Plex container using Ansible...${NC}"
    ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/plex-variables.yml" \
            ansible/playbooks/containers/install-container.yml

    ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/plex-variables.yml" \
            ansible/playbooks/containers/plex-setup.yml
else
    echo -e "${YELLOW}Skipping Plex container deployment.${NC}"
fi

# Deploy the HASS Virtual Machine using Ansible
if read -p "Do you want to deploy the HASS Virtual Machine? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    echo -e "${YELLOW}Deploying HASS Virtual Machine using Ansible...${NC}"
    ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/vms/hass-variables.yml" \
            ansible/playbooks/vms/install-vm.yml
else
    echo -e "${YELLOW}Skipping HASS Virtual Machine deployment.${NC}"
fi