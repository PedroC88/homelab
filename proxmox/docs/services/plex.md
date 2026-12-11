# plex

## 🎯 Overview

Plex is a containerized media server used to catalog, organize, and stream movies, series, and music to clients across local and remote devices. URL: https://www.plex.tv/

## 🚀 Deployment

### Service

- Set deployPlexContainer in `configure-proxmox.yml`
   ``` yml
   deployPlexContainer: yes
   ```

- `ansible/variables/containers/plex-variables.yml`
- `ansible/playbooks/containers/plex-setup.yml`

### Firewall
- Enable deploy_media_servers_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_media_servers_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/media_servers.yml`

## Networking

```yml
- Source: "+ipset_home_network"
  Protocol: "tcp"
  Port: "32400"

```
