# Getting Started Guide 🚀

This comprehensive guide will walk you through setting up your Homelab Proxmox infrastructure management system from scratch to a fully functional media server and development environment.

## 📋 Prerequisites

Before you begin, ensure you have:

### On Your Proxmox Server
- **Proxmox VE 8.0+** installed and configured
- **Network connectivity** to your workstation
- **Sufficient resources** for containers:
  - 8GB+ RAM (recommended 16GB+)
  - 100GB+ storage space
  - CPU with virtualization support
- **Internet access** for downloading templates and updates

### On Your Workstation (Control Machine)
- **Linux-based OS** (Ubuntu 20.04+, Debian 11+, or similar)
- **Bash shell** access with sudo privileges
- **Git** installed: `sudo apt install git`
- **Network access** to Proxmox server
- **Text editor** (nano, vim, or VS Code)

## 🔧 Step 1: Proxmox Server Preparation

### Create API Token

1. **Access Proxmox Web Interface**:
   - Navigate to `https://your-proxmox-ip:8006`
   - Login with root credentials

2. **Create API Token**:
   - Go to **Datacenter** → **Permissions** → **API Tokens**
   - Click **Add**
   - Fill in the details:
     ```
     User: root@pam
     Token ID: ansible
     Privilege Separation: ✓ (unchecked)
     ```
   - Click **Add**
   - **Save the token secret** - you'll need it later!

3. **Verify API Access**:
   ```bash
   curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=YOUR-TOKEN-SECRET" \
     https://your-proxmox-ip:8006/api2/json/version
   ```

### Enable Container Features

1. **Enable Nesting** (if planning to use Docker):
   - Go to **Datacenter** → **Options**
   - Enable **Nesting** and **Keyctl** features

2. **Check Storage**:
   - Verify **m2-thin-pool** storage has sufficient space
   - Ensure **local** storage exists for templates

## 📥 Step 2: Download the Project

Clone the repository to your workstation:

```bash
# Clone the repository
git clone https://github.com/PedroC88/Homelab.git
cd Homelab

# Make scripts executable
chmod +x proxmox/*.sh
```

## ⚙️ Step 3: Initial Configuration

### Configure Infrastructure Settings

Edit the main infrastructure configuration:

```bash
nano proxmox/ansible/variables/proxmox-infrastructure.yml
```

**Update these essential settings**:
```yaml
# Proxmox Server Configuration
proxmox_server_ip: "192.168.1.100"         # Replace with your Proxmox IP
proxmox_server_port: "8006"                 # Default Proxmox web port
proxmox_node: "proxmox"                     # Your Proxmox node name

# API Authentication
proxmox_api_token_id: "root@pam!ansible"   # From Step 1
proxmox_api_token_secret: "YOUR-TOKEN-SECRET"  # From Step 1

# Network Configuration
proxmox_network_subnet: "192.168.1"        # Your network subnet (without CIDR)
proxmox_network_netmask: "24"              # Network mask (usually 24 for /24)
proxmox_network_gateway: "192.168.1.1"     # Your router/gateway IP

# Storage Configuration
proxmox_storage_main: "local"               # For ISOs and templates
proxmox_storage_node: "m2-thin-pool"          # For container storage
```

### Choose What to Deploy

Edit the deployment configuration:

```bash
nano proxmox/configure-proxmox.yml
```

**Configure deployment options**:
```yaml
updateSystem: yes                           # Update workstation packages
generateProxmoxSslCert: yes                # Generate SSL certificates
generateProxmoxSshKey: yes                 # Generate SSH keys
installAnsible: yes                        # Install Ansible

# Infrastructure
updateProxmoxDataCenterSettings: yes       # Configure Proxmox settings
deployTrueNasVM: no                        # Deploy TrueNAS VM (optional)
configureMountPoints: no                   # Configure NAS mounts

# Containers
deployProxmoxBackupServerContainer: yes  # Backup server
# Other services: set to 'no' initially
deployHassVM: no                          # Home Assistant VM
```

### Configure Container Settings

Each service has its own configuration file. Here are the key ones:

#### Proxmox Backup Server (PBS)
```bash
nano proxmox/ansible/variables/containers/pbs-variables.yml
```

```yaml
container_id: 101                          # Unique container ID
container_hostname: "pbs.local"            # Container hostname
container_memory: 4096                     # RAM in MB (4GB recommended)
container_cores: 2                         # CPU cores
container_storage_size: 32                 # Storage in GB (32GB recommended)
container_start: true                      # Start after creation

# Backup Configuration (Optional)
container_backup_enabled: true             # Enable backup integration
container_backup_immediate: false          # Skip immediate backup for initial setup
container_backup_id: "all-weekly"          # Backup job name
container_excluded_ids_from_backups:       # Exclude these containers/VMs
  - "100"  # TrueNAS
  - "101"  # PBS itself
```

## 🚀 Step 4: Run the Installation

Execute the main deployment script:

```bash
cd proxmox/
./configure-proxmox.sh
```

### What Happens During Installation

The script will perform these steps:

1. **System Update** (if enabled): Updates your workstation packages
2. **SSL Certificate Generation**: Creates and installs SSL certificates for Proxmox
3. **SSH Key Generation**: Creates SSH keys for passwordless access
4. **Ansible Installation**: Installs Ansible and required collections
5. **Infrastructure Setup**: Configures Proxmox datacenter settings
6. **Container Deployment**: Uses Terraform to create containers
7. **Service Configuration**: Installs and configures applications

### Expected Output

You should see output similar to:
```
Homelab Proxmox Configuration Script
====================================

Updating system packages...
✓ System update completed successfully

Generating SSL certificates...
✓ SSL certificates generated and installed

Creating SSH keys...
✓ SSH keys created and deployed

Installing Ansible...
✓ Ansible installation completed

Configuring Proxmox infrastructure...
✓ Infrastructure configuration completed

Deploying Plex container...
✓ Container 111 created successfully
✓ Plex Media Server installed and configured

Deploying Torrents container...
✓ Container 112 created successfully
✓ qBittorrent installed and configured

Deployment completed successfully!
Access your services at:
- Proxmox Backup Server: https://192.168.1.101:8007
```

## 🎯 Step 5: Verify Installation

### Check Container Status

```bash
# SSH into Proxmox and check containers
ssh -i tmp/ssh_keys/proxmox root@192.168.1.100 "pct list"
```

Expected output:
```
VMID Name       Status     Lock         Size (MB)
114  backup     running                      8192
```

### Access Services

1. **Proxmox Backup Server (PBS)**:
   - URL: `https://192.168.1.101:8007`
   - Datastore automatically configured (if `container_backup_enabled: true`)
   - Backup jobs created and ready to run

2. **Proxmox Web Interface**:
   - URL: `https://192.168.1.100:8006`
   - Should now have valid SSL certificate
   - PBS storage backend available in Datacenter → Storage

## 📊 Step 6: Post-Installation Configuration

### Proxmox Backup Server Setup

1. **Access Web Interface**:
   ```
   https://192.168.1.101:8007
   ```

2. **Initial Login**:
   - Username: `root`
   - Password: Same as container root password

3. **Verify Configuration**:
   - **Datastore**: Automatically created and configured
   - **Storage Integration**: Available in Proxmox under "pbs-backups"
   - **Backup Jobs**: Pre-configured (if enabled) with weekly schedule
   - **SSL Certificate**: Automatically integrated with secure fingerprint

4. **Backup Management**:
   - View backup jobs in Proxmox VE → Datacenter → Backup
   - Monitor backup status and logs
   - Modify retention policies as needed

### Security Features

The PBS setup includes several security enhancements:
- **Secure password prompts** - No passwords stored in configuration files
- **SSL fingerprint verification** - Automatic detection and secure integration
- **Conditional deployment** - Only runs when explicitly enabled

## 🔧 Step 7: Optional Advanced Configuration

### Adding Storage Mounts

If you have a NAS or want to add shared storage:

1. **Edit mount configuration**:
   ```bash
   nano proxmox/ansible/variables/proxmox-infrastructure.yml
   ```

2. **Add mount points**:
   ```yaml
   proxmox_mount_point_plex: "/mnt/smb/plex"
   nas_server_ip: "192.168.1.10"
   ```

3. **Configure mount points**:
   ```bash
   ansible-playbook ansible/playbooks/proxmox/configure-mount-points.yml
   ```

### Deploy Additional Services

To deploy more services, edit `configure-proxmox.yml`:

```yaml
deployProxmoxBackupServerContainer: yes   # Backup solution (already deployed)
# Add other services as needed
```

Then run:
```bash
./configure-proxmox.sh
```

## 🐛 Troubleshooting Common Issues

### SSL Certificate Issues
If you see SSL warnings in your browser:
```bash
# Regenerate certificates
rm -rf tmp/ssl_certs/
./configure-proxmox.sh
```

### SSH Connection Issues
If SSH fails to connect:
```bash
# Regenerate SSH keys
rm -rf tmp/ssh_keys/
./configure-proxmox.sh
```

### Container Won't Start
Check container logs:
```bash
ssh -i tmp/ssh_keys/proxmox root@192.168.1.100 "pct start 114"
ssh -i tmp/ssh_keys/proxmox root@192.168.1.100 "pct exec 114 -- systemctl status proxmox-backup"
```

### Service Not Accessible
Verify the service is running and listening:
```bash
ssh -i tmp/ssh_keys/proxmox root@192.168.1.100 "pct exec 114 -- netstat -tlnp | grep :8007"
```

For more detailed troubleshooting, see [TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## 🎉 What's Next?

### Immediate Next Steps
1. **Configure backup datastores** in Proxmox Backup Server
2. **Set up backup schedules** for your infrastructure
3. **Configure backup strategy** for your containers
4. **Set up monitoring** (optional)

### Advanced Features
1. **Deploy TrueNAS VM** for centralized storage
2. **Configure additional services** as needed
3. **Set up monitoring** for your infrastructure

### Learning More
- Read [ARCHITECTURE.md](ARCHITECTURE.md) to understand the system design
- Review [CONFIGURATION.md](CONFIGURATION.md) for advanced configuration options
- Check [proxmox/README.md](proxmox/README.md) for Proxmox-specific details

## 📚 Additional Resources

- **Proxmox Documentation**: https://pve.proxmox.com/pve-docs/
- **Ansible Documentation**: https://docs.ansible.com/
- **Terraform Proxmox Provider**: https://registry.terraform.io/providers/Telmate/proxmox/latest
- **Plex Documentation**: https://support.plex.tv/
- **qBittorrent Documentation**: https://github.com/qbittorrent/qBittorrent/wiki

## 🤝 Getting Help

If you encounter issues:

1. **Check the troubleshooting guide**: [TROUBLESHOOTING.md](TROUBLESHOOTING.md)
2. **Review the logs** using debugging tools mentioned in the troubleshooting guide
3. **Search existing issues** in the project repository
4. **Create a new issue** with detailed information about your problem

Congratulations! You now have a fully functional Homelab infrastructure management system. Start exploring the features and customizing it to your needs!
