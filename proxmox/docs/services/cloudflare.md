# cloudflare

## 🎯 Overview

Cloudflare is a containerized integration service for automating DNS and domain-edge operations, helping route and protect public traffic to homelab applications. URL: https://www.cloudflare.com/

## 🚀 Deployment

### Service

- Set deployCloudflare in `configure-proxmox.yml`
   ``` yml
   deployCloudflare: yes
   ```

- `ansible/variables/containers/cloudflare-variables.yml`
- `ansible/playbooks/containers/cloudflare-setup.yml`

The tunnel trusts the homelab root CA; it does not use a container certificate.

### Firewall
- Enable deploy_domain_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_domain_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/domain.yml`

## Networking

```yml
- Source: "not-defined"
  Protocol: "not-defined"
  Port: "not-defined"
```
