#!/bin/bash

source ./load-helper-functions.sh

#update-system -yes

# Generate and install self-signed SSL certificate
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

# Generate and install SSH keys for the Proxmox root user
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