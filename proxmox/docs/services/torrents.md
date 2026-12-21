# torrents

## 🎯 Overview

Torrents is a containerized torrenting service for managed downloads and peer connectivity, typically paired with a web UI and storage mounts for media pipelines. URL: https://www.qbittorrent.org/

## 🚀 Deployment

### Service

- Set `enabled: yes` for `torrents` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: torrents, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/torrents-variables.yml`
- `ansible/playbooks/containers/torrents-setup.yml`

Deployment generates and installs a container certificate. HTTPS configuration
for the qBittorrent web UI is separate.

### Firewall
- Enable deploy_torrents_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_torrents_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/torrents.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "8443"

- Source: "0.0.0.0/0"
  Protocol: "tcp"
  Port: "23902"

- Source: "0.0.0.0/0"
  Protocol: "udp"
  Port: "23902"
```

## 🔄 Updates

- Enable `update_torrents` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_torrents: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/112_torrents.yml`
- Downloads the latest VueTorrent release inside the container, installs it into the qBittorrent WebUI folder, then reboots the container.
- See [updates.md](../updates.md) for how to run updates
