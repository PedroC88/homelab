# chartin_sites

## 🎯 Overview

Chartin Sites is a containerized web hosting service used to publish and maintain Chartin websites and lightweight web applications behind your homelab proxy stack. URL: https://corredorescharter.com/

The container also hosts Umami at `analytics.corredorescharter.com`. The
hostname, public proxy port, and pinned Umami image are configured in
`ansible/variables/containers/chartin_sites-variables.yml`.

The setup generates and reuses separate certificates for the website
(`corredorescharter.com` and `www.corredorescharter.com`) and Umami
(`analytics.corredorescharter.com`) under `tmp/ssl_certs/`. Caddy and
Nginx receive the matching site certificate. An existing certificate is
preserved; deployment fails if it does not cover the configured site.

## 🚀 Deployment

### Service

- Set `enabled: yes` for `chartin_sites` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: chartin_sites, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/chartin_sites-variables.yml`
- `ansible/playbooks/containers/chartin_sites-setup.yml`

Set `corredores_charter_git_token` in the ignored
`ansible/variables/secrets.yml` to a GitHub token with read access to the
website repository. Create that file from `secrets.example.yml` if needed.
The deployment and website update tasks require it; direct playbook runs must
load the file with `-e @ansible/variables/secrets.yml`.

The token is also stored in a root-only credential file inside container 150
for Git operations. Updating the website refreshes that file from the local
secrets file and removes credentials from the Git remote URL. Revoke any
previously committed token; moving it does not remove it from Git history.

### Firewall
- Enable deploy_websites_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_websites_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/150_chartin_sites.yml`
- Also enable `deploy_proxies_firewall` to allow the Cloudflare tunnel to
  reach the Umami port on Nginx.

### Umami

The setup playbook installs Docker Compose and runs Umami with PostgreSQL.
Umami listens only on the container's loopback interface; Caddy and Nginx
proxy it on TCP port `15050`. PostgreSQL data is stored in the Compose
volume `umami_umami-db-data`. Back up this volume and
`/var/lib/chartin_sites/umami/.env`
together; the latter contains persistent database, application, and 2FA
secrets. Redeploying the LXC without restoring them loses the analytics data
and credentials.

Before exposing the service publicly, forward local port 3000 over SSH to
port 3000 on container 150's loopback interface, for example
`ssh -L 3000:127.0.0.1:3000 root@<container-150-ip>`. Visit `http://localhost:3000`,
sign in with Umami's initial `admin` / `umami` credentials, and change the
password immediately. Then configure the remotely managed
Cloudflare tunnel with a public hostname for
`analytics.corredorescharter.com` pointing to the Nginx container over HTTPS
on port `15050`. Configure the tunnel to trust the homelab origin CA and use
`analytics.corredorescharter.com` as the origin server name.

Register the website in Umami and add its tracking script to the website
separately; this deployment does not modify the website.

## Networking

```yml
- Source: "+ipset_services_proxy"
  Protocol: "tcp"
  Port: "15001,15050"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "15001"

- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "15001"
```

## 🔄 Updates

- Enable `update_chartin_sites` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_chartin_sites: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/150_chartin_sites.yml`
- Updates the system packages, pulls the site repositories inside the container, restarts Caddy, then reboots the container.
- Restores traversal permissions on website directories after the Git pull,
  excluding the Git metadata directory.
- Umami is pinned separately: update `umami_image` and rerun the setup playbook
  to deploy a newer release. Back up the database before upgrading.
- See [updates.md](../updates.md) for how to run updates
