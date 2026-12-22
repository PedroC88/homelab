# gethomepage

## 🎯 Overview

GetHomepage is a containerized dashboard service that centralizes homelab links, widgets, and status panels so core infrastructure and apps can be managed from one place. URL: https://gethomepage.dev/

## 🚀 Deployment

### Service

- Set `enabled: yes` for `gethomepage` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: gethomepage, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/gethomepage-variables.yml`
- `ansible/playbooks/containers/gethomepage-setup.yml`

### Firewall
- Enable deploy_services_monitor_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_services_monitor_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/services_monitor.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "3000"
```
