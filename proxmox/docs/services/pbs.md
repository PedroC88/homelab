# pbs

## 🎯 Overview

PBS is a containerized Proxmox Backup Server instance used for scheduled backup jobs, retention policies, and reliable restore workflows across VMs and containers. URL: https://www.proxmox.com/en/proxmox-backup-server

## 🚀 Deployment

### Service

- Set `enabled: yes` for `pbs` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: pbs, type: lxc, enabled: yes }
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

## 🔄 Updates

- Enable `update_pbs` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_pbs: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/101_pbs.yml`
- Updates the container packages through apt. The container must only use the `pbs-no-subscription` repository, otherwise `apt update` fails with a 401 error.
- See [updates.md](../updates.md) for how to run updates
