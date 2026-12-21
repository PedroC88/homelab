# trueNAS

## 🎯 Overview

TrueNAS is a virtual machine deployment that provides network-attached storage, SMB shares, and S3-compatible endpoints as the core data layer for homelab services. URL: https://www.truenas.com/

## 🚀 Deployment

### Service

- Set `enabled: yes` for `trueNAS` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: trueNAS, type: vm, enabled: yes }
   ```

- `ansible/variables/vms/trueNAS-variables.yml`
- `ansible/playbooks/vms/trueNAS-setup.yml`

The `trueNAS` entry deploys the VM and then runs storage setup. Before starting,
configure `nas_default_pool` and `nas_server_ip` in
`ansible/variables/nas-infrastructure.yml`; changes made during the setup pause
are not reloaded. The playbook pauses for manual installation, SSH setup, and
other prerequisites. Enable TrueNAS SSH and add the generated
`tmp/ssh_keys/trueNAS_id_ed25519.pub` public key to the `vm_root_user` account.
The setup uses the generated VM inventory and its corresponding private key.
For other playbooks that use `ansible/inventories/nas-inventory.ini`, ensure
that inventory points to the same NAS, user, and private key before starting.

Remove the former `truenas_storage` entry from extension configurations and
replace any `unless_enabled: truenas_storage` secret conditions with
`unless_enabled: trueNAS`.

Re-running `trueNAS` also re-runs storage setup, including configured disk
passthrough. The passthrough task can attach matching disks again; review the
VM configuration before re-running it.

Create the TrueNAS API key after installation. Storage setup prompts privately
for it if `nas_app_manager_api_key` is missing and saves it to the ignored
`ansible/variables/secrets.yml`. The manual installation and confirmation still
require an interactive run.

With `vm_generate_ssl_certificate: true`, VM deployment generates `trueNAS.crt`
and `trueNAS.key` in `tmp/ssl_certs/` if neither exists, using the existing root
CA. Enable `generateProxmoxSslCert` first if the root CA has not been generated.
Existing pairs are preserved; an incomplete pair stops deployment. Import and
test the certificate and key manually in TrueNAS.

### Firewall
- Enable deploy_nas_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_nas_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/nas.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "443,15101"

- Source: "+ipset_charter_nextcloud"
  Protocol: "tcp"
  Port: "15102"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "443,15101,15102"

- Source: "+ipset_home_network"
  Protocol: "tcp"
  Port: "445"
```
