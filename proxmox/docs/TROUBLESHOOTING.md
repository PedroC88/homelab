# Troubleshooting Guide 🔧

This guide covers common issues and their solutions for the Homelab Proxmox infrastructure management system.

## 🚨 Common Issues

### 1. Authentication and API Issues

#### Problem: API Token Authentication Failed
```
Error: 401 Unauthorized - Authentication failed
```

**Solution**:
1. Verify API token in Proxmox web interface:
   - Go to **Datacenter** → **Permissions** → **API Tokens**
   - Ensure token exists and is not expired
   - Check that token has proper privileges

2. Update configuration:
   ```bash
   nano proxmox/ansible/variables/proxmox-infrastructure.yml
   ```
   ```yaml
   proxmox_api_token_id: "root@pam!ansible"
   proxmox_api_token_secret: "correct-token-here"
   ```

3. Test API access:
   ```bash
   curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=your-token" \
     https://192.168.1.100:8006/api2/json/version
   ```

#### Problem: SSH Connection Failed
```
Error: Permission denied (publickey)
```

**Solution**:
1. Regenerate SSH keys:
   ```bash
   rm -f tmp/ssh_keys/proxmox*
   ./configure-proxmox.sh
   ```

2. Manually copy SSH key:
   ```bash
   ssh-copy-id -i tmp/ssh_keys/proxmox.pub root@192.168.1.100
   ```

3. Verify SSH access:
   ```bash
   ssh -i tmp/ssh_keys/proxmox root@192.168.1.100
   ```

### 2. Container Deployment Issues

#### Problem: Container Creation Failed
```
Error: CT 111 already exists
```

**Solution**:
1. Check existing containers:
   ```bash
   ssh root@192.168.1.100 "pct list"
   ```

2. Remove existing container (if safe):
   ```bash
   ssh root@192.168.1.100 "pct stop 111 && pct destroy 111"
   ```

3. Or change container ID in configuration:
   ```bash
   nano proxmox/ansible/variables/containers/plex-variables.yml
   ```

#### Problem: Template Download Failed
```
Error: Can't download template ubuntu-25.04-standard
```

**Solution**:
1. Check available templates:
   ```bash
   ssh root@192.168.1.100 "pveam available | grep ubuntu"
   ```

2. Update template name in configuration:
   ```bash
   nano proxmox/ansible/variables/containers/plex-variables.yml
   ```
   ```yaml
   container_template: "ubuntu-24.04-standard_24.04-2_amd64.tar.zst"
   ```

3. Download template manually:
   ```bash
   ssh root@192.168.1.100 "pveam download local ubuntu-24.04-standard_24.04-2_amd64.tar.zst"
   ```

#### Problem: Storage Space Insufficient
```
Error: No space left on device
```

**Solution**:
1. Check storage usage:
   ```bash
   ssh root@192.168.1.100 "pvesm status"
   ssh root@192.168.1.100 "df -h"
   ```

2. Clean up old backups and templates:
   ```bash
   ssh root@192.168.1.100 "pveam list local"
   ssh root@192.168.1.100 "rm /var/lib/vz/template/cache/old-template.tar.zst"
   ```

3. Reduce container storage size:
   ```yaml
   container_storage_size: 4  # Reduce from 8GB to 4GB
   ```

### 3. Network Connectivity Issues

#### Problem: Container Can't Reach Internet
```
Error: Name resolution failed in container
```

**Solution**:
1. Check network configuration in container:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- ping 8.8.8.8"
   ssh root@192.168.1.100 "pct exec 114 -- cat /etc/resolv.conf"
   ```

2. Fix DNS configuration:
   ```bash
   ssh root@192.168.1.100 "pct set 111 --nameserver 8.8.8.8"
   ```

3. Check Proxmox network bridge:
   ```bash
   ssh root@192.168.1.100 "ip link show vmbr0"
   ```

#### Problem: Can't Access Container Services
```
Error: Connection refused to container:8080
```

**Solution**:
1. Check service status in container:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- systemctl status proxmox-backup"
   ```

2. Verify service is listening:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- netstat -tlnp | grep :8007"
   ```

3. Check firewall rules:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- ufw status"
   ```

### 4. Service-Specific Issues

#### Plex Media Server Issues

**Problem: Plex Won't Start**
```
Error: Plex service failed to start
```

**Solution**:
1. Check Plex logs:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- journalctl -u proxmox-backup-proxy -f"
   ```

2. Fix permissions:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- chown -R plex:plex /var/lib/proxmox-backup-proxy"
   ```

3. Restart service:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- systemctl restart proxmox-backup-proxy"
   ```

#### qBittorrent Issues

**Problem: qBittorrent Web UI Not Accessible**
```
Error: Can't access qBittorrent at container:8080
```

**Solution**:
1. Check qBittorrent service:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- systemctl status proxmox-backup"
   ```

2. Check configuration:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- cat /var/lib/proxmox-backup/.config/qBittorrent/qBittorrent.conf"
   ```

3. Reset password:
   ```bash
   ssh root@192.168.1.100 "pct exec 114 -- systemctl stop proxmox-backup"
   ssh root@192.168.1.100 "pct exec 114 -- rm /var/lib/proxmox-backup/.config/qBittorrent/qBittorrent.conf"
   ssh root@192.168.1.100 "pct exec 114 -- systemctl start proxmox-backup"
   ```

### 5. Ansible and Terraform Issues

#### Problem: Ansible Playbook Failed
```
Error: Module not found or task failed
```

**Solution**:
1. Check Ansible installation:
   ```bash
   ansible --version
   ansible-galaxy collection list
   ```

2. Install missing collections:
   ```bash
   ansible-galaxy collection install -r proxmox/ansible/variables/requirements.yml
   ```

3. Run with verbose output:
   ```bash
   ansible-playbook -vvv playbook.yml
   ```

#### Problem: Terraform State Issues
```
Error: Resource already exists in state
```

**Solution**:
1. Check Terraform state:
   ```bash
   cd proxmox/terraform/containers/instances/plex
   terraform state list
   ```

2. Remove problematic resource:
   ```bash
   terraform state rm proxmox_virtual_environment_container.container
   ```

3. Import existing resource:
   ```bash
   terraform import proxmox_virtual_environment_container.container proxmox:111
   ```

### 6. SSL Certificate Issues

#### Problem: SSL Certificate Generation Failed
```
Error: openssl command not found
```

**Solution**:
1. Install OpenSSL:
   ```bash
   sudo apt update && sudo apt install openssl
   ```

2. Regenerate certificates:
   ```bash
   rm -rf tmp/ssl_certs/
   ./configure-proxmox.sh
   ```

#### Problem: Browser Shows SSL Warning
```
Warning: This connection is not private
```

**Solution**:
1. Import root CA certificate:
   - Download `tmp/ssl_certs/rootCA.crt`
   - Import into browser certificate store

2. Add exception for Proxmox server:
   - Visit `https://your-proxmox-ip:8006`
   - Click "Advanced" → "Accept Risk"

## 🔍 Debugging Tools

### Enable Debug Output
```bash
export ANSIBLE_VERBOSITY=3
export TF_LOG=DEBUG
export DEBUG=1
./configure-proxmox.sh
```

### Check Generated Configuration
```bash
# View generated Terraform files
cat proxmox/terraform/variables/proxmox-infrastructure.tfvars
cat proxmox/terraform/variables/containers/plex.tfvars

# Check Ansible inventory
cat proxmox/ansible/inventories/proxmox-inventory.ini
```

### Monitor Logs
```bash
# Proxmox logs (on Proxmox server)
ssh root@proxmox-ip "tail -f /var/log/pve/tasks/active"

# Container logs
ssh root@proxmox-ip "pct exec 114 -- journalctl -f"

# System logs
ssh root@proxmox-ip "journalctl -f"
```

### Test Connectivity
```bash
# Test Proxmox API
curl -k "https://192.168.1.100:8006/api2/json/version"

# Test SSH access
ssh -i tmp/ssh_keys/proxmox root@192.168.1.100

# Test container connectivity
ping 192.168.1.114
telnet 192.168.1.114 32400
```

## 🆘 Emergency Recovery

### Reset Container Configuration
```bash
# Stop container
ssh root@proxmox-ip "pct stop 111"

# Backup container
ssh root@proxmox-ip "vzdump 111 --storage local"

# Reset to clean state
ssh root@proxmox-ip "pct destroy 111"
# Re-run deployment
./configure-proxmox.sh
```

### Reset All Infrastructure
```bash
# Stop all containers
ssh root@proxmox-ip "for ct in \$(pct list | grep -v VMID | awk '{print \$1}'); do pct stop \$ct; done"

# Remove deployment state
rm -rf proxmox/terraform/*/instances/
rm -f proxmox/terraform/*.tfstate*

# Clean temporary files
rm -rf tmp/

# Start fresh
./configure-proxmox.sh
```

## 📞 Getting Help

1. **Check existing documentation**:
   - [GETTING_STARTED.md](GETTING_STARTED.md)
   - [CONFIGURATION.md](CONFIGURATION.md)
   - [ARCHITECTURE.md](ARCHITECTURE.md)

2. **Review logs** using debugging tools above

3. **Search issues** in the project repository

4. **Create detailed issue** with:
   - Error messages
   - Configuration files (sanitized)
   - Steps to reproduce
   - Environment details

## 🔄 Regular Maintenance

### Weekly Tasks
```bash
# Update container packages
ssh root@proxmox-ip "for ct in \$(pct list | grep running | awk '{print \$1}'); do pct exec \$ct -- apt update && apt upgrade -y; done"

# Check container status
ssh root@proxmox-ip "pct list"

# Check disk usage
ssh root@proxmox-ip "df -h"
```

### Monthly Tasks
```bash
# Backup configurations
tar -czf homelab-config-backup-$(date +%Y%m%d).tar.gz proxmox/ansible/variables/

# Update templates
ssh root@proxmox-ip "pveam update"

# Clean old backups
ssh root@proxmox-ip "find /var/lib/vz/dump/ -name '*.tar.zst' -mtime +30 -delete"
```

This troubleshooting guide should help you resolve most common issues. For complex problems, refer to the detailed architecture documentation to understand the system components.
