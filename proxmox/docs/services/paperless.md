# Paperless NGX

## 🎯 Overview

Paperless-ngx is a community-supported open-source document management system that transforms your physical documents into a searchable online archive so you can keep less paper. URL: https://docs.paperless-ngx.com

## 🚀 Deployment

### Service

- Set `enabled: yes` for `paperless_ngx` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: paperless_ngx, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/paperless_ngx-variables.yml`
- `ansible/playbooks/containers/paperless_ngx-setup.yml`

### Firewall
- Enable deploy_paperless_ngx_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_paperless_ngx_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/paperless.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "11401"

- Source: "+ipset_services_proxy"
  Protocol: "tcp"
  Port: "11401"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "11401"
```
