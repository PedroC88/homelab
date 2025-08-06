# Proxmox Infrastructure Management

This directory contains the complete infrastructure automation suite for managing Proxmox VE environments, including LXC containers and related services.

## 🎯 Overview

The Proxmox infrastructure management system provides:
- **Automated SSL certificate and SSH key management** with robust error handling
- **Hybrid Ansible + Terraform deployment pipeline** with proper sequencing
- **Container lifecycle management** with idmap configuration and permission fixes
- **Service-specific configuration** (Plex, Torrents, etc.)
- **Infrastructure as Code best practices** with state management

## ✨ Recent Improvements

### SSL Certificate Management
- **Fixed SSH parameter handling**: Resolved variable expansion issues in SSL installation
- **Conditional SSH key usage**: Proper handling when SSH keys are optional
- **Error resilience**: Better error handling and rollback mechanisms

### Container Management
- **Idmap configuration**: Automatic user namespace mapping for unprivileged containers
- **Permission fixes**: Filesystem ownership correction after idmap changes
- **Start sequence control**: Containers created stopped for configuration, then started conditionally
- **Conflict resolution**: Prevents duplicate idmap entries and permission mismatches

### Infrastructure Automation
- **Enhanced error handling**: Graceful failure recovery in all deployment stages
- **Variable validation**: Better checking of required API tokens and paths
- **Debug capabilities**: Improved logging and troubleshooting information

## 📁 Directory Structure

```
proxmox/
├── configure-proxmox.sh          # Main deployment script
├── convert-config.sh             # Configuration conversion utility
├── load-helper-functions.sh      # Helper functions and utilities
├── ansible/                      # Ansible configuration management
│   ├── inventories/              # Ansible inventory files
│   ├── playbooks/                # Automation playbooks
│   │   ├── containers/           # Container-specific playbooks
│   │   └── *.yml                 # General playbooks
│   └── variables/                # Configuration variables
│       ├── containers/           # Container configurations
│       ├── security/             # Security settings
│       └── templates/            # Jinja2 templates
├── terraform/                    # Terraform infrastructure code
│   ├── main.tf                   # Provider configuration
│   ├── variables.tf              # Variable definitions
│   ├── containers.tf             # Container resources
│   └── variables/                # Generated .tfvars files
└── tmp/                          # Temporary files
    ├── ssh_keys/                 # SSH key storage
    └── ssl_certs/                # SSL certificate storage
```

## 🚀 Quick Start

### Prerequisites
- Proxmox VE server with API access
- Linux workstation with bash shell
- Network connectivity to Proxmox server
- Sudo privileges on workstation

### Configuration
1. **Edit infrastructure settings**:
   ```bash
   nano ansible/variables/proxmox-infrastructure.yml
   ```

2. **Configure container settings**:
   ```bash
   nano ansible/variables/containers/plex-variables.yml
   ```

3. **Run deployment**:
   ```bash
   ./configure-proxmox.sh
   ```

## 🔧 Core Components

### Main Deployment Script
**File**: `configure-proxmox.sh`

The primary automation script that orchestrates:
- System updates (optional)
- SSL certificate generation and installation
- SSH key generation and deployment
- Ansible installation
- Container deployment via Ansible/Terraform
- Service configuration

**Usage**:
```bash
./configure-proxmox.sh
```

The script provides interactive prompts for:
- System update confirmation
- SSL certificate generation
- SSH key generation
- Ansible installation

### Configuration Conversion Utility
**File**: `convert-config.sh`

Manual configuration conversion tool for:
- Generating Terraform .tfvars from Ansible YAML
- Converting infrastructure settings
- Creating container-specific configurations

**Usage**:
```bash
# Generate all configurations
./convert-config.sh all

# Generate infrastructure only
./convert-config.sh infrastructure

# Generate specific container config
./convert-config.sh container plex
```

### Helper Functions
**File**: `load-helper-functions.sh`

Utility functions for:
- System updates and package management
- SSL certificate generation and installation with improved SSH parameter handling
- SSH key generation and deployment
- Color-coded output and logging
- Enhanced error handling and validation

**Key Functions**:
- `update-system`: System update and upgrade
- `generate-self-signed-ssl-certificate`: SSL certificate creation with CA chain
- `install-self-signed-ssl-certificate`: Certificate deployment with conditional SSH key usage
- `generate-ssh-key`: SSH key generation and installation
- `validate-paths`: Configuration validation and prerequisite checking

**Recent Improvements**:
- **SSH parameter handling**: Fixed variable expansion issues when SSH keys are optional
- **Conditional execution**: Proper handling of with/without SSH key scenarios
- **Error resilience**: Better error handling and recovery mechanisms

## 🔐 Security Features

### SSL Certificate Management
- **Self-signed certificates**: Generated for Proxmox web UI
- **Automatic installation**: Deployed to Proxmox server
- **Trust chain**: Root certificate for local trust
- **Storage**: Certificates stored in `tmp/ssl_certs/`

### SSH Key Management
- **Passwordless authentication**: SSH keys for automation
- **Automatic deployment**: Keys installed on Proxmox server
- **Secure storage**: Keys stored in `tmp/ssh_keys/`
- **Root access**: Keys provide root-level access for automation

### API Security
- **Token-based authentication**: No password storage
- **Scoped permissions**: Tokens with minimal required access
- **Encrypted communication**: HTTPS for all API calls
- **Configuration isolation**: Sensitive data in variables files

## 🛠️ Deployment Process

### Automated Deployment Flow
1. **Prerequisites Check**: Verify system requirements
2. **Optional Updates**: Update system packages
3. **SSL Setup**: Generate and install SSL certificates
4. **SSH Setup**: Generate and deploy SSH keys
5. **Ansible Installation**: Install Ansible if needed
6. **Configuration Validation**: Verify API tokens and paths
7. **Terraform Generation**: Create Terraform configs from templates
8. **Container Deployment**: Deploy containers via Terraform
9. **Service Configuration**: Configure application-specific services

### Manual Deployment Options
```bash
# Infrastructure only
ansible-playbook ansible/playbooks/generate-terraform-config.yml

# Container only
ansible-playbook ansible/playbooks/containers/install-container.yml

# Service configuration only
ansible-playbook ansible/playbooks/containers/plex-setup.yml
```

## 📊 Container Management

### Supported Containers
- **Plex Media Server**: Media streaming platform with automated setup
- **Torrents**: qBittorrent-nox with SSH configuration and service management
- **OpenVPN**: VPN client container with gateway routing and ProtonVPN support
- **Extensible framework**: Supports additional container types

### Container Features
- **Resource allocation**: CPU, memory, and storage limits
- **Network configuration**: Static IP assignment with proper gateway configuration
- **Security**: Unprivileged containers with user namespace mapping (idmap)
- **Lifecycle management**: Start/stop/restart automation with proper sequencing
- **Template management**: Automatic Ubuntu template download
- **Permission management**: Filesystem ownership correction for idmap configurations

### Container Deployment Process
1. **Creation**: Container created in stopped state
2. **Idmap Configuration**: User namespace mapping configured for security
3. **Permission Fixing**: Filesystem ownership corrected for new mapping
4. **Optional Start**: Container started only if configured to do so
5. **SSH Setup**: Automated SSH server installation and key deployment
6. **Service Configuration**: Application-specific setup (Plex, qBittorrent, OpenVPN, etc.)

### Idmap Configuration
Containers use user namespace mapping for security isolation:
- **Range**: Each container gets unique 65536 UID/GID range
- **Pattern**: Container ID followed by 00000 (e.g., ID 113 → 11300000-11365535)
- **Benefits**: Prevents container breakout and improves security
- **Automatic**: Terraform handles idmap setup and filesystem permission fixes

### Adding New Containers
1. **Create variables file**:
   ```bash
   cp ansible/variables/containers/plex-variables.yml \
      ansible/variables/containers/newapp-variables.yml
   ```

2. **Create setup playbook**:
   ```bash
   cp ansible/playbooks/containers/plex-setup.yml \
      ansible/playbooks/containers/newapp-setup.yml
   ```

3. **Create setup playbook**:
   ```bash
   cp ansible/playbooks/containers/plex-setup.yml \
      ansible/playbooks/containers/newapp-setup.yml
   ```

4. **Create container inventory** (if needed):
   ```bash
   cp ansible/inventories/containers/plex-inventory.ini \
      ansible/inventories/containers/newapp-inventory.ini
   ```

5. **Update main script**:
   Add container deployment to `configure-proxmox.sh`

## 🔄 Configuration Management

### Variable Hierarchy
1. **Infrastructure variables**: Global Proxmox settings
2. **Container variables**: Container-specific settings
3. **Security variables**: Authentication and certificates
4. **Source variables**: File paths and directories

### Template System
- **Jinja2 templates**: Dynamic configuration generation
- **Infrastructure template**: Proxmox API and network settings
- **Container template**: Container-specific configurations
- **Automatic generation**: Templates processed by Ansible

### Configuration Files
```yaml
# Infrastructure settings
proxmox_server_ip: "192.168.4.99"
proxmox_api_token_id: "root@pam!ansible"
proxmox_network_subnet: "192.168.4"

# Container settings
container_id: 100
container_hostname: "plex.local"
container_memory: 4096
container_cores: 2
```

## 🐛 Troubleshooting

### Common Issues

1. **API Token Invalid**:
   ```bash
   # Test API token
   curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=token-secret" \
     https://192.168.4.99:8006/api2/json/version
   ```

2. **Network Connectivity**:
   ```bash
   # Test Proxmox connectivity
   curl -k -s --max-time 10 "https://192.168.4.99:8006"
   ```

3. **SSH Key Issues**:
   ```bash
   # Test SSH connection
   ssh -i tmp/ssh_keys/proxmox root@192.168.4.99
   ```

4. **Container Permission Issues** (after idmap changes):
   ```bash
   # Stop container
   pct stop 113

   # Fix filesystem ownership (run on Proxmox host)
   chown -R 11300000:11300000 /var/lib/lxc/113/rootfs/

   # Start container
   pct start 113
   ```

5. **SSL Certificate Installation Errors**:
   ```bash
   # Check SSH parameter usage
   # Error: "ssh: invalid option"
   # Solution: Recent fixes handle optional SSH keys properly
   ```

7. **Container specialization errors**:
   ```bash
   # Check container-specific service status
   pct exec 113 -- systemctl status plexmediaserver
   pct exec 113 -- systemctl status qbittorrent-nox
   pct exec 113 -- systemctl status openvpn@protonvpn
   pct exec 113 -- systemctl status openvpn-gateway
   ```

8. **VPN-specific issues**:
   ```bash
   # Check TUN device access
   pct exec 113 -- ls -la /dev/net/tun
   
   # Check VPN connection
   pct exec 113 -- curl ipinfo.io
   
   # Check VPN gateway status
   pct exec 113 -- ip route show
   ```

### Debug Mode
```bash
# Enable verbose output
export ANSIBLE_VERBOSITY=3
./configure-proxmox.sh

# Check generated files
cat terraform/variables/proxmox-infrastructure.tfvars
cat terraform/variables/containers/plex.tfvars
```

### Log Analysis
```bash
# View Ansible logs
journalctl -u ansible

# View Terraform logs
export TF_LOG=DEBUG
cd terraform && terraform plan
```

## 📈 Advanced Usage

### Custom Configurations
```bash
# Override default variables
ansible-playbook ansible/playbooks/containers/install-container.yml \
  -e "container_id=101" \
  -e "container_hostname=custom.local"
```

### Selective Deployment
```bash
# Deploy infrastructure only
./convert-config.sh infrastructure

# Deploy specific container
ansible-playbook ansible/playbooks/containers/install-container.yml \
  -e "container_type=plex"
```

### State Management
```bash
# Check Terraform state
cd terraform
terraform state list
terraform state show proxmox_virtual_environment_container.container
```

## 🔗 Related Documentation

- [Ansible Configuration](ansible/README.md)
- [Terraform Infrastructure](terraform/README.md)
- [Container Deployment](ansible/playbooks/containers/README.md)
- [Main Project Documentation](../README.md)

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Test changes thoroughly
4. Update documentation
5. Submit pull request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.
