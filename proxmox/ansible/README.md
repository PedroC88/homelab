# Proxmox Ansible Configuration

This directory contains Ansible playbooks, variables, and configuration files for managing Proxmox infrastructure and LXC containers.

## 🎯 Purpose

The Ansible configuration serves as the control layer that:
- **Manages configuration templates and variables** with dynamic generation
- **Generates Terraform configuration files** from templates
- **Orchestrates container deployment and setup** with proper sequencing
- **Handles SSL certificates and SSH key management** with error resilience
- **Configures container services** with automated installation and setup

## ✨ Recent Improvements

### Container Management
- **SSH configuration automation**: Automated SSH server setup in containers
- **User management**: Proper user creation with sudo privileges
- **Service configuration**: Automated service installation and startup
- **Error handling**: Robust error recovery and timeout management

### Security Enhancements
- **SSH key deployment**: Automated key installation for multiple users
- **Permission management**: Proper file and directory permissions
- **Service isolation**: Containers run services as non-root users where possible

## 📁 Directory Structure

```
ansible/
├── inventories/                   # Ansible inventory files
│   └── inventory-root.ini        # Main inventory for Proxmox hosts
├── playbooks/                    # Automation playbooks
│   ├── generate-terraform-config.yml # Terraform config generation
│   ├── configure-permissions.yml     # Permission management
│   ├── update-hosts.yml              # Host configuration updates
│   └── containers/               # Container-specific playbooks
│       ├── install-container.yml     # Generic container installation
│       ├── configure-container-ssh.yml # SSH setup automation
│       ├── plex-setup.yml            # Plex-specific setup
│       ├── torrents-setup.yml        # qBittorrent setup and configuration
│       └── README.md                 # Container deployment documentation
├── variables/                    # Configuration variables
│   ├── proxmox-infrastructure.yml # Infrastructure settings
│   ├── requirements.yml          # Ansible requirements
│   ├── source-code-variables.yml # Source code paths
│   ├── user-account.yml          # User account settings
│   ├── containers/               # Container-specific variables
│   │   └── plex-variables.yml    # Plex container configuration
│   ├── security/                 # Security configurations
│   │   └── user-account.yml      # Security-related user settings
│   └── templates/                # Jinja2 templates
│       ├── container-config.tfvars.j2      # Container Terraform template
│       └── proxmox-infrastructure.tfvars.j2 # Infrastructure Terraform template
└── README.md                     # This file
```

## 🔧 Configuration Files

### Infrastructure Configuration
**File**: `variables/proxmox-infrastructure.yml`

Contains core infrastructure settings:
```yaml
# Proxmox Server Configuration
proxmox_server_ip: "192.168.4.99"
proxmox_server_port: "8006"
proxmox_node: "proxmox"

# API Configuration
proxmox_api_token_id: "root@pam!ansible"
proxmox_api_token_secret: "your-token-secret"

# Network Configuration
proxmox_network_subnet: "192.168.4"
proxmox_network_netmask: "24"
proxmox_network_gateway: "192.168.4.1"
```

### Container Configuration
**File**: `variables/containers/plex-variables.yml`

Contains container-specific settings:
```yaml
# Container Identity
container_id: 100
container_type: "plex"
container_hostname: "plex.local"
container_description: "Plex Media Server container"

# Resource Allocation
container_memory: 4096
container_cores: 2

# Container Options
container_unprivileged: true
container_onboot: true
container_start: true
container_storage: "local-lvm"
container_storage_size: 8
container_template: "ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst"
```

## 🚀 Playbooks

### Container Installation
**File**: `playbooks/containers/install-container.yml`

Main container deployment playbook that:
1. Generates Terraform configuration files from templates
2. Initializes and validates Terraform
3. Creates deployment plan and applies infrastructure changes
4. Verifies container creation and status

**Usage**:
```bash
ansible-playbook -i inventories/inventory-root.ini \
  -e "@variables/proxmox-infrastructure.yml" \
  -e "@variables/containers/plex-variables.yml" \
  playbooks/containers/install-container.yml
```

### Container Setup
**File**: `playbooks/containers/plex-setup.yml`

Application-specific setup playbook that:
1. Updates container and installs dependencies
2. Installs Plex Media Server
3. Configures services and settings
4. Handles container reboot if needed

### Configuration Generation
**File**: `playbooks/generate-terraform-config.yml`

Generates Terraform configuration files from Ansible variables using Jinja2 templates.

## 🔄 Template System

### Infrastructure Template
**File**: `variables/templates/proxmox-infrastructure.tfvars.j2`

Generates Terraform infrastructure configuration:
```terraform
# Proxmox API Configuration
proxmox_api_url = "https://{{ proxmox_server_ip }}:{{ proxmox_server_port }}/api2/json"
proxmox_api_token_id = "{{ proxmox_api_token_id }}"
proxmox_api_token_secret = "{{ proxmox_api_token_secret }}"
proxmox_node = "{{ proxmox_node }}"

# Network Configuration
network_subnet = "{{ proxmox_network_subnet }}"
network_netmask = "{{ proxmox_network_netmask }}"
network_gateway = "{{ proxmox_network_gateway }}"
```

### Container Template
**File**: `variables/templates/container-config.tfvars.j2`

Generates container-specific Terraform configuration:
```terraform
# Container Identity
container_id          = {{ container_id }}
container_hostname    = "{{ container_hostname }}"
container_description = "{{ container_description }}"

# Resource Allocation
container_memory = {{ container_memory }}
container_cores  = {{ container_cores }}

# Container Configuration
container_unprivileged = {{ container_unprivileged | lower }}
container_onboot      = {{ container_onboot | lower }}
container_start       = {{ container_start | lower }}
```

## 🔐 Security Features

### SSH Key Management
- Automatic SSH key generation and installation
- Keys stored in `../tmp/ssh_keys/`
- Passwordless authentication to Proxmox

### SSL Certificate Management
- Self-signed certificate generation
- Certificate installation on Proxmox server
- Certificates stored in `../tmp/ssl_certs/`

### API Token Security
- Uses Proxmox API tokens for authentication
- Tokens configured in infrastructure variables
- No hardcoded credentials in playbooks

## 🛠️ Adding New Containers

1. **Create container variables file**:
   ```bash
   cp variables/containers/plex-variables.yml variables/containers/newapp-variables.yml
   ```

2. **Edit container configuration**:
   Update the new variables file with appropriate settings.

3. **Create setup playbook** (optional):
   ```bash
   cp playbooks/containers/plex-setup.yml playbooks/containers/newapp-setup.yml
   ```

4. **Update main deployment script**:
   Add the new container to `../configure-proxmox.sh`.

## 🔍 Troubleshooting

### Common Issues

1. **Template Generation Fails**:
   - Check template syntax in `variables/templates/`
   - Verify all variables are defined

2. **Terraform Generation Errors**:
   - Ensure all required variables are present
   - Check file permissions in `variables/` directory

3. **Container Deployment Fails**:
   - Verify Proxmox API credentials
   - Check container ID conflicts
   - Ensure sufficient resources available

### Debugging

Enable verbose output:
```bash
ansible-playbook -vvv [playbook-options]
```

Check generated Terraform files:
```bash
cat ../terraform/variables/proxmox-infrastructure.tfvars
cat ../terraform/variables/containers/plex.tfvars
```

## 📚 Related Documentation

- [Container Deployment Guide](playbooks/containers/README.md)
- [Main Project Documentation](../../README.md)
- [Terraform Configuration](../terraform/README.md)
