# hass

## 🎯 Overview

Home Assistant is a virtual machine deployment of a home automation platform used to orchestrate smart devices, routines, and integrations across your local network. URL: https://www.home-assistant.io/

## 🚀 Deployment

### Service

- Set deployHassVM in `configure-proxmox.yml`
   ``` yml
   deployHassVM: yes
   ```

- `ansible/variables/vms/hass-variables.yml`
- `ansible/playbooks/vms/install-virtual-machine.yml`

### Firewall
- Enable deploy_home_assistant_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_home_assistant_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/home_assistant.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "8123"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "8123"

- Source: "any"
  Protocol: "udp"
  Port: "5353,1900,5540"

- Source: "any"
  Protocol: "igmp"
```
