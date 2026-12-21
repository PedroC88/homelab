# Arr Suite

## Overview

The Arr Suite container (ID 113) runs Radarr for movies, Sonarr for TV, Prowlarr for indexer management, and FlareSolverr as a Prowlarr indexer proxy. The setup also connects Radarr to the qBittorrent download client. Bazarr is present in the configuration but is currently disabled in the Compose file.

## Disclaimer

The current settings are an example of how the Arr Suite can be configured.
Depending on your configuration, it may automatically download illegal or
unauthorized content. You are responsible for your configuration and should
check applicable local laws and regulations to determine what you may download.

## Deployment

Set `enabled: yes` for `arr` in the `deployments` list of `configure-proxmox.yml` to enable deployment:

```yml
- { name: arr, type: lxc, enabled: yes }
```

The `configure-proxmox.sh` script dispatches the deployment to:

- `ansible/variables/containers/arr-variables.yml`
- `ansible/playbooks/containers/arr-setup.yml`

The authoritative external and internal service ports are configured under `arr_services` in `arr-variables.yml`; external ports use the container ID as their prefix. Internal ports must match the ports the applications listen on.

After changing ports, apply the Arr configuration and redeploy its firewall. GetHomePage's service links are maintained manually: update its services configuration separately and redeploy it. The Compose generation and startup tasks in `arr-setup.yml` must be enabled to update the deployed Docker port mappings.

### Service configuration

Radarr and Sonarr require writable media shares. Configure indexers in Prowlarr and tag them for the applications they should sync to. Indexers using FlareSolverr must share a tag with its Prowlarr proxy.

The playbook currently configures the Prowlarr Sonarr connection; configure the Radarr connection manually. Other setup tasks are commented out and must be enabled when needed.

## Firewall

Enable the global firewall deployment with `deployFirewalls: yes` in `configure-proxmox.yml`, then set `deploy_arr_firewall: true` in `ansible/playbooks/proxmox/deploy-firewall.yml`.

The policy is defined in `ansible/playbooks/proxmox/firewalls/113_arr.yml`. It allows TCP access to the Radarr, Sonarr, and Prowlarr web interfaces from `ipset_control_devices`; the shared firewall template denies other inbound traffic by default.

| Service | Port variable | Access |
|---|---|---|
| Radarr | `arr_services.radarr.external_port` | Control devices |
| Sonarr | `arr_services.sonarr.external_port` | Control devices |
| Prowlarr | `arr_services.prowlarr.external_port` | Control devices |
| FlareSolverr | `arr_services.flaresolverr.external_port` | Not opened inbound; used by Prowlarr |

Bazarr is currently disabled and has no inbound firewall rule.

## Updates

- Enable `update_arr` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_arr: true
  ```
- The service update script is `ansible/playbooks/proxmox/updates/113_arr.yml`.
- Updates system packages, pulls and restarts the Arr Docker Compose services from `/var/lib/arr`, prunes unused Docker images, and reboots the container.
- See [updates.md](../updates.md) for how to run updates.
