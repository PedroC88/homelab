# monitor

## 🎯 Overview

Monitor is a containerized observability stack that combines metrics collection and dashboards to monitor infrastructure health, host performance, and service behavior over time. URL: https://prometheus.io/

## 🚀 Deployment

### Service

- Set enableProxmoxHardwareMonitoring in `configure-proxmox.yml`
   ``` yml
   enableProxmoxHardwareMonitoring: yes
   ```

- `ansible/variables/containers/monitor-variables.yml`
- `ansible/playbooks/containers/monitor-setup.yml`

### Firewall
- Enable deploy_services_metrics_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_services_metrics_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/services_metrics.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "3000,9090"

- Source: "+ipset_services_metrics"
  Protocol: "tcp"
  Port: "9100,9221"
```
