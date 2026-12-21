# charter_nextcloud

## 🎯 Overview

Charter Nextcloud is a containerized deployment of Nextcloud tailored for Charter workflows, enabling shared files, team collaboration, and secure remote access to business documents. URL: https://nextcloud.com/

## 🚀 Deployment

### Service

- Set `enabled: yes` for `charter_nextcloud` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: charter_nextcloud, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/charter_nextcloud-variables.yml`
- `ansible/playbooks/containers/charter_nextcloud-setup.yml`

The container does not generate a separate application certificate. Nextcloud
AIO manages its admin interface certificate, while the app uses an HTTP origin.

### Firewall
- Enable deploy_charter_nextcloud_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_charter_nextcloud_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/charter_nextcloud.yml`

## Networking

```yml
- Source: "+ipset_services_proxy"
  Protocol: "tcp"
  Port: "15100"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "8080,15100"

- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "8080,15100"
```

## 🔄 Updates

- Enable `update_charter_nextcloud` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_charter_nextcloud: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/151_charter_nextcloud.yml`
- Updates the system packages, updates the Nextcloud AIO image and runs `occ upgrade` inside the container, then reboots the container.
- See [updates.md](../updates.md) for how to run updates
