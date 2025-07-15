# Proxmox Infrastructure Management

This directory contains the complete infrastructure automation suite for managing Proxmox VE environments, including LXC containers and related services.

## 🎯 Overview

The Proxmox infrastructure management system provides:
- Automated SSL certificate and SSH key management
- Hybrid Ansible + Terraform deployment pipeline
- Container lifecycle management
- Service-specific configuration (Plex, etc.)
- Infrastructure as Code best practices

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
- SSL certificate generation and installation
- SSH key generation and deployment
- Color-coded output and logging

**Key Functions**:
- `update-system`: System update and upgrade
- `generate-self-signed-ssl-certificate`: SSL certificate creation
- `install-self-signed-ssl-certificate`: Certificate deployment
- `generate-ssh-key`: SSH key generation and installation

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
- **Plex Media Server**: Media streaming platform
- **Extensible**: Framework supports additional containers

### Container Features
- **Resource allocation**: CPU, memory, and storage limits
- **Network configuration**: Static IP assignment
- **Security**: Unprivileged containers by default
- **Lifecycle management**: Start/stop/restart automation
- **Template management**: Automatic template download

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

3. **Update main script**:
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

4. **Container Conflicts**:
   ```bash
   # Check existing containers
   pct list
   # Use different container_id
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
