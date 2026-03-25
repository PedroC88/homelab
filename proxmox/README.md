# Proxmox Infrastructure Management 🏗️

This directory contains the core infrastructure management components for the HomeLab system. It provides automated deployment and configuration of Proxmox VE containers and virtual machines using a hybrid Ansible + Terraform approach.

## 🎯 Purpose and Goals

The Proxmox infrastructure management system enables:

- **Automated Container Deployment**: Deploy LXC containers with consistent configuration
- **Service Configuration**: Install and configure applications (Plex, qBittorrent, etc.)
- **Security Hardening**: Implement user namespace mapping and proper permissions
- **Infrastructure as Code**: Version-controlled, reproducible deployments
- **Hybrid Automation**: Combine Ansible's flexibility with Terraform's state management

## 📁 Directory Structure

```
proxmox/
├── configure-proxmox.sh              # Main deployment script
├── configure-proxmox.yml             # Deployment configuration
├── load-helper-functions.sh          # Shared utility functions
├── ansible/                          # Ansible configuration management
│   ├── ansible.cfg                   # Ansible configuration
│   ├── inventories/                  # Host and group definitions
│   │   ├── inventory-root.ini         # Main inventory file
│   │   └── containers/               # Container-specific inventories
│   ├── playbooks/                    # Automation playbooks
│   │   ├── containers/               # Container deployment and setup
│   │   ├── proxmox/                  # Proxmox server configuration
│   │   └── vms/                      # Virtual machine playbooks
│   └── variables/                    # Configuration variables
│       ├── proxmox-infrastructure.yml # Core infrastructure config
│       ├── containers/               # Container configurations
│       ├── vms/                      # VM configurations
│       ├── security/                 # Security settings
│       └── templates/                # Jinja2 templates
├── terraform/                        # Infrastructure provisioning
│   ├── containers/                   # Container Terraform modules
│   │   ├── main.tf                   # Provider configuration
│   │   ├── variables.tf              # Variable definitions
│   │   ├── container.tf              # Container resource definition
│   │   └── instances/               # Per-service deployments
│   └── vms/                          # Virtual machine modules
└── tmp/                             # Temporary files (auto-generated)
    ├── ssl_certs/                    # Generated SSL certificates
    └── ssh_keys/                     # Generated SSH keys
```

## 🚀 Quick Start

### Prerequisites
- Proxmox VE server with API access
- Linux workstation with bash shell
- Network connectivity to Proxmox server
- Sudo privileges on workstation

### Basic Usage

1. **Configure infrastructure settings**:
   ```bash
   nano ansible/variables/proxmox-infrastructure.yml
   ```

2. **Choose what to deploy**:
   ```bash
   nano configure-proxmox.yml
   ```

3. **Run deployment**:
   ```bash
   ./configure-proxmox.sh
   ```

## 🔧 Core Components

### Main Deployment Script

**File**: `configure-proxmox.sh`

The primary automation script that orchestrates the entire deployment process:

**Key Functions**:
- System updates (optional)
- SSL certificate generation and installation
- SSH key generation and deployment
- Ansible installation and configuration
- Infrastructure configuration
- Container deployment via Terraform
- Service-specific configuration

**Usage**:
```bash
./configure-proxmox.sh
```

The script reads configuration from `configure-proxmox.yml` to determine which components to deploy.

### Configuration Management (Ansible)

**Directory**: `ansible/`

Handles configuration management, template generation, and service setup:

#### Key Features:
- **Dynamic configuration generation**: Jinja2 templates create Terraform configs
- **Service installation**: Automated application setup and configuration
- **Security management**: SSH keys, SSL certificates, user management
- **Idempotent operations**: Safe to run multiple times

#### Main Playbooks:
- `playbooks/containers/install-container.yml`: Deploy container infrastructure
- `playbooks/containers/plex-setup.yml`: Configure Plex Media Server
- `playbooks/containers/torrents-setup.yml`: Configure qBittorrent
- `playbooks/containers/openvpn-setup.yml`: Configure OpenVPN server
- `playbooks/containers/proxmox-backup-setup.yml`: Configure Proxmox Backup Server

### Infrastructure Provisioning (Terraform)

**Directory**: `terraform/`

Manages infrastructure state and resource provisioning:

#### Key Features:
- **Proxmox provider integration**: Direct API communication with Proxmox
- **State management**: Track infrastructure changes and dependencies
- **Resource isolation**: Separate instances for each service
- **Rollback capabilities**: Terraform state enables safe rollbacks

#### Resource Types:
- **LXC Containers**: Unprivileged containers with proper security
- **Virtual Machines**: Full VMs for complex services
- **Network Configuration**: Bridge networking and IP assignment
- **Storage Management**: Disk allocation and mount points

### Helper Functions

**File**: `load-helper-functions.sh`

Provides shared utility functions used across the system:

#### Key Functions:
- `update-system()`: System package management
- `generate-self-signed-root-ssl-certificate()`: SSL certificate generation
- `generate-self-signed-ssl-certificate()`: Service-specific certificates
- `generate-ssh-keys()`: SSH key generation and deployment
- `install-ansible()`: Ansible installation and setup
- `validate-paths()`: Directory structure validation
- `install-container()`: Container deployment wrapper

## 🛠️ Deployment Process

### Automated Deployment Flow

The deployment follows a carefully orchestrated sequence:

1. **Prerequisites Check**: Verify system requirements and dependencies
2. **Optional Updates**: Update system packages if requested
3. **SSL Setup**: Generate and install SSL certificates for Proxmox
4. **SSH Setup**: Generate and deploy SSH keys for authentication
5. **Ansible Installation**: Install Ansible and required collections
6. **Infrastructure Validation**: Verify API access and paths
7. **Configuration Generation**: Create Terraform configs from templates
8. **Container Deployment**: Deploy containers via Terraform
9. **Service Configuration**: Install and configure applications
10. **Health Verification**: Verify services are running correctly

### Manual Deployment Options

#### Infrastructure Only
```bash
# Generate Terraform configuration without deployment
ansible-playbook ansible/playbooks/generate-terraform-config.yml \
  -e "@ansible/variables/proxmox-infrastructure.yml"
```

#### Container Deployment Only
```bash
# Deploy container without service configuration
ansible-playbook ansible/playbooks/containers/install-container.yml \
  -e "@ansible/variables/containers/plex-variables.yml"
```

#### Service Configuration Only
```bash
# Configure service in existing container
ansible-playbook ansible/playbooks/containers/plex-setup.yml \
  -e "@ansible/variables/containers/plex-variables.yml"
```

## 📊 Container Management

### Supported Services

| Service | Container ID | Ports | Description |
|---------|-------------|--------|-------------|
| **Proxmox Backup** | 101 | 8007 | Backup server integration |
| **Monitor** | 102 | 3000 | Prometheus + Grafana dashboard |
| **getHomepage** | 109 | 3000 | Dashboard & homepage for your services |
| **Plex** | 111 | 32400 | Media server with transcoding |
| **qBittorrent** | 112 | 8080 | Torrent client with Vue web UI |

### Adding New Containers

To add support for a new service (plex is used as an example, you can use any other):

1. **Create variables file**:
   ```bash
   cp ansible/variables/containers/plex-variables.yml \
      ansible/variables/containers/newapp-variables.yml
   ```

2. **Edit configuration**:
   ```bash
   nano ansible/variables/containers/newapp-variables.yml
   ```
   ```yaml
   container_id: 115                    # Choose unique ID
   container_type: "newapp"             # Service identifier
   container_hostname: "newapp.local"   # Container hostname
   # ... other settings
   ```

3. **Create setup playbook**:
   ```bash
   cp ansible/playbooks/containers/plex-setup.yml \
      ansible/playbooks/containers/newapp-setup.yml
   ```

4. **Create inventory** (if needed):
   ```bash
   cp ansible/inventories/containers/plex-inventory.ini \
      ansible/inventories/containers/newapp-inventory.ini
   ```

5. **Update deployment configuration**:
   ```bash
   nano configure-proxmox.yml
   ```
   ```yaml
   deployNewAppContainer: yes
   ```

6. **Update main script** (optional):
   Add deployment logic to `configure-proxmox.sh` or use manual deployment

### Container Lifecycle Management

#### Start/Stop Containers
```bash
# Start container
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct start 111"

# Stop container
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct stop 111"

# Check status
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct list"
```

#### Container Maintenance
```bash
# Update packages in container
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct exec 111 -- apt update && apt upgrade -y"

# Access container console
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct enter 111"

# Check container logs
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct exec 111 -- journalctl -f"
```

## 🔄 Configuration Management

### Variable Hierarchy

Configuration follows a hierarchical structure:

1. **Infrastructure variables**: Global Proxmox and network settings
2. **Container variables**: Container-specific resource and network settings
3. **Security variables**: Authentication, certificates, and SSH keys
4. **Source variables**: File paths and directories (auto-generated)

### Template System

The system uses Jinja2 templates to generate Terraform configuration:

- **Infrastructure template**: `variables/templates/proxmox-infrastructure.tfvars.j2`
- **Container template**: `variables/templates/container-config.tfvars.j2`
- **Automatic generation**: Templates are processed by Ansible during deployment

### Configuration Validation

#### Built-in Validation
- **Syntax checking**: YAML syntax validation
- **Required fields**: Ensures all required variables are present
- **Unique constraints**: Prevents duplicate container IDs
- **Network validation**: Verifies IP ranges and network configuration

#### Manual Validation
```bash
# Check configuration syntax
ansible-playbook --syntax-check ansible/playbooks/containers/install-container.yml

# Validate Terraform configuration
cd terraform/containers/instances/plex/
terraform validate

# Test API connectivity
curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=YOUR-TOKEN" \
  https://proxmox-ip:8006/api2/json/version
```

## 📈 Advanced Usage

### Custom Configurations

#### Override Variables
```bash
# Deploy with custom settings
ansible-playbook ansible/playbooks/containers/install-container.yml \
  -e "@ansible/variables/containers/plex-variables.yml" \
  -e "container_memory=8192" \
  -e "container_cores=4"
```

#### Environment-Specific Configs
```bash
# Use different variable files for different environments
ansible-playbook ansible/playbooks/containers/install-container.yml \
  -e "@ansible/variables/environments/production/plex-variables.yml"
```

### Selective Deployment

#### Deploy Infrastructure Only
```bash
# Generate configuration files without deployment
./configure-proxmox.sh
# Stop after configuration generation
```

#### Deploy Specific Services
```bash
# Deploy only Plex
ansible-playbook ansible/playbooks/containers/install-container.yml \
  -e "@ansible/variables/containers/plex-variables.yml"

# Deploy multiple services
for service in plex torrents openvpn; do
  ansible-playbook ansible/playbooks/containers/install-container.yml \
    -e "@ansible/variables/containers/${service}-variables.yml"
done
```

### State Management

#### Terraform State Operations
```bash
# Check current state
cd terraform/containers/instances/plex/
terraform state list

# Show resource details
terraform state show proxmox_virtual_environment_container.container

# Import existing resource
terraform import proxmox_virtual_environment_container.container proxmox:111
```

#### Backup and Restore
```bash
# Backup Terraform state
cp terraform/*.tfstate ~/backups/terraform-state-$(date +%Y%m%d).backup

# Backup configuration
tar -czf ~/backups/homelab-config-$(date +%Y%m%d).tar.gz ansible/variables/
```

## 🔒 Security Features

### User Namespace Mapping (Idmap)

Each container uses isolated user namespace mapping:

- **Unique UID/GID ranges**: Each container gets 65536 unique IDs
- **Automatic calculation**: Range based on container ID (container_id × 65536)
- **Security isolation**: Prevents container escape and privilege escalation
- **Proper permissions**: Automatic filesystem ownership correction

### Authentication Methods

#### API Token Authentication
- **Secure access**: No password-based authentication
- **Scoped permissions**: Tokens can be limited to specific operations
- **Revocable**: Tokens can be disabled without changing passwords

#### SSH Key Authentication
- **Passwordless access**: No password required for SSH
- **Key-based security**: Uses modern ED25519 cryptography
- **Automatic deployment**: Keys are generated and installed automatically


### SSH Key Locations
- Container keys: `../tmp/ssh_keys/{service_name}_id_ed25519`
- General Proxmox key: `../tmp/ssh_keys/proxmox`

### Certificate Management

#### SSL Certificate Generation
- **Self-signed certificates**: Automatically generated for development
- **Root CA creation**: Local certificate authority for trust
- **Browser integration**: Instructions for importing certificates

## 🐛 Troubleshooting

### Common Issues and Solutions

#### Container Creation Failures
```bash
# Check available templates
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pveam available | grep ubuntu"

# Verify storage space
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pvesm status"

# Check container ID conflicts
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct list"
```

#### Network Connectivity Issues
```bash
# Test container network
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct exec 111 -- ping 8.8.8.8"

# Check DNS resolution
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct exec 111 -- nslookup google.com"

# Verify service ports
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "pct exec 111 -- netstat -tlnp"
```

#### Authentication Problems
```bash
# Test API access
curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=YOUR-TOKEN" \
  https://proxmox-ip:8006/api2/json/version

# Verify SSH keys
ssh -i tmp/ssh_keys/proxmox root@proxmox-ip "hostname"

# Check key permissions
ls -la tmp/ssh_keys/
```

For detailed troubleshooting, see the main [TROUBLESHOOTING.md](../TROUBLESHOOTING.md) guide.

## 🔗 Related Documentation

- [Main Project Documentation](../README.md)
- [Getting Started Guide](../GETTING_STARTED.md)
- [Configuration Reference](../CONFIGURATION.md)
- [System Architecture](../ARCHITECTURE.md)
- [Ansible Configuration](ansible/README.md)
- [Terraform Infrastructure](terraform/README.md)
- [Container Deployment](ansible/playbooks/containers/README.md)

## 🤝 Contributing

### Development Workflow

1. **Fork the repository**
2. **Create feature branch**: `git checkout -b feature/new-service`
3. **Test changes**: Deploy in development environment
4. **Update documentation**: Add/update relevant documentation
5. **Submit pull request**: Include detailed description of changes

### Testing Guidelines

- **Test in isolated environment**: Don't test on production systems
- **Verify idempotency**: Ensure playbooks can run multiple times safely
- **Check all services**: Verify all services work after changes
- **Document limitations**: Note any known issues or limitations

### Code Standards

- **YAML formatting**: Use consistent indentation (2 spaces)
- **Variable naming**: Use descriptive names with consistent prefixes
- **Comment complex logic**: Add comments for non-obvious operations
- **Error handling**: Include proper error handling and rollback

This Proxmox infrastructure management system provides a robust foundation for automated container deployment and management. The modular design allows for easy extension and customization while maintaining security and operational excellence.
