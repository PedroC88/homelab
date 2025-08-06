# HomeLab - Proxmox Container Management

A comprehensive automation framework for managing Proxmox VE infrastructure and LXC containers using Ansible and Terraform. This project provides enterprise-grade infrastructure management with security best practices, automated certificate management, and service orchestration.

## 🌟 Key Features

- **🔧 Hybrid Infrastructure Management**: Ansible + Terraform for robust deployment
- **🔐 Advanced Security**: SSL certificates, SSH keys, user namespace mapping (idmap)
- **🚀 Service Automation**: Automated Plex, qBittorrent, and extensible container setup
- **📊 Infrastructure as Code**: Version-controlled, reproducible deployments
- **🛡️ Unprivileged Containers**: Enhanced security with proper permission management
- **🔄 State Management**: Terraform state tracking with rollback capabilities

## 🚀 Quick Start

1. **Configure your environment**: Edit the configuration files in `proxmox/ansible/variables/`
2. **Run the setup**: Execute `./proxmox/configure-proxmox.sh` to deploy everything
3. **Access your services**: Your containers will be available at their configured IP addresses

## 📋 Prerequisites

### Hardware Requirements
- **Proxmox VE Server**: Version 7.0 or later with API access
- **Control Workstation**: Linux machine (Ubuntu 20.04+, Debian 11+, or similar)
- **Network**: Reliable network connectivity between workstation and Proxmox server
- **Resources**: Sufficient CPU, memory, and storage for your planned containers

### Software Requirements
- **Bash Shell**: Version 4.0 or later
- **Sudo Access**: Required for package installation and system configuration
- **Internet Access**: For downloading templates and packages

## 🏗️ Architecture

This project uses a sophisticated hybrid approach combining Ansible for configuration management and Terraform for infrastructure provisioning:

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│    Ansible      │───▶│    Terraform    │───▶│    Proxmox VE   │
│  Configuration  │    │  Infrastructure │    │   Containers    │
│   Management    │    │   as Code       │    │     (LXC)       │
└─────────────────┘    └─────────────────┘    └─────────────────┘
```

### Key Components

- **Ansible**: Handles configuration templating, SSL certificates, SSH keys, container setup, and service orchestration
- **Terraform**: Manages infrastructure provisioning, container lifecycle, state management, and idempotent deployments
- **Proxmox VE**: Provides the virtualization platform for secure LXC containers with user namespace mapping

### Security Architecture

- **Unprivileged Containers**: All containers run in unprivileged mode with user namespace mapping
- **SSL Encryption**: Self-signed certificates for secure Proxmox web UI access
- **SSH Key Authentication**: Passwordless authentication with automated key management
- **API Token Security**: Secure API access without exposing root credentials
- **Resource Isolation**: CPU, memory, and storage limits enforced per container

## 📁 Project Structure

```
proxmox/
├── configure-proxmox.sh          # Main deployment script with interactive prompts
├── convert-config.sh             # Manual config conversion utility
├── load-helper-functions.sh      # Helper functions and utilities
├── CHANGELOG.md                  # Detailed change history
├── ansible/                      # Ansible configuration and playbooks
│   ├── inventories/              # Inventory files for different environments
│   ├── playbooks/                # Automation playbooks
│   │   ├── containers/           # Container-specific deployment and setup
│   │   ├── proxmox/              # Proxmox server configuration
│   │   └── vms/                  # Virtual machine management
│   └── variables/                # Configuration variables and templates
│       ├── containers/           # Container-specific configurations
│       ├── security/             # Security and authentication settings
│       └── templates/            # Jinja2 templates for Terraform config
├── terraform/                    # Terraform infrastructure code
│   ├── main.tf                   # Provider configuration and state management
│   ├── variables.tf              # Variable definitions and validation
│   ├── containers/               # Container resource definitions
│   │   └── container.tf          # LXC container resources with idmap
│   └── variables/                # Generated .tfvars files
│       ├── containers/           # Container-specific variable files
│       └── proxmox-infrastructure.tfvars  # Infrastructure settings
└── tmp/                          # Temporary files (auto-generated)
    ├── ssh_keys/                 # SSH key storage
    └── ssl_certs/                # SSL certificate storage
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
# Container Identity
container_id: 100                           # Unique ID (also last IP octet)
container_type: "plex"                      # Container type identifier
container_hostname: "plex.local"           # Container hostname
container_description: "Plex Media Server" # Description for Proxmox UI

# Resource Allocation
container_memory: 4096                      # Memory in MB
container_cores: 2                          # Number of CPU cores
container_storage_size: 8                   # Storage size in GB

# Container Options
container_unprivileged: true                # Run in unprivileged mode (recommended)
container_onboot: true                      # Start on host boot
container_start: true                       # Start after creation
container_storage: "local-lvm"             # Storage backend
container_template: "ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst"
```

### 3. Additional Configuration Files

- **Security Settings**: `proxmox/ansible/variables/security/user-account.yml`
- **Source Code Paths**: `proxmox/ansible/variables/source-code-variables.yml` (auto-generated)
- **Ansible Requirements**: `proxmox/ansible/variables/requirements.yml`

For detailed configuration options, see [CONFIGURATION.md](CONFIGURATION.md).

## 🚀 Usage

### Automated Deployment

Run the main deployment script:
```bash
cd proxmox/
./configure-proxmox.sh
```

This script will:
1. **System Updates** (optional): Update the control workstation packages
2. **SSL Certificate Management**: Generate and install self-signed certificates for Proxmox
3. **SSH Key Generation**: Create and deploy SSH keys for passwordless access
4. **Ansible Installation**: Install Ansible and required dependencies
5. **Container Deployment**: Use Terraform to provision LXC containers
6. **Service Configuration**: Setup application-specific services (Plex, qBittorrent, etc.)
7. **Security Hardening**: Configure user namespace mapping (idmap) for enhanced security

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

#### Terraform Operations
```bash
cd proxmox/terraform/
# Plan deployment
terraform plan -var-file="variables/proxmox-infrastructure.tfvars" \
               -var-file="variables/containers/plex.tfvars"

# Apply changes
terraform apply -var-file="variables/proxmox-infrastructure.tfvars" \
                -var-file="variables/containers/plex.tfvars"

# Destroy resources
terraform destroy -var-file="variables/proxmox-infrastructure.tfvars" \
                  -var-file="variables/containers/plex.tfvars"
```

## 🔐 Security Features

### SSL Certificate Management
- **Automatic Generation**: Self-signed SSL certificates for Proxmox web UI
- **Secure Installation**: Certificates installed with proper permissions
- **Error Recovery**: Robust handling of certificate installation failures
- **Storage Location**: Certificates stored in `tmp/ssl_certs/`

### SSH Key Management
- **Passwordless Authentication**: RSA or Ed25519 SSH keys for secure access
- **Automated Deployment**: Keys installed on Proxmox server and containers
- **User Management**: Multi-user SSH access with proper permissions
- **Storage Location**: Keys stored in `tmp/ssh_keys/`

### Container Security
- **Unprivileged Containers**: All containers run in unprivileged mode by default
- **User Namespace Mapping**: Automatic idmap configuration for security isolation
- **Resource Limits**: CPU, memory, and storage limits enforced per container
- **Network Isolation**: Containers isolated on virtual network bridge
- **Permission Management**: Automatic filesystem ownership correction after idmap

### API Security
- **Token Authentication**: Uses Proxmox API tokens instead of passwords
- **Encrypted Communication**: All API calls use HTTPS
- **Limited Privileges**: API tokens have minimal required permissions
- **Credential Protection**: No hardcoded credentials in code

## 🛠️ Supported Containers

### Plex Media Server
- **Purpose**: Media streaming server with automated setup
- **Default IP**: 192.168.4.100 (based on container_id: 100)
- **Configuration**: `ansible/variables/containers/plex-variables.yml`
- **Services**: Automatic Plex installation, GPG key management, service configuration
- **Features**: Media library management, transcoding, remote access

### qBittorrent (Torrents)
- **Purpose**: BitTorrent client with web interface
- **Default IP**: Based on container_id configuration
- **Configuration**: `ansible/variables/containers/torrents-variables.yml`
- **Services**: qBittorrent-nox installation, user management, systemd service
- **Features**: Web UI, automated downloads, RSS support

### Extensible Framework
The system is designed to easily support additional container types:

1. **Create Variables File**: Copy and modify existing container configuration
2. **Create Setup Playbook**: Define application-specific installation steps
3. **Update Main Script**: Add container deployment to automation pipeline
4. **Template Support**: Jinja2 templates automatically handle new configurations

#### Supported Future Containers
- **Nextcloud**: File sharing and collaboration platform
- **Home Assistant**: Home automation platform
- **Jellyfin**: Alternative media streaming server
- **Portainer**: Docker container management
- **Custom Applications**: Any LXC-compatible service

## 🔍 Troubleshooting

### Common Issues

#### Container Creation Failures
```bash
# Check available templates
pveam available | grep ubuntu

# Verify container ID availability
pct list

# Check storage space
pvesm status
```

#### Network Connectivity Issues
```bash
# Test Proxmox API connectivity
curl -k https://your-proxmox-ip:8006/api2/json/version

# Check container network
pct exec {container_id} -- ping google.com

# Verify bridge configuration
ip addr show vmbr0
```

#### Permission Issues
```bash
# Check idmap configuration
cat /etc/pve/lxc/{container_id}.conf | grep idmap

# Fix filesystem ownership (run on Proxmox host)
chown -R {container_id}00000:{container_id}00000 /var/lib/lxc/{container_id}/rootfs/

# Check container status
pct status {container_id}
```

#### Service Configuration Problems
```bash
# Check service status in container
pct exec {container_id} -- systemctl status service-name

# View service logs
pct exec {container_id} -- journalctl -u service-name -f

# Test SSH access
ssh -i tmp/ssh_keys/container_ssh root@192.168.4.{container_id}
```

#### Terraform State Issues
```bash
# Check state
terraform state list

# Refresh state
terraform refresh

# Fix state conflicts
terraform import proxmox_virtual_environment_container.container {container_id}
```

### Debug Mode
Enable verbose logging in scripts:
```bash
export DEBUG=1
./configure-proxmox.sh
```

### Getting Help
1. Check individual component README files for detailed troubleshooting
2. Review Proxmox logs: `/var/log/pve/`
3. Check Ansible output for configuration errors
4. Examine Terraform state and plan output
5. Test API connectivity and credentials

## 📊 Monitoring and Maintenance

### Container Status Monitoring
```bash
# List all containers with status
pct list

# Check specific container resource usage
pct exec {container_id} -- top
pct exec {container_id} -- df -h

# Monitor container logs
pct exec {container_id} -- journalctl -f
```

### Infrastructure State Management
```bash
# Check Terraform state
cd terraform/
terraform state list
terraform state show proxmox_virtual_environment_container.container

# Validate configuration
terraform validate
terraform plan
```

### Backup Strategies
```bash
# Container snapshots via Proxmox
vzdump {container_id} --mode snapshot

# Configuration backup
tar -czf homelab-backup-$(date +%Y%m%d).tar.gz proxmox/ansible/variables/

# Database backups (application-specific)
pct exec {container_id} -- mysqldump -u user -p database > backup.sql
```

### Regular Maintenance Tasks
1. **Update container templates**: `pveam update && pveam available`
2. **Update container packages**: `pct exec {container_id} -- apt update && apt upgrade -y`
3. **Rotate SSH keys**: Re-run SSL/SSH generation tasks
4. **Monitor resource usage**: Check CPU, memory, and storage consumption
5. **Review logs**: Check for errors or security issues
6. **Test backups**: Regularly verify backup restoration procedures

## 📚 Documentation

### Quick Reference
- **[Getting Started Guide](GETTING_STARTED.md)** - Complete step-by-step setup instructions
- **[Configuration Reference](CONFIGURATION.md)** - Comprehensive configuration options and examples
- **[Architecture Overview](ARCHITECTURE.md)** - System design, architecture, and component relationships

### Component Documentation
- **[Proxmox Management](proxmox/README.md)** - Main infrastructure management and deployment
- **[Ansible Configuration](proxmox/ansible/README.md)** - Configuration management and automation
- **[Container Deployment](proxmox/ansible/playbooks/containers/README.md)** - Container deployment guide and troubleshooting
- **[Terraform Infrastructure](proxmox/terraform/README.md)** - Infrastructure as Code implementation

### Quick Links
- [Prerequisites and Requirements](GETTING_STARTED.md#prerequisites)
- [Step-by-Step Installation](GETTING_STARTED.md#installation-steps)
- [Configuration Examples](CONFIGURATION.md#configuration-examples)
- [Troubleshooting Guide](GETTING_STARTED.md#troubleshooting)
- [Container Management](proxmox/ansible/playbooks/containers/README.md#container-management)

## 🤝 Contributing

We welcome contributions to improve the HomeLab project! Here's how you can help:

### Development Setup
1. **Fork the repository** and clone your fork
2. **Create a feature branch** for your changes
3. **Test thoroughly** in a development environment
4. **Update documentation** for any new features or changes
5. **Submit a pull request** with a clear description

### Contribution Guidelines
- Follow existing code style and documentation patterns
- Test all changes in a isolated environment first
- Update relevant documentation and examples
- Include troubleshooting information for new features
- Ensure security best practices are maintained

### Areas for Contribution
- **New Container Types**: Add support for additional applications
- **Security Enhancements**: Improve security configurations and practices
- **Documentation**: Enhance guides, examples, and troubleshooting
- **Testing**: Develop automated testing and validation
- **Templates**: Create reusable configurations for common setups

## 📄 License

This project is provided under the MIT License. See the LICENSE file for details.

## 🙏 Acknowledgments

- **Proxmox VE Team**: For providing an excellent virtualization platform
- **Ansible Community**: For powerful automation and configuration management tools
- **Terraform Team**: For infrastructure as code capabilities
- **Open Source Community**: For the tools and libraries that make this project possible

## 📞 Support

- **Documentation**: Check the comprehensive guides in this repository
- **Issues**: Report bugs and feature requests via GitHub Issues
- **Community**: Share experiences and get help from other users
- **Security**: Report security vulnerabilities responsibly

---

**Happy HomeLab Building! 🏠⚙️**

#### Service Configuration Problems
```bash
# Check service status in container
pct exec {container_id} -- systemctl status service-name

# View service logs
pct exec {container_id} -- journalctl -u service-name -f

# Test SSH access
ssh -i tmp/ssh_keys/container_ssh root@192.168.4.{container_id}
```

#### Terraform State Issues
```bash
# Check state
terraform state list

# Refresh state
terraform refresh

# Fix state conflicts
terraform import proxmox_virtual_environment_container.container {container_id}
```

### Debug Mode
Enable verbose logging in scripts:
```bash
export DEBUG=1
./configure-proxmox.sh
```

### Getting Help
1. Check individual component README files for detailed troubleshooting
2. Review Proxmox logs: `/var/log/pve/`
3. Check Ansible output for configuration errors
4. Examine Terraform state and plan output
5. Test API connectivity and credentials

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
