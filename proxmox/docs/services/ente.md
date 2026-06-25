# ente

## 🎯 Overview

Ente is a containerized private photo platform focused on end-to-end encrypted media backup, organization, and gallery access for personal or family libraries. URL: https://ente.io/

## 🚀 Deployment

### Service

- Set deployEnteContainer in `configure-proxmox.yml`
   ``` yml
   deployEnteContainer: yes
   ```

- `ansible/variables/containers/ente-variables.yml`
- `ansible/playbooks/containers/ente-setup.yml`

### Firewall
- Enable a dedicated control variable in `playbooks/proxmox/deploy-firewall.yml` if you add Ente-specific firewall rules
  ```yml
  deploy_ente_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/` (no dedicated Ente firewall file currently)

## Networking

```yml
- Source: "not-defined"
  Protocol: "not-defined"
  Port: "not-defined"
```
