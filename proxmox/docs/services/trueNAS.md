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

After installing TrueNAS, create its API key. Storage setup prompts privately for
the key if `nas_app_manager_api_key` is missing, and saves it to the ignored
`ansible/variables/secrets.yml`. Set it there beforehand for unattended runs.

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
