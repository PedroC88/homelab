# Configuration Reference 📋

This document provides a comprehensive reference for all configuration options available in the HomeLab Proxmox infrastructure management system. Use this as your complete guide for customizing the infrastructure to your specific needs.

## 📋 Configuration File Overview

### File Structure
```
proxmox/ansible/variables/
├── proxmox-infrastructure.yml     # Core infrastructure settings
├── requirements.yml               # Ansible requirements
├── source-code-variables.yml      # Auto-generated source paths
├── user-account.yml               # User account settings
├── containers/                    # Container configurations
│   ├── plex-variables.yml         # Plex Media Server settings
│   ├── torrents-variables.yml     # qBittorrent settings
│   ├── openvpn-variables.yml      # OpenVPN server settings
│   └── proxmox-backup-variables.yml # Backup server settings
│   ├── gethomepage-variables.yml # getHomepage dashboard settings
├── security/                      # Security configurations
│   └── user-account.yml           # Security user settings
├── vms/                           # Virtual machine configurations
│   ├── trueNAS-variables.yml      # TrueNAS storage server
│   └── hass-variables.yml         # Home Assistant
└── templates/                     # Jinja2 templates (auto-generated)
    ├── container-config.tfvars.j2
    └── proxmox-infrastructure.tfvars.j2
```

### Configuration Hierarchy
1. **Infrastructure** → Core Proxmox and network settings
2. **Security** → Authentication, certificates, SSH keys
3. **Containers** → Individual container specifications
4. **VMs** → Virtual machine configurations
5. **Templates** → Dynamic configuration generation

## 🏗️ Infrastructure Configuration

### File: `proxmox-infrastructure.yml`

This is the main configuration file that defines your Proxmox environment and global settings.

#### Proxmox Server Settings
```yaml
# Proxmox Infrastructure Settings
proxmox_server_ip: "192.168.1.100"
  # Description: IP address of your Proxmox VE server
  # Type: String (IP address)
  # Required: Yes
  # Example: "10.0.1.100", "192.168.1.50"

proxmox_server_port: "8006"
  # Description: Web UI and API port for Proxmox
  # Type: String (port number)
  # Required: Yes
  # Default: "8006"
  # Note: Change only if you've customized Proxmox port

proxmox_node: "proxmox"
  # Description: Name of the Proxmox node
  # Type: String
  # Required: Yes
  # Note: Must match the node name in Proxmox cluster
  # Find with: ssh root@proxmox-ip "hostname"
```

#### API Authentication
```yaml
# Proxmox API Configuration
proxmox_api_token_id: "root@pam!ansible"
  # Description: API token identifier
  # Type: String
  # Required: Yes
  # Format: "user@realm!tokenname"
  # Example: "automation@pve!deploy"
  # Create in: Datacenter → Permissions → API Tokens

proxmox_api_token_secret: "your-token-secret"
  # Description: API token secret
  # Type: String (UUID format)
  # Required: Yes
  # Security: Keep secret, never commit to version control
  # Example: "your-api-token-secret-here"
  # Note: Generated when creating API token
```

#### Network Configuration
```yaml
# Network Configuration
proxmox_network_subnet: "192.168.1"
  # Description: Network subnet without CIDR notation
  # Type: String
  # Required: Yes
  # Note: Containers will get IPs like 192.168.1.111, 192.168.1.112

proxmox_network_netmask: "24"
  # Description: Network mask in CIDR notation
  # Type: String or Integer
  # Required: Yes
  # Common values: "24" (/24), "16" (/16), "8" (/8)
  # Example: "24" = 255.255.255.0

proxmox_network_gateway: "192.168.1.1"
  # Description: Default gateway for containers
  # Type: String
  # Required: Yes
```

#### Storage Configuration
```yaml
# Storage Configuration
proxmox_storage_main: "local"
  # Description: Storage for ISOs, templates, and backups
  # Type: String
  # Required: Yes
  # Common values: "local"
  # Find available: ssh root@proxmox-ip "pvesm status"

proxmox_storage_node: "local-lvm"
  # Description: Storage backend for container disks
  # Type: String
  # Required: Yes
  # Common values: "local-lvm", "local-zfs", "ceph"
  # Note: Must have sufficient space for all containers

proxmox_storage_container_templates_path: "/var/lib/vz/template/cache"
  # Description: File system path for container templates
  # Type: String (absolute path)
  # Required: Yes
  # Default: "/var/lib/vz/template/cache"
  # Note: Don't change unless you've customized Proxmox
```

#### Mount Points and NAS Integration
```yaml
# Mount Points Configuration
proxmox_mount_point_root: "/mnt"
  # Description: Root directory for all mount points
  # Type: String (absolute path)
  # Default: "/mnt"

proxmox_mount_point_smb: "/mnt/smb"
  # Description: SMB/CIFS mount point directory
  # Type: String (absolute path)
  # Default: "/mnt/smb"

proxmox_mount_point_plex: "/mnt/smb/plex"
  # Description: Plex media storage mount point
  # Type: String (absolute path)
  # Default: "/mnt/smb/plex"

# NAS Configuration (Optional)
nas_server_ip: "192.168.1.10"
  # Description: IP address of NAS server for shared storage

container_nas_username: "media"
  # Description: Username for NAS access
6. **getHomepage** → Dashboard container settings
  # Type: String
  # Required: Only if using shared storage
  # Note: User should have read/write access to shares
```

## 📦 Container Configuration

Each container has its own configuration file in the `containers/` directory. Here are the detailed options:

### Common Container Settings

All containers share these base settings:

```yaml
# Container Identity
container_id: 111
  # Description: Unique container ID in Proxmox
  # Type: Integer
  # Required: Yes
  # Range: 100-999 (avoid conflicts)
  # Note: Each container must have a unique ID

container_type: "plex"
  # Description: Type identifier for the container
  # Type: String
  # Required: Yes
  # Common values: "plex", "torrents", "openvpn", "proxmox-backup"
  # Note: Used for organizing and identifying containers

container_hostname: "plex.local"
  # Description: Hostname for the container
  # Type: String
  # Required: Yes
  # Format: alphanumeric with dots and hyphens
  # Example: "media-server.local", "downloads.lab"

container_description: "Plex Media Server container"
  
### getHomepage Dashboard

**File**: `containers/gethomepage-variables.yml`

```yaml
# getHomepage-specific settings (inherits common container settings)
container_id: 113
container_type: "gethomepage"
container_hostname: "gethomepage.local"
container_memory: 1024                # 1GB is enough for dashboard
container_cores: 1                    # 1 core is sufficient
container_storage_size: 4             # 4GB for OS and app

# getHomepage user configuration
container_default_user_group: "gethomepage"
container_default_user_home_path: "/var/lib/gethomepage"

# Network (IP will be proxmox_network_subnet.container_id)
# Result: 192.168.1.113 if subnet is "192.168.1"
```

**Post-deployment access**: `http://192.168.1.113:3000`
  # Description: Human-readable description
  # Type: String
  # Required: No
  # Example: "Production Plex server with 4K support"
```

### Resource Allocation
```yaml
# Resource Configuration
container_memory: 4096
  # Description: RAM allocation in MB
  # Type: Integer
  # Required: Yes
  # Minimum: 512 (basic services)
  # Recommended: 2048+ (media servers)
  # High-performance: 4096+ (4K transcoding)

container_cores: 2
  # Description: CPU cores allocated to container
  # Type: Integer
  # Required: Yes
  # Range: 1-8 (depends on host CPU)
  # Note: More cores help with transcoding and encoding

container_storage_size: 8
  # Description: Container disk size in GB
  # Type: Integer
  # Required: Yes
  # Minimum: 4GB (basic OS)
  # Recommended: 8GB+ (with applications)
  # Note: Separate from mounted storage

container_storage: "local-lvm"
  # Description: Storage backend for container
  # Type: String
  # Required: Yes
  # Common values: "local-lvm", "local-zfs"
  # Note: Must match available storage pools
```

### Container Behavior
```yaml
# Container Lifecycle
container_unprivileged: true
  # Description: Run container in unprivileged mode
  # Type: Boolean
  # Required: Yes
  # Default: true
  # Security: Always use true for security

container_onboot: true
  # Description: Start container when Proxmox boots
  # Type: Boolean
  # Required: Yes
  # Default: true for production services

container_start: true
  # Description: Start container after creation
  # Type: Boolean
  # Required: Yes
  # Default: true
  # Note: Set false for manual control

# Template Configuration
container_template: "ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst"
  # Description: LXC template to use
  # Type: String
  # Required: Yes
  # Check available: ssh root@proxmox-ip "pveam available | grep ubuntu"
  # Update regularly for security patches
```

### User Configuration
```yaml
# User Settings
container_default_user: "your_username"
  # Description: Primary user account in container
  # Type: String
  # Required: Yes
  # Note: Will be created with sudo privileges; use your preferred username

container_default_user_group: "plex"
  # Description: Primary group for service user
  # Type: String
  # Required: Yes
  # Example: "plex", "qbittorrent", "openvpn"

container_default_user_home_path: "/var/lib/plex"
  # Description: Home directory for service user
  # Type: String (absolute path)
  # Required: Yes
  # Common patterns: "/var/lib/servicename"
```

## 🎯 Service-Specific Configurations

### Plex Media Server

**File**: `containers/plex-variables.yml`

```yaml
# Plex-specific settings (inherits common container settings)
container_id: 111
container_type: "plex"
container_hostname: "plex.local"
container_memory: 4096                # 4GB for smooth operation
container_cores: 2                    # 2+ cores for transcoding
container_storage_size: 8             # 8GB for OS and Plex app

# Plex user configuration
container_default_user_group: "plex"
container_default_user_home_path: "/var/lib/plex"

# Network (IP will be proxmox_network_subnet.container_id)
# Result: 192.168.1.114 if subnet is "192.168.1"
```

**Post-deployment access**: `https://192.168.1.114:8007`

### qBittorrent (Torrents)

**File**: `containers/torrents-variables.yml`

```yaml
# qBittorrent-specific settings
container_id: 112
container_type: "torrents"
container_hostname: "torrents.local"
container_memory: 4096                # 4GB for download handling
container_cores: 2                    # 2 cores sufficient
container_storage_size: 8             # 8GB for OS and app

# qBittorrent user configuration
container_default_user_group: "qbittorrent"
container_default_user_home_path: "/var/lib/qbittorrent"
```

**Post-deployment access**: `http://192.168.1.112:8080`
**Default credentials**: `admin` / `adminadmin` (change immediately)

### OpenVPN Server

**File**: `containers/openvpn-variables.yml`

```yaml
# OpenVPN-specific settings
container_id: 113
container_type: "openvpn"
container_hostname: "openvpn.local"
container_memory: 1024                # 1GB sufficient for VPN
container_cores: 1                    # 1 core sufficient
container_storage_size: 4             # 4GB sufficient

# OpenVPN user configuration
container_default_user_group: "openvpn"
container_default_user_home_path: "/etc/openvpn"
```

**Service port**: 1194/UDP
**Management**: SSH into container for client certificate generation

### Proxmox Backup Server (PBS)

**File**: `containers/pbs-variables.yml`

```yaml
# PBS Container Configuration
container_id: 101                     # Core service, low ID preferred
container_type: "pbs"                 # Proxmox Backup Server
container_hostname: "pbs.local"
container_memory: 4096                # 4GB for backup operations
container_cores: 2                    # 2 cores for compression
container_storage_size: 32            # 32GB for OS and PBS app

# PBS user configuration
container_default_user_group: "proxmox-backup"
container_default_user_home_path: "/home/pedro"
container_nas_username: "pbs"         # NAS user for backup storage

# Backup Configuration (Optional)
container_backup_enabled: true        # Enable backup storage integration
container_backup_immediate: true      # Run immediate backup after setup
container_backup_id: "all-weekly"     # Backup job identifier
container_excluded_ids_from_backups:  # VMs/Containers to exclude
  - "100"  # TrueNAS VM
  - "101"  # PBS container itself
container_backup_compression: "zstd"  # Compression algorithm
container_backup_mode: "snapshot"     # snapshot | suspend | stop
container_backup_schedule: "sun 02:00" # Weekly on Sundays at 2:00 AM
container_backup_prune_method: "keep-last=4,keep-monthly=2"
```

**Post-deployment access**: `https://192.168.1.101:8007`

**Key Features**:
- **Automatic SSL fingerprint detection** for secure Proxmox integration
- **Secure password prompts** for authentication (no passwords in files)
- **Conditional backup configuration** - only runs when `container_backup_enabled: true`
- **Immediate backup option** - runs first backup when `container_backup_immediate: true`
- **NAS integration** for backup storage (when configured)
- **Automatic datastore creation** and initialization

## 🖥️ Virtual Machine Configuration

### TrueNAS Storage Server

**File**: `vms/trueNAS-variables.yml`

```yaml
# TrueNAS VM Configuration
vm_id: 200
vm_type: "truenas"
vm_name: "TrueNAS-Storage"
vm_description: "TrueNAS SCALE storage server"

# Resource allocation
vm_memory: 8192                       # 8GB minimum for TrueNAS
vm_cores: 4                           # 4 cores for storage operations
vm_sockets: 1
vm_numa: false

# Storage configuration
vm_disk_size: 32                      # 32GB for TrueNAS OS
vm_disk_storage: "local-lvm"
vm_disk_format: "qcow2"

# Network configuration
vm_network_bridge: "vmbr0"
vm_network_model: "virtio"

# ISO configuration
vm_iso_storage: "local"
vm_iso_file: "TrueNAS-SCALE-25.04.1.iso"
```

**Post-deployment**: Configure storage pools and shares via web interface

### Home Assistant

**File**: `vms/hass-variables.yml`

```yaml
# Home Assistant VM Configuration
vm_id: 201
vm_type: "hass"
vm_name: "HomeAssistant"
vm_description: "Home Assistant OS virtual machine"

# Resource allocation
vm_memory: 4096                       # 4GB for Home Assistant
vm_cores: 2                           # 2 cores sufficient
vm_sockets: 1

# Storage configuration
vm_disk_size: 32                      # 32GB for HAOS and data
vm_disk_storage: "local-lvm"
vm_disk_format: "qcow2"

# Network configuration
vm_network_bridge: "vmbr0"
vm_network_model: "virtio"

# HAOS image configuration
vm_iso_storage: "local"
vm_iso_file: "haos_ova-16.0.qcow2"
```

**Post-deployment access**: `http://192.168.1.201:8123`

## 🔐 Security Configuration

### User Account Settings

**File**: `security/user-account.yml`

```yaml
# Security user configuration
security_user_name: "ansible"
  # Description: Dedicated user for automation
  # Type: String
  # Required: Yes
  # Note: Created on Proxmox host for SSH access

security_user_groups:
  - "sudo"
  - "adm"
  # Description: Groups for security user
  # Type: List
  # Required: Yes
  # Note: sudo group provides administrative access

security_user_shell: "/bin/bash"
  # Description: Default shell for security user
  # Type: String
  # Required: Yes
  # Common values: "/bin/bash", "/bin/zsh"

# SSH key configuration
security_ssh_key_type: "ed25519"
  # Description: SSH key algorithm
  # Type: String
  # Required: Yes
  # Recommended: "ed25519" (most secure)
  # Alternative: "rsa" (if ed25519 not supported)

security_ssh_key_bits: 4096
  # Description: Key size in bits (for RSA keys)
  # Type: Integer
  # Required: Only for RSA keys
  # Minimum: 2048, Recommended: 4096
```

## 🎛️ Ansible Requirements

**File**: `requirements.yml`

```yaml
# Ansible Collections
collections:
  - name: community.general
    version: ">=6.0.0"
    # Description: General Ansible modules
    # Required for: File operations, service management

  - name: ansible.posix
    version: ">=1.4.0"
    # Description: POSIX system modules
    # Required for: User management, permissions

  - name: community.crypto
    version: ">=2.10.0"
    # Description: Cryptographic operations
    # Required for: SSL certificate generation

  - name: kubernetes.core
    version: ">=2.4.0"
    # Description: Kubernetes management (optional)
    # Required for: Future k8s integration
```

## 📊 Template Configuration

The system uses Jinja2 templates to generate Terraform configuration files automatically. These templates are processed by Ansible and should not be manually edited.

### Infrastructure Template: `proxmox-infrastructure.tfvars.j2`

```terraform
# Auto-generated Terraform configuration
# Source: proxmox-infrastructure.yml
# Generated: {{ ansible_date_time.iso8601 }}

# Proxmox API Configuration
proxmox_api_url = "https://{{ proxmox_server_ip }}:{{ proxmox_server_port }}/api2/json"
proxmox_api_token_id = "{{ proxmox_api_token_id }}"
proxmox_api_token_secret = "{{ proxmox_api_token_secret }}"
proxmox_node = "{{ proxmox_node }}"

# Network Configuration
network_subnet = "{{ proxmox_network_subnet }}"
network_netmask = "{{ proxmox_network_netmask }}"
network_gateway = "{{ proxmox_network_gateway }}"

# Storage Configuration
storage_main = "{{ proxmox_storage_main }}"
storage_node = "{{ proxmox_storage_node }}"
```

### Container Template: `container-config.tfvars.j2`

```terraform
# Auto-generated container configuration
# Container: {{ container_type }}
# Generated: {{ ansible_date_time.iso8601 }}

# Container Identity
container_id = {{ container_id }}
container_hostname = "{{ container_hostname }}"
container_description = "{{ container_description }}"

# Resource Allocation
container_memory = {{ container_memory }}
container_cores = {{ container_cores }}
container_storage_size = {{ container_storage_size }}

# Container Settings
container_unprivileged = {{ container_unprivileged | lower }}
container_onboot = {{ container_onboot | lower }}
container_start = {{ container_start | lower }}

# Network Configuration
container_ip = "{{ proxmox_network_subnet }}.{{ container_id }}"
container_gateway = "{{ proxmox_network_gateway }}"
```

## 📝 Configuration Examples

### Example 1: Basic Home Setup
```yaml
# Infrastructure
proxmox_server_ip: "192.168.1.100"
proxmox_node: "home-server"
proxmox_network_subnet: "192.168.1"
proxmox_network_gateway: "192.168.1.1"

# Plex Container (basic)
container_id: 100
container_hostname: "plex.home"
container_memory: 2048                # 2GB for basic transcoding
container_cores: 2
container_storage_size: 8
```

### Example 2: High-Performance Media Server
```yaml
# Infrastructure
proxmox_server_ip: "10.0.1.10"
proxmox_node: "media-cluster"
proxmox_network_subnet: "10.0.1"

# Plex Container (high-performance)
container_id: 200
container_hostname: "plex-4k.lab"
container_memory: 8192                # 8GB for 4K transcoding
container_cores: 4                    # 4 cores for multiple streams
container_storage_size: 16            # 16GB for larger cache
```

### Example 3: Development Environment
```yaml
# Infrastructure
proxmox_server_ip: "192.168.56.10"
proxmox_node: "dev-proxmox"
proxmox_network_subnet: "192.168.56"

# Container (development)
container_id: 150
container_hostname: "dev-server.local"
container_memory: 2048
container_cores: 1
container_storage_size: 10
container_onboot: false               # Don't auto-start dev containers
container_start: false                # Manual start only
```

## 🔧 Configuration Validation

### Required Validations

Before running the deployment, ensure:

1. **Unique container IDs**: No duplicate container_id values
2. **Valid IP addresses**: Proper format for all IP settings
3. **Sufficient resources**: Memory and storage within host limits
4. **Network compatibility**: Subnet matches your network
5. **API token validity**: Token exists and has proper permissions

### Validation Script

```bash
#!/bin/bash
# config-validator.sh - Basic configuration validation

config_errors=0

# Check required files exist
required_files=(
    "proxmox-infrastructure.yml"
    "containers/plex-variables.yml"
)

for file in "${required_files[@]}"; do
    if [[ ! -f "ansible/variables/$file" ]]; then
        echo "ERROR: Missing configuration file: $file"
        ((config_errors++))
    fi
done

# Check for duplicate container IDs
echo "Checking for duplicate container IDs..."
container_ids=$(grep -h "container_id:" ansible/variables/containers/*.yml | awk '{print $2}' | sort)
duplicate_ids=$(echo "$container_ids" | uniq -d)

if [[ -n "$duplicate_ids" ]]; then
    echo "ERROR: Duplicate container IDs found: $duplicate_ids"
    ((config_errors++))
fi

# Check API token format
token_id=$(grep -oP 'proxmox_api_token_id: "\K[^"]*' ansible/variables/proxmox-infrastructure.yml)
if [[ ! "$token_id" =~ ^[^@]+@[^!]+![^[:space:]]+$ ]]; then
    echo "ERROR: Invalid API token format: $token_id"
    echo "Expected format: user@realm!tokenname"
    ((config_errors++))
fi

# Check network subnet format
subnet=$(grep -oP 'proxmox_network_subnet: "\K[^"]*' ansible/variables/proxmox-infrastructure.yml)
if [[ ! "$subnet" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
    echo "ERROR: Invalid network subnet format: $subnet"
    echo "Expected format: 192.168.1 (without CIDR)"
    ((config_errors++))
fi

# Summary
if [[ $config_errors -eq 0 ]]; then
    echo "✓ Configuration validation passed"
    exit 0
else
    echo "✗ Configuration validation failed with $config_errors errors"
    exit 1
fi
```

### Running Validation

```bash
# Make script executable
chmod +x config-validator.sh

# Run validation
./config-validator.sh
```

## 🔄 Configuration Updates

### Updating Infrastructure Settings

1. **Edit configuration**:
   ```bash
   nano proxmox/ansible/variables/proxmox-infrastructure.yml
   ```

2. **Regenerate Terraform configuration**:
   ```bash
   cd proxmox/
   ansible-playbook ansible/playbooks/generate-terraform-config.yml
   ```

3. **Apply changes**:
   ```bash
   cd terraform/
   terraform plan -var-file="variables/proxmox-infrastructure.tfvars"
   terraform apply -var-file="variables/proxmox-infrastructure.tfvars"
   ```

### Updating Container Settings

1. **Edit container configuration**:
   ```bash
   nano proxmox/ansible/variables/containers/plex-variables.yml
   ```

2. **Update specific container**:
   ```bash
   ansible-playbook ansible/playbooks/containers/install-container.yml \
     -e "@ansible/variables/containers/plex-variables.yml"
   ```

3. **Reconfigure service** (if needed):
   ```bash
   ansible-playbook ansible/playbooks/containers/plex-setup.yml \
     -e "@ansible/variables/containers/plex-variables.yml"
   ```

### Adding New Containers

1. **Create configuration file**:
   ```bash
   cp ansible/variables/containers/plex-variables.yml \
      ansible/variables/containers/newservice-variables.yml
   ```

2. **Edit configuration**:
   ```bash
   nano ansible/variables/containers/newservice-variables.yml
   ```

3. **Update deployment script** (optional):
   ```bash
   nano configure-proxmox.yml
   ```
   ```yaml
   deployNewServiceContainer: yes
   ```

4. **Create setup playbook** (if needed):
   ```bash
   cp ansible/playbooks/containers/plex-setup.yml \
      ansible/playbooks/containers/newservice-setup.yml
   ```

## 📖 Configuration Best Practices

### Security
- **Never commit API tokens** to version control
- **Use unique container IDs** across all environments
- **Enable unprivileged containers** for security
- **Regular token rotation** for API access

### Resource Management
- **Monitor resource usage** and adjust allocations
- **Plan for growth** when sizing storage
- **Balance CPU allocation** across containers
- **Reserve resources** for the Proxmox host

### Network Planning
- **Document IP assignments** for easy reference
- **Plan subnet ranges** for future expansion
- **Consider VLAN separation** for security
- **Reserve IPs** for infrastructure services

### Maintenance
- **Regular configuration backups** using git
- **Test changes** in development environment
- **Document customizations** for team members
- **Version control** all configuration changes

This configuration reference provides complete documentation for all available settings and their usage in the HomeLab infrastructure system. Use it as your primary reference when customizing the system for your specific needs.
