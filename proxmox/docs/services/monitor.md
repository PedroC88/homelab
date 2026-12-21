# monitor

## 🎯 Overview

Monitor is a containerized observability stack that combines metrics collection and dashboards to monitor infrastructure health, host performance, and service behavior over time. URL: https://prometheus.io/

## 🚀 Deployment

### Service

- Set `enabled: yes` for `monitor` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: monitor, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/monitor-variables.yml`
- `ansible/playbooks/containers/monitor-setup.yml`

Deployment generates the monitor certificate used by Grafana and Prometheus.

After Grafana starts, create an Admin service-account token in its web interface.
If `grafana_edit_token` is not set in the ignored `ansible/variables/secrets.yml`,
the playbook prompts for it privately and saves it there for subsequent runs.
Set it beforehand for unattended runs.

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

## 🔄 Updates

- Enable `update_monitor` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_monitor: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/102_monitor.yml`
- Grafana is updated through apt. Downloads the latest Prometheus release inside the container, installs it, then reboots the container. Loki is not updated.
- See [updates.md](../updates.md) for how to run updates
