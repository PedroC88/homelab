# mailcow

## 🎯 Overview

Mailcow is a virtual machine deployment of a full self-hosted email suite with webmail, anti-spam tooling, and administrative controls for domain mail operations. URL: https://mailcow.email/

## 🚀 Deployment

### Service

- Set deployMailcowVM in `configure-proxmox.yml`
   ``` yml
   deployMailcowVM: yes
   ```

- `ansible/variables/vms/mailcow-variables.yml`
- `ansible/playbooks/vms/mailcow-setup.yml`

### Firewall
- Enable a dedicated control variable in `playbooks/proxmox/deploy-firewall.yml` if you add Mailcow-specific firewall rules
  ```yml
  deploy_mailcow_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/` (no dedicated Mailcow firewall file currently)

## Networking

```yml
- Source: "not-defined"
  Protocol: "not-defined"
  Port: "not-defined"
```
