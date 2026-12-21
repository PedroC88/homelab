#!/bin/bash

source ./load-helper-functions.sh

if [[ "$(basename "$(pwd)")" != "proxmox" ]]; then
    echo -e "${RED}Error: Script must be run from the root of the 'proxmox' project directory.${NC}"
    exit 1
fi

deploymentSettings=./configure-proxmox.yml
extensionSettings=./configure-proxmox-extension.yml
if [[ ! -f "$deploymentSettings" || ! -r "$deploymentSettings" ]]; then
    echo "Deployment settings file $deploymentSettings is missing or unreadable." >&2
    exit 1
fi
if [[ -e "$extensionSettings" || -L "$extensionSettings" ]]; then
    if [[ ! -f "$extensionSettings" || ! -r "$extensionSettings" ]]; then
        echo "Extension settings file $extensionSettings is not a readable file." >&2
        exit 1
    fi
fi

settings_files=("$deploymentSettings")
if [[ -f "$extensionSettings" ]]; then
    settings_files+=("$extensionSettings")
fi
if ! deployment_plan=$(python3 ./load-deployments.py "${settings_files[@]}"); then
    exit 1
fi
mapfile -t deployment_lines <<< "$deployment_plan"
required_secret_names="proxmox_api_token_id,proxmox_api_token_secret${deployment_lines[0]#secrets}"
deployments=("${deployment_lines[@]:1}")

deployment-setting() {
    local setting=$1
    local settings_file=$deploymentSettings
    if [[ -f "$extensionSettings" ]] && grep -q -E "^${setting}:" "$extensionSettings"; then
        settings_file=$extensionSettings
    fi
    grep -E "^${setting}: yes" "$settings_file"
}

ifSkipSilently=$(deployment-setting skipSilently)
ifUpdateSystem=$(deployment-setting updateSystem)
ifGenerateProxmoxSslCert=$(deployment-setting generateProxmoxSslCert)
ifGenerateProxmoxSshKey=$(deployment-setting generateProxmoxSshKey)
ifDeployFirewalls=$(deployment-setting deployFirewalls)
ifUpdateContainers=$(deployment-setting updateContainers)
ifInstallAnsible=$(deployment-setting installAnsible)
ifUpdateProxmoxDataCenterSettings=$(deployment-setting updateProxmoxDataCenterSettings)

secrets_file="$PWD/ansible/variables/secrets.yml"
if [[ ! -r "$secrets_file" ]]; then
    echo -e "${RED}Required secrets file $secrets_file is missing or unreadable.${NC}" >&2
    echo "If absent, create $secrets_file from ansible/variables/secrets.example.yml; otherwise correct its permissions. Set the required values and run chmod 600 on it. See docs/ansible.md." >&2
    exit 1
fi
if ! command -v ansible-playbook >/dev/null 2>&1; then
    echo -e "${RED}Ansible is required to validate secrets. Install Ansible, then rerun the deployment.${NC}" >&2
    exit 1
fi
if ! HOMELAB_SECRETS_FILE="$secrets_file" HOMELAB_REQUIRED_SECRET_NAMES="$required_secret_names" \
        ansible-playbook -i localhost, \
        ansible/playbooks/proxmox/validate-secrets.yml; then
    exit 1
fi
secret_args=(-e "@$secrets_file")

if [[ ! -z $ifUpdateSystem ]]; then
    if update-system -yes; then
        echo -e "${GREEN}System update completed successfully${NC}"
    else
        echo -e "${RED}System update failed.${NC}"
        exit 1
    fi
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping system update.${NC}"
fi

# Generate and install self-signed SSL certificate
if [[ ! -z $ifGenerateProxmoxSslCert ]]; then
    if [[ -z "$PROXMOX_NODE" ]]; then
        echo "Proxmox node name is missing from ansible/variables/proxmox-infrastructure.yml." >&2
        exit 1
    fi
    if ! generate-self-signed-root-ssl-certificate "$SSL_CERTIFICATES_PATH"; then
        echo "Failed to generate or reuse the root CA." >&2
        exit 1
    fi
    if ! generate-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "$PROXMOX_NODE" "$PROXMOX_SERVER_IP"; then
        echo "Failed to generate the SSL certificate for $PROXMOX_NODE." >&2
        exit 1
    fi

    if install-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "$PROXMOX_NODE" "$PROXMOX_USER_ROOT" "$PROXMOX_SERVER_IP" "/etc/pve/local/pveproxy-ssl" "$SSH_KEYS_PATH/proxmox_id_ed25519"; then
        ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -i "$SSH_KEYS_PATH/proxmox_id_ed25519" "${PROXMOX_USER_ROOT}@${PROXMOX_SERVER_IP}" "
            systemctl restart pveproxy
        "
        echo -e "${GREEN}SSL certificate installation completed successfully${NC}"
        echo -e "${GREEN}Web UI should be accessible at: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}${NC}"
    else
        echo -e "${RED}SSL certificate installation failed. Web UI should still be accessible with the previous certificate.${NC}"
    fi
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping SSL certificate generation.${NC}"
fi

# Generate and install SSH keys for the Proxmox root user
if [[ ! -z $ifGenerateProxmoxSshKey ]]; then
    if generate-ssh-key "${PROXMOX_USER_ROOT}" "@pam" "${SSH_KEYS_PATH}" "proxmox" "${PROXMOX_SERVER_IP}" -yes; then
        echo -e "${GREEN}SSH key generation completed successfully${NC}"
    else
        echo -e "${RED}SSH key generation failed.${NC}"
    fi
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping SSH key generation.${NC}"
fi

if curl -k -s --max-time 10 "https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}" > /dev/null 2>&1; then
    echo -e "${GREEN}Web UI is accessible at: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}${NC}"
else
    echo -e "${YELLOW}Web UI may still be starting up. Please wait a moment and try accessing: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}${NC}"
    exit 1
fi

if [[ ! -z $ifDeployFirewalls ]]; then
    echo "Deploying Proxmox Firewalls..."
    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            ansible/playbooks/proxmox/deploy-firewall.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Proxmox Firewall deployment.${NC}"
fi

if [[ ! -z $ifUpdateContainers ]]; then
    echo "Updating Proxmox host and containers..."
    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            ansible/playbooks/proxmox/update-services.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Proxmox host and container updates.${NC}"
fi

if [[ ! -z $ifInstallAnsible ]]; then
    if install-ansible; then
        echo -e "${GREEN}Ansible installation completed successfully${NC}"
    else
        echo -e "${RED}Ansible installation failed.${NC}"
        exit 1
    fi
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Ansible installation.${NC}"
fi

# Define and validate configuration variables and directories, and update the variables files with those paths
scriptRootPath=$(pwd)
if ! validate-paths $scriptRootPath; then exit 1; fi

sed -i -E "s#temp_dir:.*#temp_dir: $scriptRootPath/$TEMP_DIR#" ansible/variables/source-code-variables.yml
sed -i -E "s#ansible_dir:.*#ansible_dir: $scriptRootPath/$ansible_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#variable_templates_dir:.*#variable_templates_dir: $scriptRootPath/$variables_templates_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#ansible_inventories_dir:.*#ansible_inventories_dir: $scriptRootPath/$ansible_inventories_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#ansible_ssh_private_key_file=.*#ansible_ssh_private_key_file=$SSH_KEYS_PATH/proxmox_id_ed25519#" ansible/inventories/pve1-inventory.ini
sed -i -E "s#terraform_dir:.*#terraform_dir: $scriptRootPath/$terraform_relative_path#" ansible/variables/source-code-variables.yml
sed -i -E "s#terraform_templates_vms_dir:.*#terraform_templates_vms_dir: $scriptRootPath/$terraform_instances_vms_relative_path#" ansible/variables/source-code-variables.yml

if [[ ! -z $ifUpdateProxmoxDataCenterSettings ]]; then
    echo "Updating Proxmox DataCenter configuration..."
    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            ansible/playbooks/proxmox/configure-storage.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            ansible/playbooks/proxmox/enable-passthrough.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Proxmox DataCenter configuration update.${NC}"
fi

for deployment in "${deployments[@]}"; do
    IFS=$'\t' read -r deployment_name deployment_type deployment_enabled <<< "$deployment"
    if [[ "$deployment_enabled" != true ]]; then
        if [[ ! $ifSkipSilently ]]; then
            echo -e "${YELLOW}Skipping $deployment_name.${NC}"
        fi
        continue
    fi

    case "$deployment_name" in
    trueNAS)
    deploy-vm "trueNAS" || exit 1

    echo -e "${YELLOW}****************************************************************************
TrueNAS Virtual Machine deployment completed successfully.
Before continuing, ensure to complete the following steps:
1. Manually install TrueNAS on the VM
  1.a The ISO should already be mounted to the VM's CD/DVD drive
  1.b Follow the official installation guide: https://www.truenas.com/docs/scale/25.10/gettingstarted/install/
2. Make sure the trueNAS web interface is accessible on the following IP: ${PROXMOX_NETWORK_SUBNET}.$vm_id
3. Generate an API key for the TrueNAS VM to allow Ansible to manage it (required for automatic storage configuration)
    3.a Enter the API key at the storage configuration prompt, or set nas_app_manager_api_key in ansible/variables/secrets.yml
4. Create a default dataset and update the nas_default_pool variable in ansible/variables/nas-infrastructure.yml with the name of that dataset (e.g. NAS)
5. Create a SMB share called plex (if deploying the Plex or torrents containers)
6. Create a User called plex with rwx access to the plex share (make note of the user password, you will be prompted for it later)
7. Optionally configure the TrueNAS VM to use an SSL certificate for secure access (via the web UI)
   7.a Check ${SSL_CERTIFICATES_PATH}/trueNAS.crt and trueNAS.key before importing them
7. Optionally configure alerts for the TrueNAS VM to notify you of any issues.
****************************************************************************${NC}"

    ;;
    truenas_storage)
    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -i "./ansible/inventories/nas-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            -e "@./ansible/variables/nas-infrastructure.yml" \
            -e "@./ansible/variables/vms/trueNAS-variables.yml" \
            ansible/playbooks/vms/trueNAS-setup.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
    ;;
    monitor)
    echo "Enabling Proxmox hardware monitoring..."
    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            ansible/playbooks/proxmox/enable-hardware-monitoring.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi

    deploy-container "monitor" || exit 1
    ;;
    hass)
    echo "Deploying HASS Virtual Machine using Ansible..."

    vmName=$(grep -oP 'vm_type: "\K[^"]*' "$ansible_vars_relative_path/vms/hass-variables.yml")
    mkdir -p "$terraform_instances_vms_relative_path/$vmName"
    cp $terraform_templates_vms_relative_path/*.tf $terraform_instances_vms_relative_path/$vmName/

    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            -e "@./ansible/variables/vms/hass-variables.yml" \
            ansible/playbooks/vms/install-virtual-machine.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
    ;;
    mount_points)
    echo "Configuring mount points for containers..."
    nas_server_ip=$(grep -oP 'nas_server_ip: "\K[^"]*' "$ansible_vars_relative_path/proxmox-infrastructure.yml")

    if ! ansible-playbook \
            -i "./ansible/inventories/pve1-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/proxmox-infrastructure.yml" \
            "${secret_args[@]}" \
            -e "truenas_server_ip=$nas_server_ip" \
            ansible/playbooks/proxmox/configure-mount-points.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
    ;;
    plex)
    echo -e "${RED}The Plex container deployment section has been temporarily disabled because it needs to implement the deploy-container function${NC}"

    # echo "Deploying Plex container using Ansible..."

    # containerName=$(grep -oP 'container_name: "\K[^"]*' "$ansible_vars_relative_path/containers/plex-variables.yml")
    # mkdir -p "$terraform_instances_containers_relative_path/$containerName"
    # cp $terraform_templates_containers_relative_path/*.tf $terraform_instances_containers_relative_path/$containerName/

    # if ! ansible-playbook \
    #         -i "./ansible/inventories/pve1-inventory.ini" \
    #         -e "@./ansible/variables/source-code-variables.yml" \
    #         -e "@./ansible/variables/proxmox-infrastructure.yml" \
    #         -e "@./ansible/variables/containers/plex-variables.yml" \
    #         ansible/playbooks/containers/deploy-container.yml; then
    #     echo -e "$FINAL_MESSAGE_ERROR"
    #     exit 1
    # fi

    # if ! ansible-playbook \
    #         -i "./ansible/inventories/pve1-inventory.ini" \
    #         -e "@./ansible/variables/source-code-variables.yml" \
    #         -e "@./ansible/variables/proxmox-infrastructure.yml" \
    #         -e "@./ansible/variables/containers/plex-variables.yml" \
    #         ansible/playbooks/containers/plex-setup.yml; then
    #     echo -e "$FINAL_MESSAGE_ERROR"
    #     exit 1
    # fi
    ;;
    *)
        case "$deployment_type" in
            vm) deploy-vm "$deployment_name" true || exit 1 ;;
            lxc) deploy-container "$deployment_name" || exit 1 ;;
        esac
    ;;
    esac
done

# -- No more code after this line --
# ---------- FINAL MESSAGE ----------
echo -e "$FINAL_MESSAGE_SUCCESS"