# windscribe

## 🎯 Overview

Windscribe is a virtual machine deployment for secure remote network access, connecting selected services in the network to a Windscribe VPN gateway to route outbound traffic through an encrypted tunnel. URL: https://windscribe.com/

Services must set their gateway to the IP of this container to route their traffic through the VPN tunnel.

## 🚀 Deployment

### Service

- Set `enabled: yes` for `windscribe` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: windscribe, type: vm, enabled: yes }
   ```

- `ansible/variables/vms/windscribe-variables.yml`
- `ansible/playbooks/vms/windscribe-setup.yml`

The setup enables Windscribe's system helper and user service at boot. It also enables systemd lingering for the configured Windscribe account so its user service starts without an interactive login and remains running after the account logs out. Both services are configured to restart if their processes exit.

### Firewall
- Enable a dedicated control variable in `playbooks/proxmox/deploy-firewall.yml` if you add Windscribe-specific firewall rules
  ```yml
  deploy_windscribe_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/` (no dedicated Windscribe firewall file currently)

## Networking

```yml
- Source: "not-defined"
  Protocol: "not-defined"
  Port: "not-defined"
```

## 🔄 Updates

- Enable `update_windscribe` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_windscribe: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/106_windscribe.yml`
- Updates the VM through SSH using `template-vms.yml`, with the key from `proxmox/tmp/ssh_keys`.
- See [updates.md](../updates.md) for how to run updates
