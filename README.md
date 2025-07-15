# HomeLab - Proxmox Container Management

A comprehensive automation framework for managing Proxmox VE infrastructure and LXC containers using Ansible and Terraform.

## 🚀 Quick Start

1. **Configure your environment**: Edit the configuration files in `proxmox/ansible/variables/`
2. **Run the setup**: Execute `./proxmox/configure-proxmox.sh` to deploy everything
3. **Access your services**: Your containers will be available at their configured IP addresses

## 📋 Prerequisites

- Proxmox VE server with API access
- Linux workstation with bash shell
- Network connectivity to your Proxmox server
- Sudo privileges on your workstation

## 🏗️ Architecture

This project uses a hybrid approach combining Ansible for configuration management and Terraform for infrastructure provisioning:

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│    Ansible      │───▶│    Terraform    │───▶│    Proxmox VE   │
│  Configuration  │    │  Infrastructure │    │   Containers    │
│   Management    │    │   as Code       │    │     (LXC)       │
└─────────────────┘    └─────────────────┘    └─────────────────┘
```

### Key Components

- **Ansible**: Handles configuration templating, SSL certificates, SSH keys, and container setup
- **Terraform**: Manages infrastructure provisioning, container lifecycle, and state management
- **Proxmox VE**: Provides the virtualization platform for LXC containers

## 📁 Project Structure

```
proxmox/
├── configure-proxmox.sh          # Main deployment script
├── convert-config.sh             # Manual config conversion utility
├── load-helper-functions.sh      # Helper functions and utilities
├── ansible/                      # Ansible configuration and playbooks
│   ├── inventories/              # Inventory files for different environments
│   ├── playbooks/                # Automation playbooks
│   └── variables/                # Configuration variables
├── terraform/                    # Terraform infrastructure code
│   ├── main.tf                   # Provider configuration
│   ├── variables.tf              # Variable definitions
│   ├── containers.tf             # Container resource definitions
│   └── variables/                # Generated .tfvars files
└── tmp/                          # Temporary files (SSH keys, SSL certs)
```

## 🔧 Configuration

### 1. Proxmox Infrastructure Settings

Edit `proxmox/ansible/variables/proxmox-infrastructure.yml`:

```yaml
# Proxmox Server Configuration
proxmox_server_ip: "192.168.4.99"
proxmox_server_port: "8006"
proxmox_node: "proxmox"

# Proxmox API Configuration
proxmox_api_token_id: "root@pam!ansible"
proxmox_api_token_secret: "your-token-secret"

# Network Configuration
proxmox_network_subnet: "192.168.4"
proxmox_network_netmask: "24"
proxmox_network_gateway: "192.168.4.1"
```

### 2. Container Configuration

Edit container-specific files in `proxmox/ansible/variables/containers/`:

For Plex (example):
```yaml
# Plex Container Configuration
container_id: 100
container_type: "plex"
container_hostname: "plex.local"
container_description: "Plex Media Server container"
container_memory: 4096
container_cores: 2
container_unprivileged: true
container_onboot: true
container_start: true
container_storage: "local-lvm"
container_storage_size: 8
container_template: "ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst"
```

## 🚀 Usage

### Automated Deployment

Run the main deployment script:
```bash
cd proxmox/
./configure-proxmox.sh
```

This script will:
1. Optionally update the system
2. Generate and install SSL certificates
3. Generate and install SSH keys
4. Install Ansible if needed
5. Deploy containers using Terraform
6. Configure application-specific services

### Manual Operations

#### Generate Configuration Files Only
```bash
cd proxmox/
./convert-config.sh all
```

#### Deploy Specific Container
```bash
cd proxmox/
ansible-playbook -i ansible/inventories/inventory-root.ini \
  -e "@ansible/variables/proxmox-infrastructure.yml" \
  -e "@ansible/variables/containers/plex-variables.yml" \
  ansible/playbooks/containers/install-container.yml
```

#### Configure Container Services
```bash
cd proxmox/
ansible-playbook -i ansible/inventories/inventory-root.ini \
  -e "@ansible/variables/proxmox-infrastructure.yml" \
  -e "@ansible/variables/containers/plex-variables.yml" \
  ansible/playbooks/containers/plex-setup.yml
```

## 🔐 Security Features

### SSL Certificates
- Automatic generation of self-signed SSL certificates
- Installation on Proxmox server for secure web UI access
- Certificate files stored in `tmp/ssl_certs/`

### SSH Key Management
- Automatic SSH key generation for passwordless authentication
- Key installation on Proxmox server
- Keys stored in `tmp/ssh_keys/`

### API Security
- Uses Proxmox API tokens for authentication
- Sensitive variables marked as sensitive in Terraform
- No hardcoded credentials in code

## 🛠️ Supported Containers

### Plex Media Server
- **Purpose**: Media streaming server
- **Default IP**: 192.168.4.100
- **Configuration**: `ansible/variables/containers/plex-variables.yml`
- **Services**: Automatic Plex installation and setup

### Adding New Containers

1. Create a new variables file in `ansible/variables/containers/`
2. Add container-specific playbooks in `ansible/playbooks/containers/`
3. Update the main deployment script to include the new container

## 🔍 Troubleshooting

### Common Issues

1. **API Token Invalid**: Check your token ID and secret in `proxmox-infrastructure.yml`
2. **Network Connectivity**: Verify Proxmox server IP and port accessibility
3. **Permission Errors**: Ensure your API token has sufficient privileges
4. **Container Creation Fails**: Check available storage and templates

### Debugging

Enable verbose output in Ansible:
```bash
ansible-playbook -v [playbook-options]
```

Check Terraform state:
```bash
cd terraform/
terraform show
```

View container logs:
```bash
pct exec [container-id] -- journalctl -f
```

## 📊 Monitoring and Maintenance

### Container Status
Check container status through Proxmox web UI or CLI:
```bash
pct list
pct status [container-id]
```

### Terraform State
Monitor infrastructure state:
```bash
cd terraform/
terraform state list
terraform state show proxmox_virtual_environment_container.container
```

### Backups
Consider implementing regular backups:
- Container snapshots via Proxmox
- Configuration backups of this repository
- Database backups for application data

## 📚 Documentation

### Quick Reference
- **[Getting Started Guide](GETTING_STARTED.md)** - Step-by-step setup instructions
- **[Configuration Reference](CONFIGURATION.md)** - Complete configuration options
- **[Architecture Overview](ARCHITECTURE.md)** - System design and architecture

### Component Documentation
- **[Proxmox Management](proxmox/README.md)** - Main infrastructure management
- **[Ansible Configuration](proxmox/ansible/README.md)** - Configuration management
- **[Container Deployment](proxmox/ansible/playbooks/containers/README.md)** - Container deployment guide
- **[Terraform Infrastructure](proxmox/terraform/README.md)** - Infrastructure as Code

### Quick Links
- [Prerequisites](GETTING_STARTED.md#prerequisites)
- [Installation Steps](GETTING_STARTED.md#installation-steps)
- [Configuration Examples](CONFIGURATION.md#configuration-examples)
- [Troubleshooting](GETTING_STARTED.md#troubleshooting)

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Test thoroughly
5. Submit a pull request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 🙏 Acknowledgments

- Proxmox VE team for the excellent virtualization platform
- Ansible and Terraform communities for the automation tools
- Contributors to the bpg/proxmox Terraform provider
