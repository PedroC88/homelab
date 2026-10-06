# openrgb

## 🎯 Overview

OpenRGB is a containerized lighting-control service that centralizes RGB device management for supported hardware and enables consistent effects across your environment. URL: https://openrgb.org/

## 🚀 Deployment

### Service

- Set deployOpenRGBContainer in `configure-proxmox.yml`
   ``` yml
   deployOpenRGBContainer: yes
   ```

- `ansible/variables/containers/openrgb-variables.yml`
- `ansible/playbooks/containers/openrgb-setup.yml`

### Firewall
- Enable deploy_openrgb_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_openrgb_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/openrgb.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "6742"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "5742"
```

## 🔄 Updates

- Enable `update_openrgb` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_openrgb: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/108_openrgb.yml`
- Downloads the latest OpenRGB release (and the `hidapi-hotplug` libraries it depends on) inside the container, installs it, then reboots the container.
- See [updates.md](../updates.md) for how to run updates
