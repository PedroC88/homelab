# chartin_sites

## 🎯 Overview

Chartin Sites is a containerized web hosting service used to publish and maintain Chartin websites and lightweight web applications behind your homelab proxy stack. URL: https://corredorescharter.com/

## 🚀 Deployment

### Service

- Set deployChartinSites in `configure-proxmox.yml`
   ``` yml
   deployChartinSites: yes
   ```

- `ansible/variables/containers/chartin_sites-variables.yml`
- `ansible/playbooks/containers/chartin_sites-setup.yml`

### Firewall
- Enable deploy_websites_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_websites_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/websites.yml`

## Networking

```yml
- Source: "+ipset_services_proxy"
  Protocol: "tcp"
  Port: "15001"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "15001"

- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "15001"
```

## 🔄 Updates

- Enable `update_chartin_sites` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_chartin_sites: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/150_chartin_sites.yml`
- Updates the system packages, pulls the site repositories inside the container, restarts Caddy, then reboots the container.
- See [updates.md](../updates.md) for how to run updates
