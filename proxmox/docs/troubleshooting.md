# 🔧 Troubleshooting Guide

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
   proxmox_api_token_id: "<username>@<realm>!<token_name>" # e.g. root@pam!ansible
   proxmox_api_token_secret: "<api_key_from_proxmox>"
   ```

3. Test API access:
   ```bash
   curl -k -H "Authorization: PVEAPIToken=root@pam!ansible=your-token" \
   https://{proxmox_ip}:8006/api2/json/version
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
   ssh-copy-id -i tmp/ssh_keys/proxmox.pub root@{proxmox_ip}
   ```

3. Verify SSH access:
   ```bash
   ssh -i tmp/ssh_keys/proxmox root@{proxmox_ip}
   ```

### 2. Container Deployment Issues

#### Problem: Container Creation Failed
```
Error: CT 123 already exists
```

**Solution**:
1. Check existing containers:
   ```bash
   ssh root@{proxmox_ip} "pct list"
   ```

2. Remove existing container (if safe):
   ```bash
   ssh root@{proxmox_ip} "pct stop 123 && pct destroy 123"
   ```

3. Or change container ID in configuration:
   ```bash
   nano proxmox/ansible/variables/containers/{container}-variables.yml
   ```

#### Problem: Template Download Failed
```
Error: Can't download template ubuntu-25.04-standard
```

**Solution**:
1. Check available templates:
   ```bash
   ssh root@{proxmox_ip} "pveam available | grep ubuntu"
   ```

2. Update template name in configuration:
   ```bash
   nano proxmox/ansible/variables/containers/{container}-variables.yml
   ```
   ```yaml
   container_template: "ubuntu-25.04-standard_25.04-2_amd64.tar.zst"
   ```

3. Download template manually:
   ```bash
   ssh root@{proxmox_ip} "pveam download local ubuntu-25.04-standard_25.04-2_amd64.tar.zst"
   ```

#### Problem: Storage Space Insufficient
```
Error: No space left on device
```

**Solution**:
1. Check storage usage:
   ```bash
   ssh root@{proxmox_ip} "pvesm status"
   ssh root@{proxmox_ip} "df -h"
   ```

2. Clean up old backups and templates:
   ```bash
   ssh root@{proxmox_ip} "pveam list local"
   ssh root@{proxmox_ip} "rm /var/lib/vz/template/cache/old-template.tar.zst"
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
   ssh root@{proxmox_ip} "pct exec 123 -- ping 8.8.8.8"
   ssh root@{proxmox_ip} "pct exec 123 -- cat /etc/resolv.conf"
   ```

2. Fix DNS configuration:
   ```bash
   ssh root@{proxmox_ip} "pct set 123 --nameserver 8.8.8.8"
   ```

3. Check Proxmox network bridge:
   ```bash
   ssh root@{proxmox_ip} "ip link show vmbr0"
   ```

### 4. Container issues

#### Problem: Can't Access Container Services
```
Error: Connection refused to container:<port>
```

**Solution**:
1. ssh into the container
   ```bash
   ssh -i tmp/ssh_keys/{container}_id_ed25519 root@{container_ip}
   ```

2. Verify active ports
   ```bash
   ss -tulp
   ```

3. If the expected port is not listed, then check if the service is active or if there's another correct port
4. If the port is listed, check the firewall rules on the Proxmox UI

#### Container won't start
```
Failed to Start Container {container}
```

1. Try starting the container with `debug` and then look at the logs
   ```bash
   ssh root@{proxmox_ip}
   pct start 123 --debug
   ```

#### Container service won't start
```
Error: {container} service failed to start
```

**Solution**:
1. Check {container} logs:
   ```bash
   ssh root@{proxmox_ip} "pct exec 114 -- journalctl -u proxmox-backup-proxy -f"
   ```

2. Fix permissions:
   ```bash
   ssh root@{proxmox_ip} "pct exec 114 -- chown -R {container}:{container} /var/lib/proxmox-backup-proxy"
   ```

3. Restart service:
   ```bash
   ssh root@{proxmox_ip} "pct exec 114 -- systemctl restart proxmox-backup-proxy"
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
   cd proxmox/terraform/containers/instances/{container}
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
cat proxmox/terraform/variables/containers/{container}.tfvars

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
curl -k "https://{proxmox_ip}:8006/api2/json/version"

# Test SSH access
ssh -i tmp/ssh_keys/proxmox root@{proxmox_ip}

# Test container connectivity
ping {container_ip}
```