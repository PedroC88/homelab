# Firefly III

## 🎯 Overview

Firefly III is a self-hosted personal finance manager that helps you keep track of your expenses, income, budgets, and financial accounts. URL: https://www.firefly-iii.org/

## 🚀 Deployment

### Service

- Set `enabled: yes` for `firefly` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: firefly, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/firefly-variables.yml`
- `ansible/playbooks/containers/firefly-setup.yml`
- When Firefly starts, create a personal access token in its web interface and enter it at the hidden prompt. The token is saved in the ignored `ansible/variables/secrets.yml` for later runs. For unattended runs, set `firefly_user_token` in that file beforehand.

The setup generates and reuses the `firefly.<public-domain>` site certificate
from the local Root CA, then deploys it to Firefly and Nginx. The certificate
and key are stored under `tmp/ssl_certs/`.

### Firewall
- Enable deploy_firefly_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_firefly_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/firefly.yml`

## Networking

Firefly is served on port `11700` (`{{ container_id }}00`, i.e. container ID `117` followed by `00`) instead of the default `443`.

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "11700"

- Source: "+ipset_services_proxy"
  Protocol: "tcp"
  Port: "11700"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "11700"

- Source: "+ipset_services_n8n"
  Protocol: "tcp"
  Port: "11700"
```

## 🔄 Updates

- Enable `update_firefly` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_firefly: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/117_firefly.yml`
- Updates the system packages through apt, then pulls the Docker Compose images in `/var/lib/firefly` and restarts the stack, then reboots the container.
- See [updates.md](../updates.md) for how to run updates
