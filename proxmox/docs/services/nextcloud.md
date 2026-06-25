# nextcloud

## 🎯 Overview

Nextcloud is a containerized collaboration and file-hosting platform for private cloud storage, synchronized data access, and secure team workflows across devices. URL: https://nextcloud.com/

## 🚀 Deployment

### Service

- Set deployNextCloudContainer in `configure-proxmox.yml`
   ``` yml
   deployNextCloudContainer: yes
   ```

- `ansible/variables/containers/nextcloud-variables.yml`
- `ansible/playbooks/containers/nextcloud-setup.yml`

### Firewall
- Enable deploy_nas_firewall in `playbooks/proxmox/deploy-firewall.yml` for TrueNAS S3/API dependencies
  ```yml
  deploy_nas_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/nas.yml`

## Networking

```yml
- Source: "not-defined"
  Protocol: "not-defined"
  Port: "not-defined"
```
