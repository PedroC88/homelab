# openrgb

## 🎯 Overview

OpenRGB is a containerized lighting-control service that centralizes RGB device management for supported hardware and enables consistent effects across your environment. URL: https://openrgb.org/

## 🚀 Deployment

### Service

- Set deployOpenRGBContainer in `configure-proxmox.yml`
   ``` yml
   deployOpenRGBContainer: yes
   ```

- `ansible/variables/containers/openrgb-variables.yml`
- `ansible/playbooks/containers/openrgb-setup.yml`

### Hardware passthrough and startup

When `rgb_device_passthrough` is enabled, the Proxmox host detects the configured ASUS AURA USB HID device and Intel SMBus adapter by hardware identity at startup. It updates the LXC device mappings before starting the container, so changing Linux device numbers do not break passthrough.

- Set `rgb_usb_vendor_id`, `rgb_usb_product_id`, and `rgb_usb_serial` to identify exactly one USB HID device.
- Set `rgb_smbus_pci_address` to the PCI address of the host SMBus adapter.
- The matching values must identify exactly one device of each type; startup fails explicitly if either lookup is ambiguous or missing.
- The playbook installs and enables `openrgb-<container_id>.service`, ordered before `pve-guests.service`. Keep `container_onboot: false` so Proxmox does not start the LXC before its devices are mapped.
- The service is restarted during deployment to refresh device mappings and start the LXC. Do not add a separate `pct start` step for this container.

### Firewall
- Enable deploy_openrgb_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_openrgb_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/openrgb.yml`

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "6742"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "5742"
```

## 🔄 Updates

- Enable `update_openrgb` in `ansible/playbooks/proxmox/update-services.yml`:
  ```yml
  update_openrgb: true
  ```
- Individual update task: `ansible/playbooks/proxmox/updates/108_openrgb.yml`
- Downloads the latest OpenRGB release (and the `hidapi-hotplug` libraries it depends on) inside the container, installs it, then reboots the container.
- See [updates.md](../updates.md) for how to run updates
