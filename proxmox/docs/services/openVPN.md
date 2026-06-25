# openVPN

## 🎯 Overview

OpenVPN is a virtual machine deployment for secure remote network access, allowing encrypted tunnels into the homelab from external networks. URL: https://openvpn.net/

## 🚀 Deployment

### Service

- Set deployOpenVpnVM in `configure-proxmox.yml`
   ``` yml
   deployOpenVpnVM: yes
   ```

- `ansible/variables/vms/openVPN-variables.yml`
- `ansible/playbooks/vms/install-virtual-machine.yml`

### Firewall
- Enable deploy_tailscale_firewall in `playbooks/proxmox/deploy-firewall.yml` only if you use the separate Tailscale service
  ```yml
  deploy_tailscale_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/tailscale.yml`

## Networking

```yml
- Source: "not-defined"
  Protocol: "not-defined"
  Port: "not-defined"
```
