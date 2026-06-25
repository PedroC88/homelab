# kali

## 🎯 Overview

Kali is a virtual machine used as a security operations workstation for network analysis, vulnerability validation, and penetration testing exercises in the homelab. URL: https://www.kali.org/

## 🚀 Deployment

### Service

- Set deployKaliVM in `configure-proxmox.yml`
   ``` yml
   deployKaliVM: yes
   ```

- `ansible/variables/vms/kali-variables.yml`
- `ansible/playbooks/vms/kali-setup.yml`

### Firewall
- Enable a dedicated control variable in `playbooks/proxmox/deploy-firewall.yml` if you add Kali-specific firewall rules
  ```yml
  deploy_kali_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/` (no dedicated Kali firewall file currently)

## Networking

```yml
- Source: "not-defined"
  Protocol: "not-defined"
  Port: "not-defined"
```
