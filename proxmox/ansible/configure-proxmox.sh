#!/bin/bash

# User-editable variables
PROXMOX_SERVER_IP_BASE="192.168.4"
PROXMOX_SERVER_FIRST_IP=99 # This and NEXT_CONTAINER_ID are the same and should be merged
PROXMOX_SERVER_IP="${PROXMOX_SERVER_IP_BASE}.${PROXMOX_SERVER_FIRST_IP}"
PROXMOX_SERVER_PORT="8006"
NEXT_CONTAINER_ID=$(($PROXMOX_SERVER_FIRST_IP + 1))
PROXMOX_USER_ROOT="root"
PROXMOX_USER_ANSIBLE="ansible"
CURRENT_USER=$(whoami)

source ./load-helper-functions.sh
#rm -rf "$TEMP_FOLDER" && mkdir -p "$SSL_CERTIFICATES_PATH" && mkdir -p "$SSH_KEYS_PATH" ## This line should be deleted, to avoid regenerating the keys every time the script is run

#update-system -yes

if read -p "Do you want to generate a self-signed SSL certificate and install it on the remote server? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    generate-self-signed-root-ssl-certificate "$SSL_CERTIFICATES_PATH"
    generate-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "proxmox" "$PROXMOX_SERVER_IP"

    if install-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "proxmox" "$PROXMOX_USER_ROOT" "$PROXMOX_SERVER_IP" "/etc/pve/local/pveproxy-ssl"; then
        echo -e "${GREEN}SSL certificate installation completed successfully${NC}"
        echo -e "${YELLOW}Web UI should be accessible at: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}${NC}"
    else
        echo -e "${RED}SSL certificate installation failed. Web UI should still be accessible with the previous certificate.${NC}"
        echo -e "${YELLOW}You can continue with SSH key generation...${NC}"
    fi
else
    echo "Skipping SSL certificate generation."
fi

if read -p "Do you want to generate SSH keys for the Proxmox root user? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    generate-ssh-key "${PROXMOX_USER_ROOT}" "@pam" "${SSH_KEYS_PATH}" "proxmox" "${PROXMOX_SERVER_IP}" -yes
else
    echo "Skipping SSH key generation."
fi
generate-ssh-key "${PROXMOX_USER_ROOT}" "@pam" "${SSH_KEYS_PATH}" "proxmox" "${PROXMOX_SERVER_IP}" -yes

# Remove the manual restart - it's handled by the install function now
echo -e "${GREEN}Configuration completed. Testing web UI access...${NC}"
if curl -k -s --max-time 10 "https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}" > /dev/null 2>&1; then
    echo -e "${GREEN}Web UI is accessible at: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}${NC}"
else
    echo -e "${YELLOW}Web UI may still be starting up. Please wait a moment and try accessing: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}${NC}"
    exit 1
fi

# Install Ansible and configure ansible user in remote host
#install-ansible

# Download latest Ubuntu LXC template on Proxmox
# echo -e "${YELLOW}Creating container with ID ${NEXT_CONTAINER_ID}...${NC}"
# ansible-playbook -i ./inventories/inventory-root.ini \
#     --extra-vars "container_template_filter=ubuntu" \
#     --extra-vars "@./variables/proxmox-infrastructure.yml" \
#     --extra-vars "@./variables/containers/plex-variables.yml" \
#     --extra-vars "container_id=${NEXT_CONTAINER_ID}" \
#     ./playbooks/containers/install-container.yml

# PLEX_SERVER_IP="${PROXMOX_SERVER_IP_BASE}.${NEXT_CONTAINER_ID}"
# if read -p "Do you want to generate a self-signed SSL certificate and install it on the Plex server? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
#     # generate-self-signed-root-ssl-certificate "$SSL_CERTIFICATES_PATH"
#     generate-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "plex" "$PLEX_SERVER_IP"
#     install-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "plex" "$PROXMOX_USER_ROOT" "$PLEX_SERVER_IP"

#     # echo -e "${YELLOW}You should trust the new certificates to be accepted by the local servers before connecting to the remote server.${NC}"
#     # echo -e "Press enter to start a new SSH session to the remote server to test the SSL certificate..."
#     # read -r
#     # ssh "${PROXMOX_USER_ROOT}"@"${PROXMOX_SERVER_IP}" "exit"
# else
#     echo "Skipping SSL certificate generation."
# fi

# ansible-playbook -i ./inventories/inventory-root.ini \
#     --extra-vars "container_template_filter=ubuntu" \
#     --extra-vars "@./variables/proxmox-infrastructure.yml" \
#     --extra-vars "@./variables/containers/plex-variables.yml" \
#     --extra-vars "container_id=${NEXT_CONTAINER_ID}" \
#     --extra-vars "reboot_container=true" \
#     ./playbooks/containers/setup/plex-setup.yml

# ===================================================================
# Deploy Container with New Terraform Workflow
# ===================================================================

# Create container using the new Terraform-based workflow
echo -e "${YELLOW}Creating container with ID ${NEXT_CONTAINER_ID} using new Terraform workflow...${NC}"
cd ./playbooks/containers
ansible-playbook -i ../../inventories/inventory-root.ini \
    --extra-vars "container_type=plex" \
    --extra-vars "container_template_filter=ubuntu" \
    --extra-vars "container_id=${NEXT_CONTAINER_ID}" \
    install-container.yml

# Return to original directory
cd ../..

# Optional: Run container setup if needed
if read -p "Do you want to run the Plex container setup? [y/N]: " response; [[ "$response" =~ $YES_REGEX ]]; then
    echo -e "${YELLOW}Running Plex container setup...${NC}"
    ansible-playbook -i ./inventories/inventory-root.ini \
        --extra-vars "container_template_filter=ubuntu" \
        --extra-vars "@./variables/proxmox-infrastructure.yml" \
        --extra-vars "@./variables/containers/plex-variables.yml" \
        --extra-vars "container_id=${NEXT_CONTAINER_ID}" \
        --extra-vars "reboot_container=true" \
        ./playbooks/containers/setup/plex-setup.yml
else
    echo "Skipping Plex container setup."
fi

echo -e "${GREEN}Container deployment completed with new Terraform workflow!${NC}"
echo -e "${YELLOW}Container should be accessible at: http://${PROXMOX_SERVER_IP_BASE}.${NEXT_CONTAINER_ID}${NC}"

