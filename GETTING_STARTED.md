# Getting Started Guide

This guide will help you get up and running with the HomeLab Proxmox infrastructure management system.

## 🎯 Prerequisites

### Hardware Requirements
- **Proxmox VE Server**: Physical or virtual machine running Proxmox VE
- **Control Workstation**: Linux machine with network access to Proxmox
- **Network**: Both machines on the same network or with routing configured

### Software Requirements
- **Proxmox VE**: Version 7.0 or later
- **Linux Workstation**: Ubuntu 20.04+, Debian 11+, or similar
- **Bash Shell**: Version 4.0 or later
- **Sudo Access**: Required for package installation

### Network Requirements
- **Proxmox API Access**: Port 8006 (HTTPS)
- **SSH Access**: Port 22 (SSH)
- **Container Network**: Available IP range for containers

## 📋 Pre-Installation Checklist

### 1. Proxmox VE Setup
- [ ] Proxmox VE installed and accessible via web UI
- [ ] Root password set and known
- [ ] Network bridge (vmbr0) configured
- [ ] Storage configured (local-lvm recommended)
- [ ] Internet connectivity for template downloads

### 2. Network Configuration
- [ ] Note your network subnet (e.g., 192.168.4.0/24)
- [ ] Identify available IP addresses for containers
- [ ] Confirm gateway IP address
- [ ] Ensure DNS resolution is working

### 3. API Token Setup
- [ ] Create API token in Proxmox web UI
- [ ] Grant appropriate permissions
- [ ] Note token ID and secret

## 🚀 Installation Steps

### Step 1: Create Proxmox API Token

1. **Log into Proxmox Web UI**:
   ```
   https://your-proxmox-ip:8006
   ```

2. **Navigate to API Tokens**:
   - Go to `Datacenter` → `Permissions` → `API Tokens`
   - Click `Add` button

3. **Create Token**:
   ```
   Token ID: ansible
   User: root@pam
   Privilege Separation: Unchecked
   ```

4. **Note the Token**:
   - Copy the token ID: `root@pam!ansible`
   - Copy the secret: `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`

### Step 2: Clone the Repository

```bash
# Clone the repository
git clone <repository-url> HomeLab
cd HomeLab
```

### Step 3: Configure Infrastructure Settings

Edit the main configuration file:

```bash
nano proxmox/ansible/variables/proxmox-infrastructure.yml
```

Update the following values:

```yaml
# Proxmox Server Configuration
proxmox_server_ip: "192.168.4.99"           # Your Proxmox server IP
proxmox_server_port: "8006"                  # Default Proxmox port
proxmox_node: "proxmox"                      # Your Proxmox node name

# Proxmox API Configuration
proxmox_api_token_id: "root@pam!ansible"    # Your token ID
proxmox_api_token_secret: "your-token-secret" # Your token secret

# Network Configuration
proxmox_network_subnet: "192.168.4"         # Your network subnet
proxmox_network_netmask: "24"               # Network mask
proxmox_network_gateway: "192.168.4.1"      # Your gateway IP

# Storage Configuration
proxmox_storage_container_templates: local   # Template storage
proxmox_storage_node: "local-lvm"           # Container storage
```

### Step 4: Configure Container Settings

Edit the container configuration:

```bash
nano proxmox/ansible/variables/containers/plex-variables.yml
```

Update the values:

```yaml
# Plex Container Configuration
container_id: 100                            # Unique container ID
container_hostname: "plex.local"             # Container hostname
container_description: "Plex Media Server"   # Description
container_memory: 4096                       # Memory in MB
container_cores: 2                           # CPU cores
container_storage_size: 8                    # Storage size in GB
```

### Step 5: Run the Installation

Execute the main installation script:

```bash
cd proxmox/
chmod +x configure-proxmox.sh
./configure-proxmox.sh
```

The script will prompt you for:
- System update (recommended: Yes)
- SSL certificate generation (recommended: Yes)
- SSH key generation (recommended: Yes)
- Ansible installation (required: Yes)

## 🔧 Post-Installation Configuration

### Verify Container Deployment

1. **Check container status**:
   ```bash
   # On Proxmox server
   pct list
   pct status 100
   ```

2. **Test container connectivity**:
   ```bash
   # Ping container
   ping 192.168.4.100

   # SSH into container
   ssh root@192.168.4.100
   ```

3. **Verify service installation**:
   ```bash
   # Check Plex service
   pct exec 100 -- systemctl status plexmediaserver
   ```

### Access Services

1. **Plex Media Server**:
   ```
   http://192.168.4.100:32400/web
   ```

2. **Proxmox Web UI**:
   ```
   https://192.168.4.99:8006
   ```

## 🛠️ Customization

### Adding Additional Containers

1. **Create new container configuration**:
   ```bash
   cp proxmox/ansible/variables/containers/plex-variables.yml \
      proxmox/ansible/variables/containers/nextcloud-variables.yml
   ```

2. **Edit the new configuration**:
   ```yaml
   container_id: 101
   container_hostname: "nextcloud.local"
   container_description: "Nextcloud Server"
   ```

3. **Create setup playbook**:
   ```bash
   cp proxmox/ansible/playbooks/containers/plex-setup.yml \
      proxmox/ansible/playbooks/containers/nextcloud-setup.yml
   ```

4. **Update main script**:
   Add deployment commands to `configure-proxmox.sh`

### Modifying Resource Allocation

Edit container variables:

```yaml
# Increase memory and CPU
container_memory: 8192  # 8GB RAM
container_cores: 4      # 4 CPU cores
container_storage_size: 16  # 16GB storage
```

### Changing Network Configuration

Update network settings:

```yaml
# Use different subnet
proxmox_network_subnet: "10.0.1"
proxmox_network_gateway: "10.0.1.1"

# Use different container IP
container_id: 150  # Will get IP 10.0.1.150
```

## 🔍 Troubleshooting

### Common Issues and Solutions

1. **API Token Authentication Failed**:
   ```bash
   # Test token manually
   curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=your-secret" \
     https://192.168.4.99:8006/api2/json/version
   ```

2. **SSH Connection Failed**:
   ```bash
   # Check SSH key permissions
   chmod 600 proxmox/tmp/ssh_keys/proxmox

   # Test SSH connection
   ssh -i proxmox/tmp/ssh_keys/proxmox root@192.168.4.99
   ```

3. **Container Creation Failed**:
   ```bash
   # Check available storage
   pvesm status

   # Check container ID conflicts
   pct list
   ```

4. **Network Connectivity Issues**:
   ```bash
   # Check network bridge
   ip addr show vmbr0

   # Test network connectivity
   ping 192.168.4.99
   ```

### Debug Mode

Enable verbose output for troubleshooting:

```bash
# Export debug variables
export ANSIBLE_VERBOSITY=3
export TF_LOG=DEBUG

# Run with debug output
./configure-proxmox.sh
```

### Log Analysis

Check generated files:

```bash
# View generated Terraform configuration
cat proxmox/terraform/variables/proxmox-infrastructure.tfvars
cat proxmox/terraform/variables/containers/plex.tfvars

# Check Terraform state
cd proxmox/terraform
terraform state list
terraform state show proxmox_virtual_environment_container.container
```

## 📊 Monitoring and Maintenance

### Regular Maintenance Tasks

1. **Update container templates**:
   ```bash
   # Download latest templates
   pveam update
   pveam available
   ```

2. **Monitor resource usage**:
   ```bash
   # Check container resources
   pct exec 100 -- top
   pct exec 100 -- df -h
   ```

3. **Backup configurations**:
   ```bash
   # Backup configuration files
   tar -czf homelab-config-backup.tar.gz proxmox/ansible/variables/
   ```

### Container Management

Common container operations:

```bash
# Start/stop containers
pct start 100
pct stop 100
pct restart 100

# View container logs
pct exec 100 -- journalctl -f

# Update container packages
pct exec 100 -- apt update && apt upgrade -y
```

## 🔐 Security Best Practices

### API Token Security
- Use separate tokens for different purposes
- Regularly rotate API tokens
- Use minimum required privileges

### SSH Key Security
- Use strong SSH keys (RSA 2048+ or Ed25519)
- Regularly rotate SSH keys
- Use SSH agent for key management

### Container Security
- Run containers as unprivileged
- Apply security updates regularly
- Use firewall rules to restrict access

## 🎓 Next Steps

Once you have the basic setup working:

1. **Explore additional services**: Add more containers for different applications
2. **Implement monitoring**: Set up monitoring and alerting
3. **Configure backups**: Implement regular backup strategies
4. **Enhance security**: Add additional security measures
5. **Automate updates**: Set up automated update processes

## 📚 Additional Resources

- [Proxmox VE Documentation](https://pve.proxmox.com/wiki/Main_Page)
- [Ansible Documentation](https://docs.ansible.com/)
- [Terraform Documentation](https://www.terraform.io/docs/)
- [Project Architecture](ARCHITECTURE.md)

## 🤝 Getting Help

If you encounter issues:

1. Check the troubleshooting section above
2. Review the log files for error messages
3. Consult the project documentation
4. Open an issue in the project repository

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.
