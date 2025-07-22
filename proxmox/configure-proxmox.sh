#!/bin/bash

source ./load-helper-functions.sh

if read -p "Do you want to update this system before starting? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    if update-system -yes; then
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
    if install-ansible; then
        echo -e "${GREEN}Ansible installation completed successfully${NC}"
    else
        echo -e "${RED}Ansible installation failed.${NC}"
        exit 1
    fi
else
    echo -e "${YELLOW}Skipping Ansible installation.${NC}"
fi

# Define and validate configuration variables and directories, and update the variables files with those paths
scriptRootPath=$(pwd)
if ! validate-paths $scriptRootPath; then exit 1; fi

sed -i -E "s#temp_dir:.*#temp_dir: $scriptRootPath/$TEMP_DIR#" ansible/variables/source-code-variables.yml
sed -i -E "s#ansible_dir:.*#ansible_dir: $scriptRootPath/$ansible_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#variable_templates_dir:.*#variable_templates_dir: $scriptRootPath/$variables_templates_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#ansible_inventories_dir:.*#ansible_inventories_dir: $scriptRootPath/$ansible_inventories_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#ansible_ssh_private_key_file=.*#ansible_ssh_private_key_file=$SSH_KEYS_PATH/proxmox#" ansible/inventories/inventory-root.ini
sed -i -E "s#terraform_dir:.*#terraform_dir: $scriptRootPath/$terraform_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#terraform_temp_dir:.*#terraform_temp_dir: $scriptRootPath/$terraform_temp_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#terraform_templates_containers_dir:.*#terraform_templates_containers_dir: $scriptRootPath/$terraform_instances_containers_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#terraform_templates_vms_dir:.*#terraform_templates_vms_dir: $scriptRootPath/$terraform_instances_vms_relative_path#" ansible/variables/source-code-variables.yml

if read -p "Do you want to update the Proxmox DataCenter configuration? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    echo "Updating Proxmox DataCenter configuration..."
    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            ansible/playbooks/proxmox/configure-storage.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            ansible/playbooks/proxmox/enable-passthrough.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
else
    echo -e "${YELLOW}Skipping Proxmox DataCenter configuration update.${NC}"
fi

# Deploy the TrueNAS Virtual Machine using Ansible
proxmox_network_subnet=$(grep -oP 'proxmox_network_subnet: \"\K[^"]*' $ansible_vars_relative_path/proxmox-infrastructure.yml)
trueNAS_id=$(grep -oP 'vm_id: \K\d+' $ansible_vars_relative_path/vms/trueNAS-variables.yml)
if read -p "Do you want to deploy the TrueNAS Virtual Machine? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    echo "Deploying TrueNAS Virtual Machine using Ansible..."

    vmName=$(grep -oP 'vm_type: "\K[^"]*' "$ansible_vars_relative_path/vms/trueNAS-variables.yml")
    mkdir -p "$terraform_instances_vms_relative_path/$vmName"
    cp $terraform_templates_vms_relative_path/*.tf $terraform_instances_vms_relative_path/$vmName/

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/vms/trueNAS-variables.yml" \
            ansible/playbooks/vms/install-virtual-machine.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/vms/trueNAS-variables.yml" \
            ansible/playbooks/vms/trueNAS-setup.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    echo -e "${YELLOW}****************************************************************************
TrueNAS Virtual Machine deployment completed successfully.
Before continuing, please ensure to complete the following steps:
1. Manually install the TrueNAS ISO on the VM.
2. Configure your storage as desired
3. Create a SMB share called plex
4. Create a User called plex with rwx access to the plex share (make note of the user password, you will be prompted for it later)
5. Make sure the trueNAS web interface is accessible on the following IP: $proxmox_network_subnet.$trueNAS_id
****************************************************************************${NC}"
else
    echo -e "${YELLOW}Skipping TrueNAS Virtual Machine deployment.${NC}"
fi

# Configure mount points for containers using Ansible
if read -p "Do you want to configure the mount points for the containers? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    echo "Configuring mount points for containers..."

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "truenas_server_ip=$proxmox_network_subnet.$trueNAS_id" \
            ansible/playbooks/proxmox/configure-mount-points.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
else
    echo -e "${YELLOW}Skipping mount points configuration.${NC}"
fi

# Deploy the HASS Virtual Machine using Ansible
if read -p "Do you want to deploy the HASS Virtual Machine? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    echo "Deploying HASS Virtual Machine using Ansible..."

    vmName=$(grep -oP 'vm_type: "\K[^"]*' "$ansible_vars_relative_path/vms/hass-variables.yml")
    mkdir -p "$terraform_instances_vms_relative_path/$vmName"
    cp $terraform_templates_vms_relative_path/*.tf $terraform_instances_vms_relative_path/$vmName/

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/vms/hass-variables.yml" \
            ansible/playbooks/vms/install-virtual-machine.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
else
    echo -e "${YELLOW}Skipping HASS Virtual Machine deployment.${NC}"
fi

# Deploy the Plex container using Ansible
if read -p "Do you want to deploy the Plex container? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    echo "Deploying Plex container using Ansible..."

    containerName=$(grep -oP 'container_type: "\K[^"]*' "$ansible_vars_relative_path/containers/plex-variables.yml")
    mkdir -p "$terraform_instances_containers_relative_path/$containerName"
    cp $terraform_templates_containers_relative_path/*.tf $terraform_instances_containers_relative_path/$containerName/

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/plex-variables.yml" \
            ansible/playbooks/containers/install-container.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/plex-variables.yml" \
            ansible/playbooks/containers/plex-setup.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
else
    echo -e "${YELLOW}Skipping Plex container deployment.${NC}"
fi

# Deploy the Torrents container using Ansible
if read -p "Do you want to deploy the Torrents container? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    echo "Deploying Torrents container using Ansible..."

    container_variables_path="$ansible_vars_relative_path/containers/torrents-variables.yml"
    container_type=$(grep -oP 'container_type: "\K[^"]*' "$container_variables_path")
    mkdir -p "$terraform_instances_containers_relative_path/$container_type"
    cp $terraform_templates_containers_relative_path/*.tf $terraform_instances_containers_relative_path/$container_type/

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/torrents-variables.yml" \
            ansible/playbooks/containers/install-container.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/torrents-variables.yml" \
            ansible/playbooks/containers/configure-container-ssh.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    if ! ansible-playbook \
            -i "./ansible/inventories/inventory-root.ini" \
            -i "./ansible/inventories/containers/torrents-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            -e "@./ansible/variables/containers/torrents-variables.yml" \
            ansible/playbooks/containers/torrents-setup.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    container_id=$(grep -oP 'container_id: \K\d+' "$container_variables_path")
    # container_user=$(grep -oP 'container_default_user: "\K[^"]*' "$container_variables_path")
    container_ssl_certs_path=$(grep -oP 'container_default_user_home_path: "\K[^"]*' "$container_variables_path")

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
    echo -e "${YELLOW}Skipping Torrents container deployment.${NC}"
fi

echo -e "$FINAL_MESSAGE_SUCCESS"
