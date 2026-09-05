# Firefly III

## 🎯 Overview

Firefly III is a self-hosted personal finance manager that helps you keep track of your expenses, income, budgets, and financial accounts. URL: https://www.firefly-iii.org/

## 🚀 Deployment

### Service

- Set deployFireFlyContainer in `configure-proxmox.yml`
   ``` yml
   deployFireFlyContainer: yes
   ```

- `ansible/variables/containers/firefly-variables.yml`
- `ansible/playbooks/containers/firefly-setup.yml`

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

- Enable `updateContainers` in `configure-proxmox.yml`:
  ```yml
  updateContainers: yes
  ```
- Enable `update_firefly` in `ansible/playbooks/proxmox/update-containers.yml`:
  ```yml
  update_firefly: true
  ```
- Individual container update task: `ansible/playbooks/proxmox/updates/firefly.yml`
- Execute `configure-proxmox.sh` from a bash terminal

