# n8n

## 🎯 Overview

n8n is a containerized workflow automation platform used to build low-code automations, connect APIs, and orchestrate tasks across homelab services. URL: https://n8n.io/

## 🚀 Deployment

### Service

- Set `enabled: yes` for `n8n` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: n8n, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/n8n-variables.yml`
- `ansible/playbooks/containers/n8n-setup.yml`

### Firewall
- Enable deploy_n8n_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_n8n_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/n8n.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "11501"

- Source: "+ipset_services_proxy"
  Protocol: "tcp"
  Port: "11501"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "11501"
```
