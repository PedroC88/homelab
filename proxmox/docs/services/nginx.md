# nginx

## 🎯 Overview

Nginx is a containerized reverse proxy and traffic routing layer that fronts internal and public homelab services with centralized request handling and virtual host control. URL: https://nginx.org/

## 🚀 Deployment

### Service

- Set deployNginxProxy in `configure-proxmox.yml`
   ``` yml
   deployNginxProxy: yes
   ```

- `ansible/variables/containers/nginx-variables.yml`
- `ansible/playbooks/containers/nginx-setup.yml`

### Firewall
- Enable deploy_proxies_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_proxies_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/proxies.yml`

## Networking

```yml
- Source: "+ipset_services_domain"
  Protocol: "tcp"
  Port: "15001,15100"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "15001,15100"
```
