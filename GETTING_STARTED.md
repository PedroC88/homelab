# Getting Started Guide

This comprehensive guide will help you get up and running with the HomeLab Proxmox infrastructure management system. Follow these step-by-step instructions to deploy your first containerized services.

## 🎯 Prerequisites

### Hardware Requirements
- **Proxmox VE Server**: Physical or virtual machine running Proxmox VE 7.0 or later
- **Control Workstation**: Linux machine (Ubuntu 20.04+, Debian 11+, or similar) with network access to Proxmox
- **Network**: Both machines on the same network or with proper routing configured
- **Resources**: Minimum 4GB RAM and 50GB storage on Proxmox server

### Software Requirements
- **Proxmox VE**: Version 7.0 or later with web UI accessible
- **Linux Workstation**: Modern Linux distribution with package management
- **Bash Shell**: Version 4.0 or later (standard on most Linux distributions)
- **Sudo Access**: Required for package installation and system configuration
- **Git**: For cloning the repository (install with `sudo apt install git`)

### Network Requirements
- **Proxmox API Access**: Port 8006 (HTTPS) accessible from workstation
- **SSH Access**: Port 22 (SSH) for secure communication
- **Container Network**: Available IP range for container assignment (e.g., 192.168.4.100-199)
- **Internet Access**: Required for downloading templates and packages

## 📋 Pre-Installation Checklist

### 1. Proxmox VE Setup
- [ ] Proxmox VE installed and accessible via web UI
- [ ] Root password set and known
- [ ] Network bridge (vmbr0) configured and functional
- [ ] Storage configured (local-lvm recommended for containers)
- [ ] Internet connectivity working for template downloads
- [ ] Sufficient disk space available (50GB+ recommended)

### 2. Network Configuration
- [ ] Note your network subnet (e.g., 192.168.4.0/24)
- [ ] Identify available IP addresses for containers (e.g., 192.168.4.100-199)
- [ ] Confirm gateway IP address (usually .1 of your subnet)
- [ ] Ensure DNS resolution is working from Proxmox server
- [ ] Verify no IP conflicts with existing devices

### 3. API Token Setup
- [ ] Create API token in Proxmox web UI (see Step 1 below)
- [ ] Grant appropriate permissions to the token
- [ ] Note token ID and secret for configuration
- [ ] Test API connectivity from your workstation

### 4. Workstation Preparation
- [ ] Linux workstation with SSH client installed
- [ ] Sudo privileges available on workstation
- [ ] Git installed for repository cloning
- [ ] Network connectivity to Proxmox server verified

## 🚀 Installation Steps

### Step 1: Create Proxmox API Token

1. **Log into Proxmox Web UI**:
   ```
   https://your-proxmox-ip:8006
   ```

2. **Navigate to API Tokens**:
   - Go to **Datacenter** → **Permissions** → **API Tokens**
   - Click **Add** to create a new token

3. **Configure the Token**:
   ```
   User: root@pam
   Token ID: ansible
   Privilege Separation: Unchecked (for full permissions)
   Comment: HomeLab automation token
   ```

4. **Save the Token Details**:
   - **Token ID**: `root@pam!ansible`
   - **Secret**: Copy the generated UUID (you won't see it again!)
   - Example Secret: `2b2974d3-d279-483c-963c-9ca57e038666`

### Step 2: Clone the Repository

1. **Clone the project**:
   ```bash
   git clone https://github.com/your-username/HomeLab.git
   cd HomeLab
   ```

2. **Make scripts executable**:
   ```bash
   chmod +x proxmox/configure-proxmox.sh
   chmod +x proxmox/convert-config.sh
   chmod +x proxmox/load-helper-functions.sh
   ```

### Step 3: Configure Infrastructure Settings

Edit the main infrastructure configuration file:

```bash
nano proxmox/ansible/variables/proxmox-infrastructure.yml
```

**Required Configuration**:
```yaml
# Proxmox Server Configuration
proxmox_server_ip: "192.168.4.99"          # Replace with your Proxmox IP
proxmox_server_port: "8006"                 # Default Proxmox web port
proxmox_node: "proxmox"                     # Your Proxmox node name

# API Authentication
proxmox_api_token_id: "root@pam!ansible"   # From Step 1
proxmox_api_token_secret: "your-secret-here"  # From Step 1

# Network Configuration
proxmox_network_subnet: "192.168.4"        # Your network subnet (without CIDR)
proxmox_network_netmask: "24"              # Network mask (usually 24 for /24)
proxmox_network_gateway: "192.168.4.1"     # Your network gateway

# Storage Configuration
proxmox_storage_container_templates: local  # Template storage location
proxmox_storage_node: "local-lvm"          # Container storage backend
```

### Step 4: Configure Container Settings

Configure your first container (Plex example):

```bash
nano proxmox/ansible/variables/containers/plex-variables.yml
```

**Basic Container Configuration**:
```yaml
# Container Identity
container_id: 100                           # Unique ID (IP will be 192.168.4.100)
container_type: "plex"                      # Container type
container_hostname: "plex.local"           # Container hostname
container_description: "Plex Media Server" # Description

# Resource Allocation
container_memory: 4096                      # Memory in MB (4GB)
container_cores: 2                          # Number of CPU cores
container_storage_size: 20                  # Storage in GB

# Container Options
container_unprivileged: true                # Security (recommended)
container_onboot: true                      # Auto-start on boot
container_start: true                       # Start after creation
container_storage: "local-lvm"             # Storage backend
container_template: "ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst"
```

### Step 5: Run the Installation

Execute the main deployment script:

```bash
cd proxmox/
./configure-proxmox.sh
```

**Installation Process**:
1. **System Update Prompt**: Choose whether to update your workstation
2. **SSL Certificate Generation**: Automatic certificate creation and installation
3. **SSH Key Generation**: Automatic key creation and deployment
4. **Ansible Installation**: Automatic installation of Ansible and dependencies
5. **Container Deployment**: Terraform-based container provisioning
6. **Service Configuration**: Application-specific setup (Plex installation)

**Expected Output**:
```
HomeLab Proxmox Configuration Script
====================================

Updating system packages...
Generating SSL certificates...
Installing SSH keys...
Installing Ansible...
Deploying containers with Terraform...
Configuring Plex Media Server...

Deployment completed successfully!
```

## 🔧 Post-Installation Configuration

### Verify Container Deployment

1. **Check container status on Proxmox**:
   ```bash
   # SSH into Proxmox server
   ssh root@your-proxmox-ip
   
   # List containers
   pct list
   
   # Check specific container status
   pct status 100
   ```

2. **Test container connectivity**:
   ```bash
   # Ping container from workstation
   ping 192.168.4.100
   
   # SSH into container (if SSH keys were deployed)
   ssh root@192.168.4.100
   ```

3. **Verify service installation**:
   ```bash
   # Check Plex service status
   pct exec 100 -- systemctl status plexmediaserver
   
   # View service logs
   pct exec 100 -- journalctl -u plexmediaserver -f
   ```

### Access Your Services

1. **Plex Media Server**:
   - URL: `http://192.168.4.100:32400/web`
   - Initial setup will require account creation
   - Add your media libraries through the web interface

2. **Proxmox Web UI** (with new SSL certificate):
   - URL: `https://192.168.4.99:8006`
   - Use your Proxmox credentials
   - SSL warnings may appear due to self-signed certificate

3. **SSH Access** (passwordless with generated keys):
   ```bash
   # SSH to Proxmox server
   ssh root@192.168.4.99
   
   # SSH to containers
   ssh root@192.168.4.100
   ```

### Verify Security Configuration

1. **Check unprivileged container status**:
   ```bash
   # On Proxmox server, check container configuration
   cat /etc/pve/lxc/100.conf | grep unprivileged
   
   # Should show: unprivileged: 1
   ```

2. **Verify idmap configuration**:
   ```bash
   # Check user namespace mapping
   cat /etc/pve/lxc/100.conf | grep idmap
   
   # Should show mapping like:
   # lxc.idmap = u 0 100000 65536
   # lxc.idmap = g 0 100000 65536
   ```

3. **Test API token functionality**:
   ```bash
   # Test API call (replace with your details)
   curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=your-secret" \
        https://192.168.4.99:8006/api2/json/version
   ```

## 📊 Monitoring and Maintenance

### Container Status Monitoring
```bash
# List all containers with status
ssh root@your-proxmox-ip "pct list"

# Check specific container resource usage
ssh root@your-proxmox-ip "pct exec 100 -- top"
ssh root@your-proxmox-ip "pct exec 100 -- df -h"

# Monitor container logs in real-time
ssh root@your-proxmox-ip "pct exec 100 -- journalctl -f"
```

### Infrastructure Health Checks
```bash
# Check Proxmox system status
ssh root@your-proxmox-ip "pvesh get /version"

# Monitor storage usage
ssh root@your-proxmox-ip "pvesm status"

# Check network bridge status
ssh root@your-proxmox-ip "ip addr show vmbr0"

# View system resources
ssh root@your-proxmox-ip "htop"
```

### Regular Maintenance Tasks

1. **Update container templates**:
   ```bash
   ssh root@your-proxmox-ip "pveam update"
   ssh root@your-proxmox-ip "pveam available | grep ubuntu"
   ```

2. **Update container packages**:
   ```bash
   # Update all packages in container
   ssh root@your-proxmox-ip "pct exec 100 -- apt update && apt upgrade -y"
   
   # Check for security updates
   ssh root@your-proxmox-ip "pct exec 100 -- unattended-upgrades --dry-run"
   ```

3. **Backup configurations**:
   ```bash
   # Backup HomeLab configuration
   tar -czf homelab-config-backup-$(date +%Y%m%d).tar.gz proxmox/ansible/variables/
   
   # Backup container (on Proxmox server)
   ssh root@your-proxmox-ip "vzdump 100 --mode snapshot --storage local"
   ```

4. **Monitor resource usage**:
   ```bash
   # Check memory usage in container
   ssh root@your-proxmox-ip "pct exec 100 -- free -h"
   
   # Check disk usage
   ssh root@your-proxmox-ip "pct exec 100 -- df -h"
   
   # Monitor CPU usage
   ssh root@your-proxmox-ip "pct exec 100 -- htop"
   ```

### Performance Optimization

#### Container Resource Tuning
```bash
# Increase container memory (example)
ssh root@your-proxmox-ip "pct set 100 -memory 8192"

# Add CPU cores
ssh root@your-proxmox-ip "pct set 100 -cores 4"

# Expand storage
ssh root@your-proxmox-ip "pct resize 100 rootfs +10G"
```

#### Service Optimization
```bash
# Optimize Plex transcoding (example)
ssh root@your-proxmox-ip "pct exec 100 -- nano /var/lib/plexmediaserver/Library/Application\ Support/Plex\ Media\ Server/Preferences.xml"
```

## 🔐 Security Best Practices

### API Token Security
- **Use separate tokens** for different purposes or environments
- **Regularly rotate API tokens** (every 90 days recommended)
- **Use minimum required privileges** for API tokens
- **Monitor API usage** through Proxmox logs

### SSH Key Security
- **Use strong SSH keys** (RSA 2048+ or Ed25519)
- **Regularly rotate SSH keys** (every 6 months recommended)
- **Use SSH agent** for key management on workstation
- **Disable password authentication** where possible

### Container Security
- **Run containers as unprivileged** (default in this setup)
- **Apply security updates regularly** to containers
- **Use firewall rules** to restrict container access
- **Monitor container logs** for suspicious activity
- **Implement resource limits** to prevent resource exhaustion

### Network Security
```bash
# Example: Restrict container network access
ssh root@your-proxmox-ip "iptables -I FORWARD -s 192.168.4.100 -d 192.168.4.1 -j DROP"

# Monitor network connections
ssh root@your-proxmox-ip "pct exec 100 -- netstat -tulpn"
```

## 🎓 Next Steps

Once you have the basic setup working, consider these advanced topics:

### 1. Expand Your Container Fleet
- **Add more services**: Nextcloud, Home Assistant, Jellyfin
- **Create service groups**: Media server cluster, development environment
- **Implement load balancing**: HAProxy or Nginx reverse proxy

### 2. Enhance Monitoring and Alerting
- **Set up monitoring**: Prometheus + Grafana for metrics
- **Implement alerting**: Email or Slack notifications for issues
- **Log aggregation**: ELK stack or Loki for centralized logging

### 3. Improve Backup and Recovery
- **Automated backups**: Schedule regular container snapshots
- **Offsite storage**: Backup to cloud storage or remote location
- **Disaster recovery**: Document and test recovery procedures

### 4. Advanced Security
- **VPN access**: OpenVPN or WireGuard for remote access
- **Certificate management**: Let's Encrypt for public certificates
- **Intrusion detection**: Fail2ban and other security tools

### 5. Infrastructure as Code Enhancement
- **CI/CD pipelines**: GitLab CI or GitHub Actions for automation
- **Testing**: Molecule for Ansible testing, Terratest for Terraform
- **Documentation**: Keep documentation current with infrastructure changes

## 🔗 Additional Resources

### Documentation
- [Proxmox VE Documentation](https://pve.proxmox.com/pve-docs/)
- [Ansible Documentation](https://docs.ansible.com/)
- [Terraform Proxmox Provider](https://registry.terraform.io/providers/Telmate/proxmox/latest/docs)

### Community Resources
- [Proxmox Community Forum](https://forum.proxmox.com/)
- [r/homelab Subreddit](https://www.reddit.com/r/homelab/)
- [Self-Hosted Podcast](https://selfhosted.show/)

### Troubleshooting Resources
- [Container Deployment Guide](proxmox/ansible/playbooks/containers/README.md)
- [Configuration Reference](CONFIGURATION.md)
- [Architecture Overview](ARCHITECTURE.md)

---

**Congratulations!** 🎉 You now have a fully automated, secure, and scalable HomeLab infrastructure. Happy experimenting!
ssh root@your-proxmox-ip "pct list"

# Check available templates
ssh root@your-proxmox-ip "pveam available | grep ubuntu"
```

#### Terraform State Issues
```bash
# Navigate to terraform directory
cd proxmox/terraform

# Check current state
terraform state list

# Refresh state if needed
terraform refresh

# Import existing resources if needed
terraform import proxmox_virtual_environment_container.container 100
```

#### Service Configuration Problems
```bash
# Check container status
ssh root@your-proxmox-ip "pct status 100"

# Access container directly
ssh root@your-proxmox-ip "pct enter 100"

# Check service logs
ssh root@your-proxmox-ip "pct exec 100 -- journalctl -u plexmediaserver -f"
```

### Post-Deployment Issues

#### Container Network Problems
```bash
# Check container network configuration
ssh root@your-proxmox-ip "pct config 100 | grep net"

# Test container connectivity
ping 192.168.4.100

# Check bridge configuration
ssh root@your-proxmox-ip "ip addr show vmbr0"
```

#### Permission Issues (Idmap)
```bash
# Check idmap configuration
ssh root@your-proxmox-ip "cat /etc/pve/lxc/100.conf | grep idmap"

# Fix filesystem ownership if needed
ssh root@your-proxmox-ip "chown -R 10000000:10000000 /var/lib/lxc/100/rootfs/"
```

### Debug Mode and Logging

#### Enable Verbose Output
```bash
# Set environment variables for debugging
export ANSIBLE_VERBOSITY=3
export TF_LOG=DEBUG
export DEBUG=1

# Run deployment with debug output
./configure-proxmox.sh
```

#### Check Generated Configuration
```bash
# View generated Terraform files
cat proxmox/terraform/variables/proxmox-infrastructure.tfvars
cat proxmox/terraform/variables/containers/plex.tfvars

# Check Ansible inventory
cat proxmox/ansible/inventories/inventory-root.ini
```

#### Log File Locations
```bash
# Proxmox logs (on Proxmox server)
tail -f /var/log/pve/tasks/active

# Container logs
ssh root@your-proxmox-ip "pct exec 100 -- journalctl -f"

# System logs
ssh root@your-proxmox-ip "journalctl -f"
```

### Common Error Solutions

1. **"Permission denied (publickey)"**: SSH key not properly installed or wrong permissions
2. **"Container ID already exists"**: Change container_id to an unused number
3. **"Template not found"**: Run `pveam update` and check available templates
4. **"API call failed"**: Verify API token and Proxmox accessibility
5. **"Insufficient storage"**: Check available storage with `pvesm status`
6. **"Network unreachable"**: Verify network configuration and bridge setup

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
