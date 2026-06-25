# Overview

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
