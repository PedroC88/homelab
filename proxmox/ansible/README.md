# Proxmox Container Management

This directory contains all the configuration you need to manage your Proxmox infrastructure and containers.

## Quick Start

1. **Edit your configuration** in the `variables/` folder:
   - `variables/proxmox-infrastructure.yml` - Proxmox server and network settings
   - `variables/containers/plex-variables.yml` - Container-specific settings

2. **Deploy everything** with one command:
   ```bash
   ./configure-proxmox.sh
   ```

## What happens when you run configure-proxmox.sh:

1. Sets up SSL certificates and SSH keys for Proxmox
2. Automatically generates Terraform configuration from your Ansible variables
3. Deploys containers using Terraform (infrastructure as code)
4. Optionally sets up container-specific services (like Plex)

## Directory Structure

```
ansible/
├── configure-proxmox.sh           # Main deployment script
├── convert-config.sh              # Manual configuration converter (optional)
├── variables/                     # Your configuration files
│   ├── proxmox-infrastructure.yml # Server, API, network settings
│   └── containers/
│       └── plex-variables.yml     # Container settings
├── inventories/                   # Ansible inventory files
├── playbooks/                     # Automation playbooks
└── ...
```

## Configuration Files

### `variables/proxmox-infrastructure.yml`
Contains:
- Proxmox server IP, port, and node name
- API credentials for automation
- Network configuration (subnet, gateway)
- Storage settings

### `variables/containers/plex-variables.yml`
Contains:
- Container specifications (CPU, memory, storage)
- Container identity (ID, hostname, description)
- Runtime settings (autostart, privileges)

## Advanced Usage

If you need to manually convert configuration or manage containers individually:

```bash
# Generate Terraform config manually
./convert-config.sh all

# Deploy specific container type
cd playbooks/containers
ansible-playbook -i ../../inventories/inventory-root.ini install-container.yml -e "container_type=plex"
```

## Note

The `../terraform/` directory contains the infrastructure-as-code definitions, but as a user you don't need to interact with it directly. All configuration is done through the Ansible variables, and Terraform configuration is auto-generated.
