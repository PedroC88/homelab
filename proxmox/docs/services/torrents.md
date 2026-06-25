# torrents

## 🎯 Overview

Torrents is a containerized torrenting service for managed downloads and peer connectivity, typically paired with a web UI and storage mounts for media pipelines. URL: https://www.qbittorrent.org/

## 🚀 Deployment

### Service

- Set deployTorrentsContainer in `configure-proxmox.yml`
   ``` yml
   deployTorrentsContainer: yes
   ```

- `ansible/variables/containers/torrents-variables.yml`
- `ansible/playbooks/containers/torrents-setup.yml`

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
