# Arr Suite

## Overview

The Arr Suite container (ID 113) runs Radarr for movies, Sonarr for TV, Prowlarr for indexer management, and FlareSolverr as a Prowlarr indexer proxy. The setup also connects Radarr to the qBittorrent download client. Bazarr is present in the configuration but is currently disabled in the Compose file.

## Deployment

Set `deployArrSuiteContainer` in `configure-proxmox.yml` to enable deployment:

```yml
deployArrSuiteContainer: yes
```

The `configure-proxmox.sh` script dispatches the deployment to:

- `ansible/variables/containers/arr-variables.yml`
- `ansible/playbooks/containers/arr-setup.yml`

The service ports are configured in `arr-variables.yml` and use container ID 113 as their prefix.

## Firewall

Enable the global firewall deployment with `deployFirewalls: yes` in `configure-proxmox.yml`, then set `deploy_arr_firewall: true` in `ansible/playbooks/proxmox/deploy-firewall.yml`.

The policy is defined in `ansible/playbooks/proxmox/firewalls/113_arr.yml`. It allows TCP access to the Radarr, Sonarr, and Prowlarr web interfaces from `ipset_control_devices`; the shared firewall template denies other inbound traffic by default.

| Service | Port | Access |
|---|---:|---|
| Radarr | 11300 | Control devices |
| Sonarr | 11301 | Control devices |
| Prowlarr | 11350 | Control devices |
| FlareSolverr | 11351 | Not opened inbound; used by Prowlarr |

Bazarr is currently disabled and has no inbound firewall rule.

## Updates

- Enable `update_arr` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_arr: true
  ```
- The service update script is `ansible/playbooks/proxmox/updates/113_arr.yml`.
- Updates system packages, pulls and restarts the Arr Docker Compose services from `/var/lib/arr`, prunes unused Docker images, and reboots the container.
- See [updates.md](../updates.md) for how to run updates.
