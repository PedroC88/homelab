# Container Deployment and Configuration

This directory contains Ansible playbooks for deploying and configuring Proxmox LXC containers using Terraform as the infrastructure provisioning engine.

## 🎯 Overview

The container deployment system combines Ansible's configuration management capabilities with Terraform's infrastructure provisioning to create a robust, maintainable container deployment process.

### Architecture Flow

```
Ansible Variables → Jinja2 Templates → Terraform Config → Proxmox API → LXC Container → SSH Setup → Service Configuration
```

## ✨ Recent Improvements

### Deployment Enhancements
- **SSH automation**: Automated SSH server setup and key deployment
- **User management**: Proper user creation with sudo privileges
- **Service isolation**: Services run as non-root users where possible
- **Error handling**: Robust timeout and retry mechanisms

### Security Improvements
- **Idmap integration**: Seamless integration with Terraform's user namespace mapping
- **Permission management**: Automated file and directory permission setup
- **SSH key distribution**: Automated deployment to multiple users

## 📁 File Structure

```
containers/
├── install-container.yml         # Main container deployment playbook
├── configure-container-ssh.yml   # SSH server setup and key deployment
├── plex-setup.yml               # Plex-specific configuration playbook
├── torrents-setup.yml           # qBittorrent-nox setup and configuration
├── openvpn-setup.yml            # OpenVPN client and gateway configuration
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
6. **SSH Configuration**: Calls SSH setup playbook for remote access
7. **Service Setup**: Calls application-specific setup playbooks

### SSH Configuration Playbook
**File**: `configure-container-ssh.yml`

Automated SSH setup that runs after container creation:

1. **SSH Server Installation**: Installs and configures OpenSSH server
2. **User Management**: Creates users with proper groups and sudo privileges
3. **SSH Key Deployment**: Copies SSH keys to authorized_keys for multiple users
4. **Service Management**: Ensures SSH service is running and enabled
5. **Permission Setup**: Sets correct file and directory permissions

### Application Setup Playbooks

#### Plex Setup (`plex-setup.yml`)
1. **System Updates**: Updates container OS and installs dependencies
2. **Service Installation**: Installs Plex Media Server
3. **Configuration**: Configures service settings and permissions
4. **Service Management**: Handles service startup and auto-start

#### Torrents Setup (`torrents-setup.yml`)
1. **System Updates**: Updates packages and installs dependencies
2. **qBittorrent Installation**: Installs qBittorrent-nox
3. **User Configuration**: Sets up dedicated user for service
4. **Service Configuration**: Configures systemd service and auto-start
5. **License Acceptance**: Automated license acceptance with timeout handling

#### OpenVPN Setup (`openvpn-setup.yml`)
1. **Container Preparation**: Configures TUN device access and permissions
2. **System Updates**: Updates packages and installs OpenVPN and dependencies
3. **VPN Configuration**: Installs ProtonVPN configuration and credentials
4. **Gateway Setup**: Configures VPN gateway routing with iptables rules
5. **Service Management**: Configures OpenVPN and gateway services with proper dependencies
6. **Network Validation**: Verifies VPN connection and IP address assignment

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

### qBittorrent Torrents
- **Type**: `torrents`
- **Description**: Torrent client with web interface
- **Default Port**: 8080
- **Setup Playbook**: `torrents-setup.yml`
- **Features**:
  - qBittorrent-nox installation
  - Dedicated user creation
  - Service configuration
  - License acceptance automation

### OpenVPN Client
- **Type**: `openvpn`
- **Description**: VPN client with gateway routing
- **Setup Playbook**: `openvpn-setup.yml`
- **Special Requirements**: Requires TUN device access
- **Features**:
  - ProtonVPN client configuration
  - TUN device setup
  - Gateway routing with iptables
  - DNS resolution management
  - Service dependency management
  - Automatic VPN connection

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

4. **SSH Connection Failures**:
   ```bash
   # Test SSH access
   ssh -i ../../tmp/ssh_keys/container_ssh root@192.168.4.{container_id}

   # Check SSH service in container
   pct exec {container_id} -- systemctl status ssh
   ```

5. **Permission Issues After Idmap**:
   ```bash
   # Check container ownership (run on Proxmox host)
   ls -la /var/lib/lxc/{container_id}/rootfs/

   # Fix if needed
   chown -R {container_id}00000:{container_id}00000 /var/lib/lxc/{container_id}/rootfs/
   ```

6. **Service Installation Failures**:
   ```bash
   # Check container logs
   pct exec {container_id} -- journalctl -xe

   # Test package installation manually
   pct exec {container_id} -- apt update
   pct exec {container_id} -- apt install -y openssh-server
   ```

7. **User Creation Issues**:
   ```bash
   # Check if user exists
   pct exec {container_id} -- id pedro

   # Check sudo privileges
   pct exec {container_id} -- sudo -l -U pedro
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

### Container-Specific Debugging

#### SSH Issues
```bash
# Check SSH key permissions
ls -la ../../tmp/ssh_keys/

# Test direct container access
pct enter {container_id}

# Check SSH configuration
pct exec {container_id} -- cat /etc/ssh/sshd_config | grep -E "(PermitRootLogin|PubkeyAuthentication)"
```

#### Service Issues
```bash
# Check service status
pct exec {container_id} -- systemctl status {service_name}

# View service logs
pct exec {container_id} -- journalctl -u {service_name} -f

# Test service manually
pct exec {container_id} -- /usr/bin/qbittorrent-nox --daemon --no-browser
```

#### OpenVPN Issues
```bash
# Check TUN device access
pct exec {container_id} -- ls -la /dev/net/tun

# Check OpenVPN service status
pct exec {container_id} -- systemctl status openvpn@protonvpn

# Check VPN gateway service
pct exec {container_id} -- systemctl status openvpn-gateway

# Test VPN connection
pct exec {container_id} -- curl ipinfo.io

# Check routing table
pct exec {container_id} -- ip route show

# Check iptables rules
pct exec {container_id} -- iptables -L -n -v
pct exec {container_id} -- iptables -t nat -L -n -v

# Verify TUN interface
pct exec {container_id} -- ip addr show tun0

# Check VPN logs
pct exec {container_id} -- journalctl -u openvpn@protonvpn -f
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
