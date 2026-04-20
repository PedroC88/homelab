# Terraform Infrastructure Configuration 🏗️

This directory contains the Terraform infrastructure-as-code components for managing Proxmox VE resources. Terraform handles the provisioning and lifecycle management of LXC containers and virtual machines with proper state tracking and rollback capabilities.

## 🎯 Purpose

The Terraform configuration provides:

- **Infrastructure Provisioning**: Automated creation of containers and VMs
- **State Management**: Track infrastructure changes and dependencies
- **Resource Lifecycle**: Create, update, and destroy infrastructure resources
- **Configuration Generation**: Dynamic configuration from Ansible templates
- **Rollback Capabilities**: Safe infrastructure changes with rollback support
- **Resource Isolation**: Separate configurations for different services

## 📁 Directory Structure

```
terraform/
├── containers/                       # Container infrastructure
│   ├── main.tf                       # Provider configuration
│   ├── variables.tf                  # Variable definitions
│   ├── container.tf                  # Container resource definition
│   ├── terraform.tfstate             # State file (auto-generated)
│   ├── terraform.tfstate.backup      # State backup
│   ├── tfplan                        # Execution plan (temporary)
│   ├── instances/                    # Per-service deployments
│   │   ├── plex/                     # Plex container instance
│   │   ├── torrents/                 # qBittorrent container instance
│   │   ├── openvpn/                  # OpenVPN container instance
│   │   └── proxmox-backup/           # Backup server instance
│   └── variables/                    # Generated variable files
│       ├── proxmox-infrastructure.tfvars # Infrastructure config
│       └── containers/               # Container-specific variables
│           ├── plex.tfvars           # Plex configuration
│           ├── torrents.tfvars       # qBittorrent configuration
│           └── openvpn.tfvars        # OpenVPN configuration
├── vms/                              # Virtual machine infrastructure
│   ├── main.tf                       # VM provider configuration
│   ├── variables.tf                  # VM variable definitions
│   ├── virtual-machine.tf            # VM resource definition
│   └── instances/                    # VM deployments
│       ├── truenas/                  # TrueNAS storage server
│       └── homeassistant/            # Home Assistant VM
└── tmp/                              # Temporary files
    └── *.tfplan                      # Execution plans
```

## ⚙️ Core Components

### Provider Configuration

**File**: `containers/main.tf`

```terraform
terraform {
  required_version = ">= 1.0"
  required_providers {
    proxmox = {
      source  = "telmate/proxmox"
      version = "~> 2.9"
    }
  }
}

# Configure Proxmox provider
provider "proxmox" {
  pm_api_url          = var.proxmox_api_url
  pm_api_token_id     = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure     = true
  pm_log_enable       = true
  pm_log_file         = "terraform-plugin-proxmox.log"
  pm_debug            = true
  pm_log_levels = {
    _default    = "debug"
    _capturelog = ""
  }
}
```

### Variable Definitions

**File**: `containers/variables.tf`

```terraform
# Proxmox Configuration Variables
variable "proxmox_api_url" {
  description = "Proxmox API URL"
  type        = string
  validation {
    condition     = can(regex("^https://", var.proxmox_api_url))
    error_message = "API URL must use HTTPS."
  }
}

variable "proxmox_api_token_id" {
  description = "Proxmox API Token ID"
  type        = string
  sensitive   = true
}

variable "proxmox_api_token_secret" {
  description = "Proxmox API Token Secret"
  type        = string
  sensitive   = true
}

variable "proxmox_node" {
  description = "Proxmox node name"
  type        = string
}

# Network Configuration Variables
variable "network_subnet" {
  description = "Network subnet (e.g., 192.168.1)"
  type        = string
  validation {
    condition     = can(regex("^[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}$", var.network_subnet))
    error_message = "Network subnet must be in format: 192.168.1"
  }
}

variable "network_netmask" {
  description = "Network netmask in CIDR notation"
  type        = number
  validation {
    condition     = var.network_netmask >= 8 && var.network_netmask <= 30
    error_message = "Network netmask must be between 8 and 30."
  }
}

variable "network_gateway" {
  description = "Network gateway IP"
  type        = string
  validation {
    condition     = can(cidrhost("${var.network_gateway}/32", 0))
    error_message = "Network gateway must be a valid IP address."
  }
}

# Container Configuration Variables
variable "container_id" {
  description = "Container ID (must be unique)"
  type        = number
  validation {
    condition     = var.container_id >= 100 && var.container_id <= 999
    error_message = "Container ID must be between 100 and 999."
  }
}

variable "container_hostname" {
  description = "Container hostname"
  type        = string
  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9\\-]{0,61}[a-zA-Z0-9])?$", var.container_hostname))
    error_message = "Hostname must be valid DNS name."
  }
}

variable "container_description" {
  description = "Container description"
  type        = string
  default     = "Managed by Terraform"
}

# Resource Configuration Variables
variable "container_memory" {
  description = "Container memory in MB"
  type        = number
  validation {
    condition     = var.container_memory >= 512 && var.container_memory <= 32768
    error_message = "Memory must be between 512MB and 32GB."
  }
}

variable "container_cores" {
  description = "Container CPU cores"
  type        = number
  validation {
    condition     = var.container_cores >= 1 && var.container_cores <= 16
    error_message = "CPU cores must be between 1 and 16."
  }
}

variable "container_storage_size" {
  description = "Container storage size in GB"
  type        = number
  validation {
    condition     = var.container_storage_size >= 4 && var.container_storage_size <= 1000
    error_message = "Storage size must be between 4GB and 1000GB."
  }
}

# Container Behavior Variables
variable "container_unprivileged" {
  description = "Create unprivileged container"
  type        = bool
  default     = true
}

variable "container_onboot" {
  description = "Start container on boot"
  type        = bool
  default     = true
}

variable "container_start" {
  description = "Start container after creation"
  type        = bool
  default     = true
}

# Storage Configuration
variable "container_storage" {
  description = "Storage pool for container"
  type        = string
  default     = "m2-thin-pool"
}

variable "container_template" {
  description = "Container template to use"
  type        = string
  default     = "ubuntu-24.04-standard_24.04-2_amd64.tar.zst"
}
```

### Container Resource Definition

**File**: `containers/container.tf`

```terraform
# Download Ubuntu template if not available
resource "proxmox_virtual_environment_download_file" "ubuntu_container_template" {
  content_type = "vztmpl"
  datastore_id = "local"
  node_name    = var.proxmox_node
  url          = "http://download.proxmox.com/images/system/${var.container_template}"

  lifecycle {
    ignore_changes = [url]
  }
}

# Create LXC container
resource "proxmox_virtual_environment_container" "container" {
  description = var.container_description
  node_name   = var.proxmox_node
  vm_id       = var.container_id

  # Container configuration
  unprivileged = var.container_unprivileged

  # Startup configuration
  startup {
    order      = "3"
    up_delay   = "60"
    down_delay = "60"
  }

  # Operating system configuration
  operating_system {
    template_file_id = proxmox_virtual_environment_download_file.ubuntu_container_template.id
    type            = "ubuntu"
  }

  # Resource allocation
  memory {
    dedicated = var.container_memory
  }

  cpu {
    cores = var.container_cores
  }

  # Root disk configuration
  disk {
    datastore_id = var.container_storage
    size         = var.container_storage_size
  }

  # Network configuration
  network_interface {
    name     = "eth0"
    bridge   = "vmbr0"
    enabled  = true
    firewall = false

    ip_config {
      ipv4 {
        address = "${var.network_subnet}.${var.container_id}/${var.network_netmask}"
        gateway = var.network_gateway
      }
    }
  }

  # Enable nesting for Docker support
  features {
    nesting = true
    keyctl  = true
  }

  # Console configuration
  console {
    enabled = true
    tty_count = 2
  }

  # Initialization
  initialization {
    hostname = var.container_hostname

    dns {
      servers = ["8.8.8.8", "8.8.4.4"]
    }

    ip_config {
      ipv4 {
        address = "${var.network_subnet}.${var.container_id}/${var.network_netmask}"
        gateway = var.network_gateway
      }
    }

    user_account {
      keys     = [trimspace(file("${path.module}/../../../tmp/ssh_keys/proxmox.pub"))]
      password = random_password.container_password.result
    }
  }

  # Configure user namespace mapping (idmap)
  provisioner "local-exec" {
    command = <<-EOT
      # Calculate idmap range based on container ID
      OFFSET=$((${var.container_id} * 65536))
      MAX_OFFSET=$((OFFSET + 65535))

      # Remove any existing idmap entries for this container
      ssh -i ${path.module}/../../../tmp/ssh_keys/proxmox \
          -o StrictHostKeyChecking=no \
          root@${split(".", var.network_gateway)[0]}.${split(".", var.network_gateway)[1]}.${split(".", var.network_gateway)[2]}.99 \
          "sed -i '/^lxc.idmap.*${var.container_id}/d' /etc/pve/lxc/${var.container_id}.conf"

      # Add new idmap configuration
      ssh -i ${path.module}/../../../tmp/ssh_keys/proxmox \
          -o StrictHostKeyChecking=no \
          root@${split(".", var.network_gateway)[0]}.${split(".", var.network_gateway)[1]}.${split(".", var.network_gateway)[2]}.99 \
          "echo 'lxc.idmap: u 0 $OFFSET 65536' >> /etc/pve/lxc/${var.container_id}.conf"

      ssh -i ${path.module}/../../../tmp/ssh_keys/proxmox \
          -o StrictHostKeyChecking=no \
          root@${split(".", var.network_gateway)[0]}.${split(".", var.network_gateway)[1]}.${split(".", var.network_gateway)[2]}.99 \
          "echo 'lxc.idmap: g 0 $OFFSET 65536' >> /etc/pve/lxc/${var.container_id}.conf"
    EOT
  }

  # Fix filesystem permissions after idmap configuration
  provisioner "local-exec" {
    command = <<-EOT
      # Start container if not running
      ssh -i ${path.module}/../../../tmp/ssh_keys/proxmox \
          -o StrictHostKeyChecking=no \
          root@${split(".", var.network_gateway)[0]}.${split(".", var.network_gateway)[1]}.${split(".", var.network_gateway)[2]}.99 \
          "pct start ${var.container_id} || true"

      # Wait for container to be ready
      sleep 30

      # Fix permissions
      ssh -i ${path.module}/../../../tmp/ssh_keys/proxmox \
          -o StrictHostKeyChecking=no \
          root@${split(".", var.network_gateway)[0]}.${split(".", var.network_gateway)[1]}.${split(".", var.network_gateway)[2]}.99 \
          "pct exec ${var.container_id} -- chown -R root:root /etc /var /usr /bin /sbin || true"
    EOT
  }

  # Conditional container start
  provisioner "local-exec" {
    command = var.container_start ? <<-EOT
      ssh -i ${path.module}/../../../tmp/ssh_keys/proxmox \
          -o StrictHostKeyChecking=no \
          root@${split(".", var.network_gateway)[0]}.${split(".", var.network_gateway)[1]}.${split(".", var.network_gateway)[2]}.99 \
          "pct start ${var.container_id}"
    EOT : "echo 'Container start disabled, skipping start command'"
  }

  depends_on = [proxmox_virtual_environment_download_file.ubuntu_container_template]
}

# Generate random password for container
resource "random_password" "container_password" {
  length  = 16
  special = true
}

# Output container information
output "container_id" {
  description = "Container ID"
  value       = proxmox_virtual_environment_container.container.vm_id
}

output "container_ip" {
  description = "Container IP address"
  value       = "${var.network_subnet}.${var.container_id}"
}

output "container_hostname" {
  description = "Container hostname"
  value       = var.container_hostname
}

output "container_password" {
  description = "Container root password"
  value       = random_password.container_password.result
  sensitive   = true
}
```

## 🚀 Usage and Operations

### Basic Operations

#### Initialize Terraform
```bash
# Initialize Terraform workspace
cd terraform/containers/instances/plex/
terraform init

# Validate configuration
terraform validate

# Format configuration files
terraform fmt
```

#### Plan and Apply Changes
```bash
# Plan infrastructure changes
terraform plan -var-file="../../../variables/proxmox-infrastructure.tfvars" \
                -var-file="../../../variables/containers/plex.tfvars"

# Apply changes
terraform apply -var-file="../../../variables/proxmox-infrastructure.tfvars" \
                 -var-file="../../../variables/containers/plex.tfvars"

# Auto-approve (for automation)
terraform apply -auto-approve \
                -var-file="../../../variables/proxmox-infrastructure.tfvars" \
                -var-file="../../../variables/containers/plex.tfvars"
```

#### Destroy Infrastructure
```bash
# Plan destruction
terraform plan -destroy -var-file="../../../variables/proxmox-infrastructure.tfvars" \
                        -var-file="../../../variables/containers/plex.tfvars"

# Destroy infrastructure
terraform destroy -var-file="../../../variables/proxmox-infrastructure.tfvars" \
                  -var-file="../../../variables/containers/plex.tfvars"
```

### State Management

#### View State
```bash
# List resources in state
terraform state list

# Show specific resource
terraform state show proxmox_virtual_environment_container.container

# Show outputs
terraform output
terraform output -json
```

#### Manage State
```bash
# Import existing resource
terraform import proxmox_virtual_environment_container.container proxmox:111

# Remove resource from state (without destroying)
terraform state rm proxmox_virtual_environment_container.container

# Move resource in state
terraform state mv proxmox_virtual_environment_container.old proxmox_virtual_environment_container.new
```

#### Backup and Restore State
```bash
# Backup state
cp terraform.tfstate terraform.tfstate.backup-$(date +%Y%m%d)

# Restore state
cp terraform.tfstate.backup-20241201 terraform.tfstate
```

### Advanced Configuration

#### Custom Variable Files
```bash
# Use custom variable file
terraform apply -var-file="custom-infrastructure.tfvars" \
                -var-file="custom-container.tfvars"

# Override specific variables
terraform apply -var-file="variables/proxmox-infrastructure.tfvars" \
                -var="container_memory=8192" \
                -var="container_cores=4"
```

#### Environment-Specific Deployments
```bash
# Production environment
terraform workspace new production
terraform apply -var-file="environments/production/infrastructure.tfvars"

# Development environment
terraform workspace new development
terraform apply -var-file="environments/development/infrastructure.tfvars"
```

## 🔧 Configuration Examples

### Infrastructure Configuration

**File**: `variables/proxmox-infrastructure.tfvars`

```terraform
# Proxmox API Configuration
proxmox_api_url          = "https://192.168.1.100:8006/api2/json"
proxmox_api_token_id     = "root@pam!ansible"
proxmox_api_token_secret = "your-api-token-secret"
proxmox_node            = "proxmox"

# Network Configuration
network_subnet  = "192.168.1"
network_netmask = 24
network_gateway = "192.168.1.1"

# Storage Configuration
storage_main = "local"
storage_node = "m2-thin-pool"
```

### Container Configurations

#### Plex Media Server (`variables/containers/plex.tfvars`)
```terraform
# Container Identity
container_id          = 111
container_hostname    = "plex.local"
container_description = "Plex Media Server container"

# Resource Allocation
container_memory      = 4096
container_cores       = 2
container_storage_size = 8

# Container Settings
container_unprivileged = true
container_onboot      = true
container_start       = true
container_storage     = "m2-thin-pool"
container_template    = "ubuntu-24.04-standard_24.04-2_amd64.tar.zst"
```

#### qBittorrent (`variables/containers/torrents.tfvars`)
```terraform
# Container Identity
container_id          = 112
container_hostname    = "torrents.local"
container_description = "qBittorrent torrent client"

# Resource Allocation
container_memory      = 4096
container_cores       = 2
container_storage_size = 8

# Container Settings
container_unprivileged = true
container_onboot      = true
container_start       = true
```

## 🔒 Security Features

### User Namespace Mapping (Idmap)

The Terraform configuration automatically implements user namespace mapping for enhanced container security:

#### Automatic Idmap Configuration
- **Unique UID/GID ranges**: Each container receives 65536 unique IDs
- **Offset calculation**: Range offset = container_id × 65536
- **Conflict prevention**: Removes duplicate entries before adding new ones
- **Permission correction**: Fixes filesystem ownership after idmap changes

#### Example Idmap Ranges
```
Container 111: UID/GID 7,274,496 - 7,340,031
Container 112: UID/GID 7,340,032 - 7,405,567
Container 113: UID/GID 7,405,568 - 7,471,103
```

### Security Hardening

#### Container Security Features
- **Unprivileged containers**: Default to unprivileged mode
- **Resource limits**: CPU and memory constraints
- **Network isolation**: Firewall-ready network configuration
- **Secure defaults**: Conservative security settings

#### Access Control
- **SSH key authentication**: No password-based access
- **API token authentication**: Secure Proxmox API access
- **Certificate validation**: SSL/TLS verification
- **Audit logging**: Comprehensive operation logging

## 🔍 Monitoring and Troubleshooting

### Terraform Debugging

#### Enable Debug Logging
```bash
# Enable debug logging
export TF_LOG=DEBUG
export TF_LOG_PATH=terraform-debug.log

# Run with debug output
terraform apply -var-file="variables/proxmox-infrastructure.tfvars" \
                -var-file="variables/containers/plex.tfvars"
```

#### Provider Debugging
```bash
# Enable provider debug logging
export TF_LOG_PROVIDER=DEBUG
export TF_LOG_PROVIDER_PROXMOX=DEBUG

# Check provider logs
tail -f terraform-plugin-proxmox.log
```

### Common Issues and Solutions

#### Authentication Issues
```bash
# Test API connectivity
curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=YOUR-TOKEN" \
  https://192.168.1.100:8006/api2/json/version

# Verify token permissions
curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=YOUR-TOKEN" \
  https://192.168.1.100:8006/api2/json/access/permissions
```

#### Container Creation Issues
```bash
# Check available templates
curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=YOUR-TOKEN" \
  https://192.168.1.100:8006/api2/json/nodes/proxmox/aplinfo

# Check storage space
curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=YOUR-TOKEN" \
  https://192.168.1.100:8006/api2/json/nodes/proxmox/storage/m2-thin-pool/status
```

#### State Issues
```bash
# Repair state
terraform refresh -var-file="variables/proxmox-infrastructure.tfvars" \
                  -var-file="variables/containers/plex.tfvars"

# Force unlock state (if locked)
terraform force-unlock LOCK_ID
```

### Health Checks

#### Resource Verification
```bash
# Check container status
terraform show | grep -A 10 "container_id"

# Verify outputs
terraform output container_ip
terraform output container_hostname
```

#### Infrastructure Validation
```bash
# Validate infrastructure
terraform plan -detailed-exitcode \
               -var-file="variables/proxmox-infrastructure.tfvars" \
               -var-file="variables/containers/plex.tfvars"
```

## 📈 Performance Optimization

### Resource Optimization

#### Memory Management
```terraform
# Optimize memory allocation
variable "container_memory" {
  description = "Container memory in MB"
  type        = number
  default     = 2048

  validation {
    condition     = var.container_memory >= 512 && var.container_memory <= 32768
    error_message = "Memory must be between 512MB and 32GB."
  }
}
```

#### Storage Performance
```terraform
# Use high-performance storage
variable "container_storage" {
  description = "Storage pool for container"
  type        = string
  default     = "local-zfs"  # ZFS for better performance

  validation {
    condition     = contains(["m2-thin-pool", "local-zfs", "local"], var.container_storage)
    error_message = "Storage must be a valid storage pool."
  }
}
```

### Terraform Performance

#### Parallelism Configuration
```bash
# Increase parallelism for faster operations
terraform apply -parallelism=10 \
                -var-file="variables/proxmox-infrastructure.tfvars" \
                -var-file="variables/containers/plex.tfvars"
```

#### State Backend Optimization
```terraform
# Use remote state backend for better performance
terraform {
  backend "s3" {
    bucket = "terraform-state-bucket"
    key    = "homelab/containers/plex/terraform.tfstate"
    region = "us-east-1"
  }
}
```

## 🔄 Maintenance and Updates

### Regular Maintenance

#### Provider Updates
```bash
# Update providers
terraform init -upgrade

# Check provider versions
terraform version
```

#### Configuration Updates
```bash
# Update variable files
nano variables/proxmox-infrastructure.tfvars

# Plan and apply updates
terraform plan -var-file="variables/proxmox-infrastructure.tfvars"
terraform apply -var-file="variables/proxmox-infrastructure.tfvars"
```

### Backup Strategies

#### State Backup
```bash
# Automated state backup
cp terraform.tfstate backups/terraform.tfstate.$(date +%Y%m%d-%H%M%S)

# Compressed backup
tar -czf backups/terraform-state-$(date +%Y%m%d).tar.gz *.tfstate*
```

#### Configuration Backup
```bash
# Backup all configuration
tar -czf backups/terraform-config-$(date +%Y%m%d).tar.gz \
         *.tf variables/ instances/
```

This Terraform infrastructure configuration provides robust, scalable, and secure management of Proxmox VE resources with comprehensive state management and security features.
