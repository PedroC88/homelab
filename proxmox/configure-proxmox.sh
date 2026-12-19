#!/bin/bash

source ./load-helper-functions.sh

if [[ "$(basename "$(pwd)")" != "proxmox" ]]; then
    echo -e "${RED}Error: Script must be run from the root of the 'proxmox' project directory.${NC}"
    exit 1
fi

deploymentSettings=./configure-proxmox.yml
ifSkipSilently=$(grep -E '^skipSilently: yes' "$deploymentSettings")
ifUpdateSystem=$(grep -E '^updateSystem: yes' "$deploymentSettings")
ifGenerateProxmoxSslCert=$(grep -E '^generateProxmoxSslCert: yes' "$deploymentSettings")
ifGenerateProxmoxSshKey=$(grep -E '^generateProxmoxSshKey: yes' "$deploymentSettings")
ifDeployFirewalls=$(grep -E '^deployFirewalls: yes' "$deploymentSettings")
ifUpdateContainers=$(grep -E '^updateContainers: yes' "$deploymentSettings")
ifInstallAnsible=$(grep -E '^installAnsible: yes' "$deploymentSettings")
ifUpdateProxmoxDataCenterSettings=$(grep -E '^updateProxmoxDataCenterSettings: yes' "$deploymentSettings")
ifDeployTrueNasVM=$(grep -E '^deployTrueNasVM: yes' "$deploymentSettings")
ifConfigureTrueNasStorage=$(grep -E '^configureTrueNasStorage: yes' "$deploymentSettings")
ifDeployProxmoxBackupServer=$(grep -E '^deployProxmoxBackupServer: yes' "$deploymentSettings")
ifEnableProxmoxHardwareMonitoring=$(grep -E '^enableProxmoxHardwareMonitoring: yes' "$deploymentSettings")
ifDeployNginxProxy=$(grep -E '^deployNginxProxy: yes' "$deploymentSettings")
ifDeployCloudflare=$(grep -E '^deployCloudflare: yes' "$deploymentSettings")
ifDeployWindscribeVM=$(grep -E '^deployWindscribeVM: yes' "$deploymentSettings")
ifDeployOpenRGBContainer=$(grep -E '^deployOpenRGBContainer: yes' "$deploymentSettings")
ifDeployGetHomepageContainer=$(grep -E '^deployGetHomepageContainer: yes' "$deploymentSettings")
ifDeployHassVM=$(grep -E '^deployHassVM: yes' "$deploymentSettings")
ifConfigureMountPoints=$(grep -E '^configureMountPoints: yes' "$deploymentSettings")
ifDeployPlexContainer=$(grep -E '^deployPlexContainer: yes' "$deploymentSettings")
ifDeployTorrentsContainer=$(grep -E '^deployTorrentsContainer: yes' "$deploymentSettings")
ifDeployArrSuiteContainer=$(grep -E '^deployArrSuiteContainer: yes' "$deploymentSettings")
ifDeployFireFlyContainer=$(grep -E '^deployFireFlyContainer: yes' "$deploymentSettings")
ifDeployAiContainer=$(grep -E '^deployAiContainer: yes' "$deploymentSettings")
ifDeployFireflyIntegratorContainer=$(grep -E '^deployFireflyIntegratorContainer: yes' "$deploymentSettings")
ifDeployEnteContainer=$(grep -E '^deployEnteContainer: yes' "$deploymentSettings")
ifDeployEntePostInstallSetup=$(grep -E '^deployEntePostInstallSetup: yes' "$deploymentSettings")
ifDeployKaliVM=$(grep -E '^deployKaliVM: yes' "$deploymentSettings")
ifDeployNextCloudContainer=$(grep -E '^deployNextCloudContainer: yes' "$deploymentSettings")
ifDeployMailcowVM=$(grep -E '^deployMailcowVM: yes' "$deploymentSettings")
ifDeployChartinSites=$(grep -E '^deployChartinSites: yes' "$deploymentSettings")
ifDeployCharterNextCloud=$(grep -E '^deployCharterNextCloud: yes' "$deploymentSettings")
ifDeployPaperlessNgx=$(grep -E '^deployPaperlessNgx: yes' "$deploymentSettings")
ifDeployN8nContainer=$(grep -E '^deployN8nContainer: yes' "$deploymentSettings")

secrets_file="$PWD/ansible/variables/secrets.yml"
secret_args=()

required_secrets=()
for deployment in \
    "$ifDeployTrueNasVM" "$ifDeployProxmoxBackupServer" "$ifEnableProxmoxHardwareMonitoring" \
    "$ifDeployNginxProxy" "$ifDeployCloudflare" "$ifDeployWindscribeVM" \
    "$ifDeployOpenRGBContainer" "$ifDeployGetHomepageContainer" "$ifDeployHassVM" \
    "$ifDeployTorrentsContainer" "$ifDeployArrSuiteContainer" "$ifDeployFireFlyContainer" \
    "$ifDeployAiContainer" "$ifDeployFireflyIntegratorContainer" "$ifDeployEnteContainer" \
    "$ifDeployKaliVM" "$ifDeployNextCloudContainer" "$ifDeployMailcowVM" \
    "$ifDeployChartinSites" "$ifDeployCharterNextCloud" "$ifDeployPaperlessNgx" \
    "$ifDeployN8nContainer"; do
    if [[ -n "$deployment" ]]; then
        required_secrets+=(proxmox_api_token_id proxmox_api_token_secret)
        break
    fi
done

if [[ -n "$ifDeployCloudflare" ]]; then
    required_secrets+=(public_domain_provider_tunnel_installer_token)
fi
if [[ -n "$ifConfigureTrueNasStorage$ifDeployEnteContainer$ifDeployNextCloudContainer$ifDeployCharterNextCloud$ifDeployPaperlessNgx" ]]; then
    required_secrets+=(nas_app_manager_api_key)
fi
if [[ -n "$ifDeployNginxProxy" ]]; then
    required_secrets+=(grafana_edit_token)
fi
if ((${#required_secrets[@]})); then
    if [[ ! -r "$secrets_file" ]]; then
        echo -e "${RED}Required secrets file $secrets_file is missing or unreadable.${NC}" >&2
        echo "If absent, create $secrets_file from ansible/variables/secrets.example.yml; otherwise correct its permissions. Set the required values and run chmod 600 on it. See docs/ansible.md." >&2
        exit 1
    fi
    if ! command -v ansible-playbook >/dev/null 2>&1; then
        echo -e "${RED}Ansible is required to validate secrets. Install Ansible, then rerun the deployment.${NC}" >&2
        exit 1
    fi
    required_secret_names=$(IFS=,; echo "${required_secrets[*]}")
    if ! HOMELAB_SECRETS_FILE="$secrets_file" HOMELAB_REQUIRED_SECRET_NAMES="$required_secret_names" \
            ansible-playbook -i localhost, \
            ansible/playbooks/proxmox/validate-secrets.yml; then
        exit 1
    fi
    secret_args=(-e "@$secrets_file")
fi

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
    generate-self-signed-root-ssl-certificate "$SSL_CERTIFICATES_PATH"
    generate-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "proxmox" "$PROXMOX_SERVER_IP"

    if install-self-signed-ssl-certificate "$SSL_CERTIFICATES_PATH" "proxmox" "$PROXMOX_USER_ROOT" "$PROXMOX_SERVER_IP" "/etc/pve/local/pveproxy-ssl"; then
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

# Deploy the TrueNAS Virtual Machine using Ansible
if [[ ! -z $ifDeployTrueNasVM ]]; then
    deploy-vm "trueNAS" || exit 1

    vm_id=$(grep -oP 'vm_id: \K\d+' $ansible_vars_relative_path/vms/trueNAS-variables.yml)

    echo -e "${YELLOW}****************************************************************************
TrueNAS Virtual Machine deployment completed successfully.
Before continuing, ensure to complete the following steps:
1. Manually install TrueNAS on the VM
  1.a The ISO should already be mounted to the VM's CD/DVD drive
  1.b Follow the official installation guide: https://www.truenas.com/docs/scale/25.10/gettingstarted/install/
2. Make sure the trueNAS web interface is accessible on the following IP: ${PROXMOX_NETWORK_SUBNET}.$vm_id
3. Generate an API key for the TrueNAS VM to allow Ansible to manage it (required for automatic storage configuration)
    3.a Set nas_app_manager_api_key in ansible/variables/secrets.yml to the generated API key
4. Create a default dataset and update the nas_default_pool variable in ansible/variables/nas-infrastructure.yml with the name of that dataset (e.g. NAS)
5. Create a SMB share called plex (if deploying the Plex or torrents containers)
6. Create a User called plex with rwx access to the plex share (make note of the user password, you will be prompted for it later)
7. Optionally configure the TrueNAS VM to use an SSL certificate for secure access (via the web UI)
   7.a A self-signed certificate is already generated at ${SSL_CERTIFICATES_PATH}
7. Optionally configure alerts for the TrueNAS VM to notify you of any issues.
****************************************************************************${NC}"

elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping TrueNAS Virtual Machine deployment.${NC}"
fi

# Configure TrueNAS storage using Ansible
if [[ ! -z $ifConfigureTrueNasStorage ]]; then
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
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping TrueNAS storage configuration.${NC}"
fi

# Deploy the Proxmox Backup Server container using Ansible
if [[ ! -z $ifDeployProxmoxBackupServer ]]; then
    deploy-container "pbs" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Proxmox Backup Server container deployment.${NC}"
fi

# Deploy the monitor container using Ansible
if [[ ! -z $ifEnableProxmoxHardwareMonitoring ]]; then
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
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Monitor container deployment.${NC}"
fi

# Deploy the Nginx Proxy container using Ansible
if [[ ! -z $ifDeployNginxProxy ]]; then
    deploy-container "nginx" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Nginx Proxy container deployment.${NC}"
fi

# Deploy the Cloudflare container using Ansible
if [[ ! -z $ifDeployCloudflare ]]; then
    deploy-container "cloudflare" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Cloudflare container deployment.${NC}"
fi

# Deploy the Windscribe VM using Ansible
if [[ ! -z $ifDeployWindscribeVM ]]; then
    deploy-vm "windscribe" true || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Windscribe Virtual Machine deployment.${NC}"
fi

# Deploy the GetHomepage container using Ansible
if [[ ! -z $ifDeployGetHomepageContainer ]]; then
    deploy-container "gethomepage" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping GetHomepage container deployment.${NC}"
fi

# Deploy the HASS Virtual Machine using Ansible
if [[ ! -z $ifDeployHassVM ]]; then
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
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping HASS Virtual Machine deployment.${NC}"
fi

# Configure mount points for containers using Ansible
if [[ ! -z $ifConfigureMountPoints ]]; then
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
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping mount points configuration.${NC}"
fi

# Deploy the Plex container using Ansible
if [[ ! -z $ifDeployPlexContainer ]]; then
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
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Plex container deployment.${NC}"
fi

# Deploy the Torrents container using Ansible
if [[ ! -z $ifDeployTorrentsContainer ]]; then
    deploy-container "torrents" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Torrents container deployment.${NC}"
fi

# Deploy the Arr Suite container using Ansible
if [[ ! -z $ifDeployArrSuiteContainer ]]; then
    deploy-container "arr" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Arr Suite container deployment.${NC}"
fi

# Deploy the FireFly III container using Ansible
if [[ ! -z $ifDeployFireFlyContainer ]]; then
    deploy-container "firefly" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping FireFly container deployment.${NC}"
fi
# Deploy the AI container using Ansible
if [[ ! -z $ifDeployAiContainer ]]; then
    deploy-container "ai" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping AI container deployment.${NC}"
fi

# Deploy the Firefly Integrator container using Ansible
if [[ ! -z $ifDeployFireflyIntegratorContainer ]]; then
    deploy-container "firefly_integrator" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Firefly Integrator container deployment.${NC}"
fi

# Deploy the Ente container using Ansible
if [[ ! -z $ifDeployEnteContainer ]]; then
    deploy-container "ente" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Ente container deployment.${NC}"
fi

# Deploy the Ente post-install setup using Ansible
if [[ ! -z $ifDeployEntePostInstallSetup ]]; then
    ansible-playbook \
        -i "./ansible/inventories/pve1-inventory.ini" \
        -i "./ansible/inventories/containers/ente-inventory.ini" \
        -e "@./ansible/variables/source-code-variables.yml" \
        -e "@./ansible/variables/proxmox-infrastructure.yml" \
        "${secret_args[@]}" \
        -e "@./ansible/variables/containers/ente-variables.yml" \
        ansible/playbooks/containers/ente-postinstall-setup.yml || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Ente post-install setup.${NC}"
fi

# Deploy the OpenRGB container using Ansible
if [[ ! -z $ifDeployOpenRGBContainer ]]; then
    deploy-container "openrgb" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping OpenRGB container deployment.${NC}"
fi

# Deploy the NextCloud container using Ansible
if [[ ! -z $ifDeployNextCloudContainer ]]; then
    deploy-container "nextcloud" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping NextCloud container deployment.${NC}"
fi

# Deploy the Kali VM using Ansible
if [[ ! -z $ifDeployKaliVM ]]; then
    deploy-vm "kali" true || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Kali Virtual Machine deployment.${NC}"
fi

# Deploy the Mailcow VM using Ansible
if [[ ! -z $ifDeployMailcowVM ]]; then
    deploy-vm "mailcow" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Mailcow Virtual Machine deployment.${NC}"
fi

# Deploy the Chartin Sites using Ansible
if [[ ! -z $ifDeployChartinSites ]]; then
    deploy-container "chartin_sites" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Chartin Sites container deployment.${NC}"
fi

# Deploy the Charter NextCloud using Ansible
if [[ ! -z $ifDeployCharterNextCloud ]]; then
    deploy-container "charter_nextcloud" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Charter NextCloud container deployment.${NC}"
fi

# Deploy the Paperless Ngx container using Ansible
if [[ ! -z $ifDeployPaperlessNgx ]]; then
    deploy-container "paperless_ngx" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping Paperless Ngx container deployment.${NC}"
fi

# Deploy the n8n container using Ansible
if [[ ! -z $ifDeployN8nContainer ]]; then
    deploy-container "n8n" || exit 1
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping n8n container deployment.${NC}"
fi

# -- No more code after this line --
# ---------- FINAL MESSAGE ----------
echo -e "$FINAL_MESSAGE_SUCCESS"