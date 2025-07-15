# Container Deployment with Terraform

This directory contains Ansible playbooks for deploying and configuring Proxmox LXC containers using Terraform as the infrastructure provisioning engine.

## 🎯 Overview

The container deployment system combines Ansible's configuration management capabilities with Terraform's infrastructure provisioning to create a robust, maintainable container deployment process.

### Architecture Flow

```
Ansible Variables → Jinja2 Templates → Terraform Config → Proxmox API → LXC Container
```

## 📁 File Structure

```
containers/
├── install-container.yml         # Main container deployment playbook
├── plex-setup.yml               # Plex-specific configuration playbook
└── README.md                    # This documentation
```

## 🚀 Deployment Process

### Main Deployment Playbook
**File**: `install-container.yml`

This playbook orchestrates the complete container deployment:

1. **Template Generation**: Creates Terraform configuration files from Ansible variables
2. **Terraform Initialization**: Initializes Terraform workspace
3. **Configuration Validation**: Validates Terraform syntax and dependencies
4. **Plan Creation**: Generates deployment plan for review
5. **Infrastructure Deployment**: Applies Terraform configuration to create container

### Application Setup Playbook
**File**: `plex-setup.yml`

Application-specific setup that runs after container creation:

1. **System Updates**: Updates container OS and installs dependencies
2. **Service Installation**: Installs Plex Media Server
3. **Configuration**: Configures service settings
4. **Service Management**: Handles service startup and reboot

## 🔧 Configuration

### Infrastructure Configuration
Generated from: `../../variables/proxmox-infrastructure.yml`

Creates: `../../../terraform/variables/proxmox-infrastructure.tfvars`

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

### Container Configuration
Generated from: `../../variables/containers/{container_type}-variables.yml`

Creates: `../../../terraform/variables/containers/{container_type}.tfvars`

```terraform
# Container Identity
container_id          = 100
container_hostname    = "plex.local"
container_description = "Plex Media Server container"
container_template    = "ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst"

# Resource Allocation
container_memory = 4096
container_cores  = 2

# Container Options
container_unprivileged = true
container_onboot      = true
container_start       = true
container_storage     = "local-lvm"
container_storage_size = "8"
```

## 🛠️ Usage

### Deploy Container via Main Script
```bash
cd ../../../
./configure-proxmox.sh
```

### Deploy Container Manually
```bash
# Deploy infrastructure and container
ansible-playbook -i ../../inventories/inventory-root.ini \
  -e "@../../variables/source-code-variables.yml" \
  -e "@../../variables/proxmox-infrastructure.yml" \
  -e "@../../variables/containers/plex-variables.yml" \
  install-container.yml

# Configure application (optional)
ansible-playbook -i ../../inventories/inventory-root.ini \
  -e "@../../variables/source-code-variables.yml" \
  -e "@../../variables/proxmox-infrastructure.yml" \
  -e "@../../variables/containers/plex-variables.yml" \
  plex-setup.yml
```

### Deploy with Custom Variables
```bash
ansible-playbook -i ../../inventories/inventory-root.ini \
  -e "@../../variables/proxmox-infrastructure.yml" \
  -e "container_type=plex" \
  -e "container_id=101" \
  -e "container_hostname=plex2.local" \
  install-container.yml
```

## 🔄 Template System

### Infrastructure Template
**File**: `../../variables/templates/proxmox-infrastructure.tfvars.j2`

Generates Terraform infrastructure configuration with:
- Proxmox API endpoints and authentication
- Network configuration parameters
- Node and storage settings

### Container Template
**File**: `../../variables/templates/container-config.tfvars.j2`

Generates container-specific Terraform configuration with:
- Container identity and metadata
- Resource allocation (CPU, memory, storage)
- Network and security settings
- Template and startup options

## 🎭 Supported Container Types

### Plex Media Server
- **Type**: `plex`
- **Description**: Media streaming server
- **Default Port**: 32400
- **Setup Playbook**: `plex-setup.yml`
- **Features**:
  - Automatic Plex installation
  - GPG key management
  - Repository configuration
  - Service management

### Adding New Container Types

1. **Create Variables File**:
   ```bash
   cp ../../variables/containers/plex-variables.yml ../../variables/containers/newapp-variables.yml
   ```

2. **Create Setup Playbook**:
   ```bash
   cp plex-setup.yml newapp-setup.yml
   ```

3. **Update Main Script**:
   Add the new container type to `../../../configure-proxmox.sh`

## 🔍 Terraform Integration

### Generated Files
- `../../../terraform/variables/proxmox-infrastructure.tfvars`
- `../../../terraform/variables/containers/{container_type}.tfvars`

### Terraform Commands Executed
```bash
# Initialize Terraform
terraform init

# Validate configuration
terraform validate

# Create plan
terraform plan \
  -var-file="variables/proxmox-infrastructure.tfvars" \
  -var-file="variables/containers/{container_type}.tfvars" \
  -out=tfplan

# Apply configuration
terraform apply \
  -var-file="variables/proxmox-infrastructure.tfvars" \
  -var-file="variables/containers/{container_type}.tfvars" \
  -auto-approve
```

## 🔐 Security Considerations

### Container Security
- **Unprivileged Containers**: Runs containers in unprivileged mode by default
- **Network Isolation**: Containers isolated on virtual network bridge
- **Resource Limits**: CPU and memory limits enforced
- **Template Security**: Uses official Proxmox templates

### API Security
- **Token Authentication**: Uses Proxmox API tokens instead of passwords
- **Encrypted Communication**: All API calls use HTTPS
- **Limited Privileges**: API tokens have minimal required permissions

## 🐛 Troubleshooting

### Common Issues

1. **Container ID Conflicts**:
   ```bash
   # Check existing containers
   pct list
   # Use different container_id in variables
   ```

2. **Template Download Failures**:
   ```bash
   # Check available templates
   pveam available
   # Verify template name in variables
   ```

3. **Network Configuration Issues**:
   ```bash
   # Check network bridge
   ip addr show vmbr0
   # Verify network settings in variables
   ```

4. **Terraform State Issues**:
   ```bash
   # Check Terraform state
   cd ../../../terraform
   terraform state list
   ```

### Debug Mode

Enable verbose Ansible output:
```bash
ansible-playbook -vvv [playbook-options]
```

Check generated Terraform files:
```bash
cat ../../../terraform/variables/proxmox-infrastructure.tfvars
cat ../../../terraform/variables/containers/plex.tfvars
```

View Terraform plan:
```bash
cd ../../../terraform
terraform plan -var-file="variables/proxmox-infrastructure.tfvars" -var-file="variables/containers/plex.tfvars"
```

## 📊 Container Management

### Container Status
```bash
# List all containers
pct list

# Check specific container
pct status {container_id}

# View container configuration
pct config {container_id}
```

### Container Operations
```bash
# Start container
pct start {container_id}

# Stop container
pct stop {container_id}

# Restart container
pct restart {container_id}

# Execute commands in container
pct exec {container_id} -- command
```

### Container Monitoring
```bash
# View container logs
pct exec {container_id} -- journalctl -f

# Monitor resource usage
pct exec {container_id} -- top

# Check network connectivity
pct exec {container_id} -- ping google.com
```

## 🔗 Related Documentation

- [Ansible Configuration](../../README.md)
- [Terraform Infrastructure](../../../terraform/README.md)
- [Main Project Documentation](../../../../README.md)
