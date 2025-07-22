# Terraform Infrastructure Configuration

This directory contains Terraform configuration files for managing Proxmox VE infrastructure, specifically LXC containers and related resources.

## 🎯 Purpose

The Terraform configuration provides:
- **Infrastructure as Code (IaC)** for Proxmox LXC containers
- **Declarative resource management** with proper dependency tracking
- **State tracking and dependency management** for reproducible deployments
- **Container lifecycle management** with idmap configuration and permission fixes
- **Template management** with automatic OS template downloads

## ✨ Recent Improvements

### Container Management
- **Idmap configuration**: Automatic user namespace mapping for unprivileged containers
- **Permission correction**: Filesystem ownership fixes after idmap changes
- **Start sequence control**: Containers created stopped, configured, then optionally started
- **Conflict prevention**: Duplicate idmap entry cleanup and validation

### Resource Management
- **Template downloads**: Automatic Ubuntu template retrieval if missing
- **Dependency management**: Proper resource ordering and dependencies
- **State management**: Improved state tracking and cleanup

## 📁 Directory Structure

```
terraform/
├── main.tf                           # Provider configuration and setup
├── variables.tf                      # Variable definitions
├── containers.tf                     # Container resource definitions
├── vms.tf                           # Virtual machine definitions (if used)
├── terraform.tfstate                # Terraform state file (managed)
├── terraform.tfstate.backup         # State backup file (managed)
├── tfplan                           # Terraform plan file (generated)
└── variables/                       # Variable value files
    ├── proxmox-infrastructure.tfvars # Infrastructure settings (generated)
    └── containers/                  # Container-specific configurations
        └── plex.tfvars              # Plex container settings (generated)
```

## 🔧 Configuration Files

### Provider Configuration
**File**: `main.tf`

Contains Terraform and provider configuration:
```terraform
terraform {
  required_version = ">= 1.0"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.79.0"
    }
  }
}

provider "proxmox" {
  endpoint = var.proxmox_api_url
  api_token = "${var.proxmox_api_token_id}=${var.proxmox_api_token_secret}"
  insecure = true
}
```

### Variable Definitions
**File**: `variables.tf`

Defines all input variables:
```terraform
variable "proxmox_api_url" {
  description = "Proxmox API URL"
  type        = string
}

variable "proxmox_api_token_id" {
  description = "Proxmox API Token ID"
  type        = string
}

variable "proxmox_api_token_secret" {
  description = "Proxmox API Token Secret"
  type        = string
  sensitive   = true
}

variable "container_id" {
  description = "Container ID (also used as last octet of IP)"
  type        = number
}

variable "container_hostname" {
  description = "Container hostname"
  type        = string
}

# ... additional variables
```

### Container Resources
**File**: `containers.tf`

Defines LXC container resources with proper lifecycle management:

```terraform
# Download the OS template if it doesn't exist
resource "proxmox_virtual_environment_download_file" "container_template" {
  content_type = "vztmpl"
  datastore_id = "local"
  node_name    = var.proxmox_node
  url          = "http://download.proxmox.com/images/system/${var.container_template}"
  file_name    = var.container_template
  overwrite    = false
}

resource "proxmox_virtual_environment_container" "container" {
  depends_on = [proxmox_virtual_environment_download_file.container_template]

  node_name = var.proxmox_node
  vm_id = var.container_id
  description = var.container_description

  cpu {
    architecture = "amd64"
    cores        = var.container_cores
  }

  memory {
    dedicated = var.container_memory
  }

  disk {
    datastore_id = var.container_storage
    size         = var.container_storage_size
  }

  network_interface {
    name   = "eth0"
    bridge = "vmbr0"
    enabled = true
    firewall = true
  }

  operating_system {
    template_file_id = proxmox_virtual_environment_download_file.container_template.id
    type = "ubuntu"
  }

  initialization {
    hostname = var.container_hostname
    ip_config {
      ipv4 {
        address = "${var.network_subnet}.${var.container_id}/${var.network_netmask}"
        gateway = var.network_gateway
      }
    }
  }

  features {
    nesting = true
  }

  start_on_boot = var.container_onboot
  started = false  # Always create stopped for idmap configuration
  unprivileged = var.container_unprivileged
}

# Configure user namespace mapping (idmap) for security
resource "null_resource" "set_idmap" {
  depends_on = [proxmox_virtual_environment_container.container]

  provisioner "local-exec" {
    command = <<EOT
      # Ensure container is stopped
      pct stop ${var.container_id} || true

      # Remove any existing idmap entries and add new ones
      sed -i '/^lxc\.idmap/d' /etc/pve/lxc/${var.container_id}.conf
      echo "lxc.idmap = u 0 ${var.container_id}00000 65536" >> /etc/pve/lxc/${var.container_id}.conf
      echo "lxc.idmap = g 0 ${var.container_id}00000 65536" >> /etc/pve/lxc/${var.container_id}.conf

      # Fix filesystem ownership to match new idmap
      chown -R ${var.container_id}00000:${var.container_id}00000 /var/lib/lxc/${var.container_id}/rootfs/ || true
    EOT
  }

  triggers = {
    container_id = var.container_id
  }
}

# Start container if configured to do so
resource "null_resource" "start_container" {
  depends_on = [null_resource.set_idmap]

  count = var.container_start ? 1 : 0

  provisioner "local-exec" {
    command = "pct start ${var.container_id}"
  }

  triggers = {
    container_id = var.container_id
    should_start = var.container_start
  }
}
```

### Key Features

#### Idmap Configuration
- **User namespace mapping**: Each container gets a unique 65536 UID/GID range
- **Security isolation**: Prevents container breakout and privilege escalation
- **Automatic cleanup**: Removes duplicate idmap entries before adding new ones
- **Permission correction**: Fixes filesystem ownership after idmap changes

#### Deployment Sequence
1. **Template Download**: Ensures Ubuntu template is available
2. **Container Creation**: Creates container in stopped state
3. **Idmap Configuration**: Sets up user namespace mapping
4. **Permission Fixing**: Corrects filesystem ownership
5. **Optional Start**: Starts container only if configured
    ip_config {
      ipv4 {
        address = "${var.network_subnet}.${var.container_id}/${var.network_netmask}"
        gateway = var.network_gateway
      }
    }
  }

  features {
    nesting = true
  }

  start_on_boot = var.container_onboot
  started = var.container_start
  unprivileged = var.container_unprivileged
}
```

## 🚀 Usage

### Initialization
```bash
# Initialize Terraform workspace
terraform init

# Validate configuration
terraform validate
```

### Planning and Deployment
```bash
# Create execution plan
terraform plan \
  -var-file="variables/proxmox-infrastructure.tfvars" \
  -var-file="variables/containers/plex.tfvars" \
  -out=tfplan

# Apply configuration
terraform apply \
  -var-file="variables/proxmox-infrastructure.tfvars" \
  -var-file="variables/containers/plex.tfvars" \
  -auto-approve

# Or apply from saved plan
terraform apply tfplan
```

### State Management
```bash
# List resources in state
terraform state list

# Show resource details
terraform state show proxmox_virtual_environment_container.container

# Refresh state
terraform refresh \
  -var-file="variables/proxmox-infrastructure.tfvars" \
  -var-file="variables/containers/plex.tfvars"
```

### Cleanup
```bash
# Destroy all resources
terraform destroy \
  -var-file="variables/proxmox-infrastructure.tfvars" \
  -var-file="variables/containers/plex.tfvars" \
  -auto-approve
```

## 📊 Variable Files

### Infrastructure Variables
**File**: `variables/proxmox-infrastructure.tfvars` (Generated by Ansible)

Contains infrastructure-wide settings:
```terraform
# Proxmox API Configuration
proxmox_api_url = "https://192.168.4.99:8006/api2/json"
proxmox_api_token_id = "root@pam!ansible"
proxmox_api_token_secret = "your-token-secret"
proxmox_node = "proxmox"

# Network Configuration
network_subnet = "192.168.4"
network_netmask = "24"
network_gateway = "192.168.4.1"
```

### Container Variables
**File**: `variables/containers/plex.tfvars` (Generated by Ansible)

Contains container-specific settings:
```terraform
# Container Identity
container_id          = 100
container_hostname    = "plex.local"
container_description = "Plex Media Server container"
container_template    = "ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst"

# Resource Allocation
container_memory = 4096
container_cores  = 2

# Container Configuration
container_unprivileged = true
container_onboot      = true
container_start       = true
container_storage     = "local-lvm"
container_storage_size = "8"
```

## 🔐 Security Features

### API Authentication
- Uses Proxmox API tokens for authentication
- Tokens are marked as sensitive variables
- No hardcoded credentials in configuration

### Container Security
- Unprivileged containers by default
- Network isolation via bridge configuration
- Resource limits enforced
- Firewall enabled on network interfaces

### State File Security
- Contains sensitive information (API tokens)
- Should be stored securely (consider remote state)
- Never commit to version control

## 🛠️ Provider Configuration

### Proxmox Provider
- **Source**: `bpg/proxmox`
- **Version**: `0.79.0`
- **Features**:
  - LXC container management
  - Template download and management
  - Network configuration
  - Resource allocation

### Provider Options
```terraform
provider "proxmox" {
  endpoint = var.proxmox_api_url
  api_token = "${var.proxmox_api_token_id}=${var.proxmox_api_token_secret}"
  insecure = true  # Accept self-signed certificates
}
```

## 🔄 Resource Dependencies

### Template Download
1. Downloads container template from Proxmox repository
2. Stores in local datastore
3. Used by container resource

### Container Creation
1. Depends on template download
2. Creates LXC container with specified configuration
3. Configures network and storage
4. Starts container if requested

## 🐛 Troubleshooting

### Common Issues

1. **Provider Authentication Failed**:
   ```bash
   # Check API token validity
   curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=your-token-secret" \
     https://192.168.4.99:8006/api2/json/version
   ```

2. **Container ID Conflicts**:
   ```bash
   # Check existing containers
   terraform state list
   # Use different container_id
   ```

3. **Template Download Failures**:
   ```bash
   # Check available templates
   terraform apply -target=proxmox_virtual_environment_download_file.container_template
   ```

4. **Network Configuration Issues**:
   ```bash
   # Verify network bridge exists
   terraform plan -var-file="variables/proxmox-infrastructure.tfvars"
   ```

### Debug Mode
```bash
# Enable debug logging
export TF_LOG=DEBUG
terraform plan -var-file="variables/proxmox-infrastructure.tfvars"
```

### State Recovery
```bash
# Import existing container into state
terraform import proxmox_virtual_environment_container.container proxmox:100

# Remove resource from state without destroying
terraform state rm proxmox_virtual_environment_container.container
```

## 📈 Advanced Configuration

### Multiple Containers
Deploy multiple containers by creating separate .tfvars files:
```bash
# Deploy multiple containers
terraform plan \
  -var-file="variables/proxmox-infrastructure.tfvars" \
  -var-file="variables/containers/plex.tfvars"

terraform plan \
  -var-file="variables/proxmox-infrastructure.tfvars" \
  -var-file="variables/containers/nextcloud.tfvars"
```

### Remote State
Configure remote state storage:
```terraform
terraform {
  backend "s3" {
    bucket = "my-terraform-state"
    key    = "proxmox/terraform.tfstate"
    region = "us-east-1"
  }
}
```

### Resource Targeting
Target specific resources:
```bash
# Only create template
terraform apply -target=proxmox_virtual_environment_download_file.container_template

# Only create container
terraform apply -target=proxmox_virtual_environment_container.container
```

## 🔗 Related Documentation

- [Ansible Configuration](../ansible/README.md)
- [Container Deployment](../ansible/playbooks/containers/README.md)
- [Main Project Documentation](../../README.md)
- [Proxmox Provider Documentation](https://registry.terraform.io/providers/bpg/proxmox/latest/docs)
