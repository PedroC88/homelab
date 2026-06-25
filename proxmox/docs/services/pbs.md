# pbs

## 🎯 Overview

PBS is a containerized Proxmox Backup Server instance used for scheduled backup jobs, retention policies, and reliable restore workflows across VMs and containers. URL: https://www.proxmox.com/en/proxmox-backup-server

## 🚀 Deployment

### Service

- Set deployProxmoxBackupServer in `configure-proxmox.yml`
   ``` yml
   deployProxmoxBackupServer: yes
   ```

- `ansible/variables/containers/pbs-variables.yml`
- `ansible/playbooks/containers/pbs-setup.yml`

### Firewall
- Enable deploy_proxmox_backup_server_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_proxmox_backup_server_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/proxmox_backup_server.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "8007"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "8007"
```
