# Homelab - Infrastructure Management 🏠

A complete infrastructure-as-code homelab solution for managing networking, Proxmox containers, and VMs using Ansible and Terraform. Deploy and configure MikroTik routing and DHCP alongside media servers, backup solutions, and development environments with automated SSL certificates, SSH keys, and security hardening.

This is an overview of the documentation, see the [Other Documentation Resources](#-other-documentation-resources) section at the bottom for more detailed articles.

This project does not communicate with me or any other 3rd party, it doesn't capture or share any keys or private details. Feel free to run it and experiment with it knowing that if something fails you can always update and try again.

## ⚠️ Hardware-Specific Setup — Review Before Running

This repository is configured for my specific homelab hardware. **Do not start the deployment until you review and replace the hardware-specific values below.** Enabling a deployment with the wrong values can pass through unrelated disks or devices, allocate too many CPU resources, or fail during configuration.

### CPU and virtualization

- **Intel IOMMU is assumed.** [enable-passthrough.yml](proxmox/ansible/playbooks/proxmox/enable-passthrough.yml) adds `intel_iommu=on` to the Proxmox GRUB configuration. AMD hosts require the equivalent AMD IOMMU configuration and should not use this playbook unchanged.
- **AI CPU allocation is hardware-specific.** [ai-variables.yml](proxmox/ansible/variables/containers/ai-variables.yml) sets `container_cores: 12`. The AI setup selects that many cores with the highest reported clock speeds and pins the container to their cpuset. Verify that your Proxmox host has at least 12 available cores and adjust the count, memory, model context, and thread count for your CPU.
- Review `container_cores` and `vm_cores` in the other service variable files and adjust resource allocations for the host.

### TrueNAS disks and storage

- **TrueNAS only passes disks whose `/dev/disk/by-id` names match the configured search string.** [trueNAS-variables.yml](proxmox/ansible/variables/vms/trueNAS-variables.yml) currently uses `vm_disks_passthrough_search_string: "T-FORCE"`. Replace it with the identifying text for your intended disks, or set it to an empty string to disable automatic passthrough.
- Before re-running TrueNAS setup, review [trueNAS-setup.yml](proxmox/ansible/playbooks/vms/trueNAS-setup.yml). The passthrough task may attach matching disks to the VM again.
- Review the NAS settings in [nas-infrastructure.yml](proxmox/ansible/variables/nas-infrastructure.yml): NAS address, default pool name (`NAS`), thin-storage dataset, and accounts.
- Review Proxmox storage names and mount paths in [proxmox-infrastructure.yml](proxmox/ansible/variables/proxmox-infrastructure.yml), including `proxmox_storage_main`, `proxmox_thin_storage_name`, and the mount points.

### OpenRGB USB and motherboard integration

- OpenRGB passthrough is hardware-specific. [openrgb-variables.yml](proxmox/ansible/variables/containers/openrgb-variables.yml) identifies an ASUS AURA USB HID device and an Intel motherboard SMBus adapter:
  - `rgb_usb_vendor_id: "0b05"`
  - `rgb_usb_product_id: "19af"`
  - `rgb_usb_serial: "9876543210"`
  - `rgb_smbus_pci_address: "0000:00:1f.4"`
- Replace these values with the USB vendor ID, product ID, serial number, and SMBus PCI address reported by your motherboard and devices. If passthrough is not applicable, set `rgb_device_passthrough: false`.
- The current configuration uses the Intel SMBus adapter and the hidapi-hotplug libraries built for this setup. AMD or different Intel chipset detection may require changing the passthrough script and PCI address lookup.
- See [OpenRGB documentation](proxmox/docs/services/openrgb.md) before enabling this container.

### Network and fixed resource identities

- Review fixed VM and container MAC addresses, IP addresses, hostnames, VM/container IDs, storage names, and the Proxmox node name. Several values also reserve DHCP entries or become last-octet IP addresses.
- Review [proxmox-infrastructure.yml](proxmox/ansible/variables/proxmox-infrastructure.yml) and the service files under [proxmox/ansible/variables/](proxmox/ansible/variables/) before deployment. Do not assume the current `192.168.4.*` network, `pve1` node name, or generated resource IDs match your environment.

## 🚀 Quick Start Guide

### Prerequisites
- **Proxmox VE** 9.0+ with API access
- **Linux workstation** with following
   - Admin access (elevated account)
   - Ansible
   - Terraform
   - OpenSSL
   - Python 3 with PyYAML
- **Proxmox Keys**
   - An ssh key to connect to the server from the deployment machine
   - A Proxmox API token for provisioning resources

### Step 1: Configure Infrastructure Settings

Edit the main infrastructure configuration file:

```bash
nano proxmox/ansible/variables/proxmox-infrastructure.yml
```

**Update these settings for your environment**:
```yaml
# Your Proxmox server details
proxmox_server_ip: "YOUR_PROXMOX_IP"          # e.g., "192.168.1.100"

# Network configuration (match your home network)
proxmox_network_subnet: "YOUR_SUBNET"         # e.g., "192.168.1" (first 3 octects without CIDR)
proxmox_network_netmask: <int>                # e.g., 16 or 24 or any other valid mask
proxmox_network_gateway: "YOUR_GATEWAY"       # e.g., "192.168.1.1"
```

Store credentials separately in the ignored local secrets file:

```bash
cp -n proxmox/ansible/variables/secrets.example.yml proxmox/ansible/variables/secrets.yml
chmod 600 proxmox/ansible/variables/secrets.yml
```

Set `proxmox_api_token_id` and `proxmox_api_token_secret` there; they are required on every run. Set only the other credentials needed by the services you enable; see [Ansible secrets setup](proxmox/docs/ansible.md#secrets).

The following files are also important depending on the virtual resources you'll be deploying
   - `proxmox/ansible/variables/nas-infrastructure.yml`
   - `proxmox/ansible/variables/public-domain.yml`

### Step 2: Configure Service Settings

Edit the configuration for each service you want to deploy:
   - **Containers:** _proxmox/ansible/variables/containers_
   - **VMs**: _proxmox/ansible/variables/vms_

**Important settings to customize**:
- `container_id` and `vm_id`: Become the last octet of the IP address
- `container_default_user`: Your preferred username (will be created with sudo access)

### Step 3: Choose What to Deploy

Edit the deployment control file:

```bash
nano proxmox/configure-proxmox.yml
```

Set `enabled: yes` for the entries you want to run. The list is processed in order; arrange it to match your dependencies. For example:
```yaml
skipSilently: yes
deployFirewalls: no
deployments:
  - { name: pbs, type: lxc, enabled: yes }
  - { name: windscribe, type: vm, enabled: no }
  - { name: hass, type: vm, enabled: yes }
```

VM entries run their setup playbook after deployment. Existing custom workflows for monitoring, Home Assistant, mount points, and Plex retain their previous behavior; Plex deployment remains disabled. TrueNAS deployment now also runs its storage setup. The `mount_points` entry uses `type: task`. Old standalone deployment flags must be converted to list entries. List any credentials needed before deployment in `required_secrets`; see [Ansible secrets setup](proxmox/docs/ansible.md#secrets).

### Step 4: Run the Deployment

```bash
cd proxmox/
./configure-proxmox.sh
```

### What Happens During Installation

The script will perform these steps:

1. **System Update** (if enabled): Update your workstation packages
2. **SSL Certificate Generation**: Create and install SSL certificates for Proxmox and services
3. **SSH Key Generation**: Create and deploye SSH keys for passwordless access to virtual resources
4. **Ansible Installation**: (if enabled) Install Ansible and required collections
5. **Infrastructure Setup**: (if enabled) Configures Proxmox datacenter settings
6. **Virtual Resource Deployment**: Deploy selected containers and VMs using Terraform
7. **Service Configuration**: Install and configure services in virtual resources

### Expected Output

You should see output similar to:

```
Homelab Proxmox Configuration Script
====================================

Updating system packages...
✓ System update completed successfully

Generating SSL certificates...
✓ SSL certificates generated and installed

Creating SSH keys...
✓ SSH keys created and deployed

Installing Ansible...
✓ Ansible installation completed

Configuring Proxmox infrastructure...
✓ Infrastructure configuration completed

Deploying PBS container...
✓ Container 101 created successfully
✓ Proxmox Backup Server installed and configured

Deployment completed successfully!
Access your services at:
- Proxmox Backup Server: https://192.168.1.100:8007
```

### Step 5: Access Your Services

**SSH Access** (Ej. connecting to PBS server):
```bash
# SSH into PBS container (use your configured container_default_user or root)
ssh -i tmp/ssh_keys/pbs_id_ed25519 <container_default_user>@192.168.1.101
# OR use root for administrative access
ssh -i tmp/ssh_keys/pbs_id_ed25519 root@192.168.1.101
```

## 🌐 Networking

The networking automation currently configures a MikroTik RouterOS device through Ansible. It creates an SSH management key, generates the device inventory, validates the physical interface layout, configures bridges and interfaces, enables DHCP on configured WAN interfaces, and replaces the DHCP configuration for the bridge networks.

The Mikrotik setup is for the following scenario:
1. The router seats between the ISP box and your network
2. Your network only has access points (switches, wifi APs, etc) and no other router, it doesn't manage multiple NATting layers (it may work, but it's not supported)
3. The Mikrotik is the only router for the entire network
4. You have enough ports to separate vlans based on physycal ports (no support for RADIUS or any other device auth method)


### Networking Quick Start

1. Edit [network/mikrotik/ansible/variables/mikrotik-variables.yml](network/mikrotik/ansible/variables/mikrotik-variables.yml) with the router IP and management user.
2. Edit [network/mikrotik/ansible/variables/configure-mikrotik-variables.yml](network/mikrotik/ansible/variables/configure-mikrotik-variables.yml) with the management, WAN, bridge, address, DNS, and DHCP settings.
3. Set the deployment options in [network/mikrotik/configure-mikrotik.yml](network/mikrotik/configure-mikrotik.yml).
4. Run the networking deployment from the MikroTik directory:

```bash
cd network/mikrotik/
./configure-mikrotik.sh
```

The first run generates `tmp/ssh_keys/mikrotik_0_id_ed25519` and pauses for the public key to be uploaded and assigned to the management user on the router. Review the [MikroTik README](network/mikrotik/README.md) before running the playbook, especially the destructive bridge and DHCP behavior.

## 🎯 Supported Virtual Services

| Service | Type | Description | Port | VM/Container ID | Startup Order | Startup Delay (in s)|
|---------|------|-------------|------|----------------|----------------|---------------|
| **TrueNAS** | Virtual Machine | NAS Storage Server | 443 | 100 | 10 | 60 |
| **PBS** | Container | Proxmox Backup Server | 8007 | 101 | Onboot | - |
| **Monitor** | Container | Proxmox Hardware Monitoring | 3000,9090,9221 | 102 | Onboot | - |
| **Nginx** | Container | Proxy Server | - | 103 | Onboot | - |
| **Cloudflare** | Container | Cloudflare Tunnel | - | 104 | Onboot | - |
| **Windscribe** | Virtual Machine | Windscribe VPN Gateway | - | 106 | 15 | 60 |
| **OpenRGB** | Container | OpenRGB Server with Health Service | 5742,6742 | 108 | Onboot* | - |
| **GetHomepage** | Container | Services Monitor and Dashboards | 3000 | 109 | Onboot | - |
| **Home Assistant** | Virtual Machine | Home Assistant Server | 8123 | 110 | 15 | - |
| **Plex** | Container | Plex Media Server | 32400 | 111 | Onboot | - |
| **Torrents** | Container | QBitTorrent Client | 8443 | 112 | Onboot | - |
| **Arr Suite** | Container | Radarr, Sonarr, Prowlarr and FlareSolverr | 11300, 11301, 11350, 11351 | 113 | Onboot | - |
| **Paperless NGX** | Container | Paperless NGX Document Archive | 11401 | 114 | Onboot | - |
| **N8n** | Container | N8n Automation Service | 11501 | 115 | OnBoot | - |
| **Firefly III** | Container | Firefly III Personal Finance Manager | 11700 | 117 | Onboot | - |
| **AI** | Container | Local LLM Server (llama.cpp) | 11800 | 118 | Onboot | - |
| **Firefly Integrator** | Container | Card Email Transactions Processor and FireFly III Manual Transactions Portal | 11900 | 119 | Onboot | - |

* OpenRGB starts on boot but not by Proxmox, see the [OpenRGB](proxmox/docs/services/openrgb.md) documentation for more details.

**\*Boot Order**: Containers use Proxmox's boot order (`container_onboot: true`) rather than explicit startup sequencing. All containers are configured to start automatically on host boot.

## 📁 Project Structure

```
network/
├── mikrotik/
│   ├── configure-mikrotik.sh     # Main MikroTik deployment script
│   ├── configure-mikrotik.yml    # Deployment settings
│   ├── mikrotik-helpers.sh       # Ansible helper functions
│   ├── requirements.yml          # Ansible collection requirements
│   └── ansible/
│       ├── inventories/          # Generated host inventory
│       ├── playbooks/            # Router configuration playbooks
│       └── variables/            # Router and network settings
proxmox/
├── configure-proxmox.sh          # Main deployment script
├── configure-proxmox.yml         # Deployment settings
├── load-helper-functions.sh      # Helper functions
├── ansible/                      # Configuration management
│   ├── inventories/              # Host definitions
│   ├── playbooks/                # Automation playbooks
│   │   └── firewalls/            # Firewall playbooks
│   └── variables/                # Configuration files
├── terraform/                    # Infrastructure provisioning
│   ├── containers/               # Container definitions
│   └── vms/                      # Virtual machine definitions
└── tmp/                          # Temp folder for SSH keys, SSL certs and downloads
    ├── ssh_keys/                 # SSH keys generated during deployments
    └── ssl_scerts/               # SSL Certs generated during deployments
```

## 🔄 Jinja2 Template System

The system uses Jinja2 templates to generate Terraform configuration dynamically:

### Infrastructure Template (`templates/proxmox-infrastructure.tfvars.j2`)
``` jinja2
# Proxmox Infrastructure Configuration
# This file is generated from Ansible configuration
# Generated on {{ ansible_date_time.iso8601 }}

# Proxmox API Configuration
proxmox_api_url = "https://{{ proxmox_server_ip }}:{{ proxmox_server_port }}/api2/json"
proxmox_api_token_id = "{{ proxmox_api_token_id }}"
proxmox_api_token_secret = "{{ proxmox_api_token_secret }}"
proxmox_node = "{{ proxmox_node }}"

# Network Configuration
network_subnet = "{{ proxmox_network_subnet }}"
network_netmask = {{ proxmox_network_netmask }}
network_default_gateway = "{{ proxmox_network_gateway }}"
```

## 🔑 Advanced Access Options

### SSH Key Locations
- Container keys: `tmp/ssh_keys/{service_name}_id_ed25519`
- General Proxmox key: `tmp/ssh_keys/proxmox`

### SSL Certificates

SSL certificates are automatically generated and deployed to services. To trust them in your browser:

1. **Install the Root CA**: Import `tmp/ssl_certs/rootCA.crt` into your browser's certificate store
2. **Service certificates**: Located at `{service_home_path}/service.crt` and `service.key`
3. **Convert to PEM** (if needed):
   ```bash
   openssl x509 -in path/to/cert.crt -out path/to/cert.pem -outform PEM
   ```

## 📚 Other Documentation Resources

| Document | Purpose |
|----------|---------|
| [containers.md](proxmox/docs/containers.md) | How to add new container services |
| [vms.md](proxmox/docs/vms.md) | How to add new VM services |
| [firewalls.md](proxmox/docs/firewalls.md) | How to deploy Firewall rules for each container |
| [updates.md](proxmox/docs/updates.md) | How to update the host and each container |
| [troubleshooting.md](proxmox/docs/troubleshooting.md) | Common issues and solutions |
| [architecture.md](proxmox/docs/architecture.md) | System design and architecture |
| [ansible.md](proxmox/docs/ansible.md) | How the Ansible directory is structured |
| [terraform.md](proxmox/docs/terraform.md) | How the Terraform directory is structured |
| [MikroTik README](network/mikrotik/README.md) | MikroTik network configuration, variables, and deployment |

Additionally further documentation can be found at _docs/services_ for specific services documentation.

### Third Party Services Documentation

- **Proxmox Documentation**: https://pve.proxmox.com/pve-docs/
- **Ansible Documentation**: https://docs.ansible.com/
- **BPG Terraform Proxmox Provider**: https://registry.terraform.io/providers/bpg/proxmox/0.101.1/docs

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Test changes in a development environment
4. Update documentation as needed
5. Submit a pull request

## Extending the Repository Privately

An extension keeps environment-specific containers, VMs, and configuration in a separate directory while using this repository's deployment scripts and shared playbooks. It is not a standalone deployment. You can manage the extension as a separate private repository instead of maintaining a fork.

From the Homelab repository root, create an extension beside this checkout:

```bash
./proxmox/extend-repo.sh "my-extension"
```

The new directory is not a Git repository; initialize one separately if desired. It contains a copy of the `.gitignore`, overlay launchers, container and VM directories, `proxmox/configure-proxmox-extension.yml`, an extension secrets example, and firewall and update task directories and settings.

### Configure and run

1. Complete the [Homelab quick start](#-quick-start-guide), including the base infrastructure settings and `proxmox/ansible/variables/secrets.yml`.
2. In the extension directory, add your service variables and setup playbooks, then add and enable deployment entries in `proxmox/configure-proxmox-extension.yml`. Matching extension entries replace base entries; extension deployments run after the remaining base entries. See [containers.md](proxmox/docs/containers.md) and [vms.md](proxmox/docs/vms.md).
3. If the extension needs secrets, create its ignored local file from the extension directory:

   ```bash
   cp -n proxmox/ansible/variables/secrets-extension.example.yml proxmox/ansible/variables/secrets-extension.yml
   chmod 600 proxmox/ansible/variables/secrets-extension.yml
   ```

   Add the required values to the copy, never to the example or Git. The extension file is optional; when present, its values take precedence over matching base secrets. See [Ansible secrets](proxmox/docs/ansible.md#secrets) for `required_secrets` and `unless_enabled`.
4. To add update or firewall tasks, use the extension's `updates-extension/` and `firewalls-extension/` directories and their settings files. The base playbooks load them when present and continue to work without them. Enable the individual flags and the overall `updateContainers` or `deployFirewalls` setting to run them. See [updates.md](proxmox/docs/updates.md) and [firewalls.md](proxmox/docs/firewalls.md).
5. From the extension directory, mount the overlay and run the deployment from the **printed merged path**:

   ```bash
   ./overlay.sh
   cd /path/printed/by/overlay/proxmox
   ./configure-proxmox.sh
   ```

   The launchers record the base checkout's path when generated. If it moves, update `public_repository` in both launchers before mounting. Mounting requires Linux OverlayFS and elevated privileges; non-root runs use `sudo -A` and need an askpass program.
6. Leave the merged directory and run `./overlay-unmount.sh` from the extension directory when finished. Unmounting does not remove overlay data.

### Mounted filesystem behavior

The merged view reads from the extension first, then the base checkout for paths not supplied by the extension. Writes through the merged view go to a separate writable layer in the sibling `<extension>.overlay/upper` directory, not directly to either checkout. Those writes persist across unmounts and can mask later changes to the same paths in the checkouts. Generated files may also live there.

To make changes that should be version-controlled, unmount first, edit the appropriate checkout directly, then remount. Review and preserve any needed data in the overlay state before removing it. Do not assume changes made in the merged view are tracked by either repository.

Extension contracts are intended to remain compatible where possible, but may change as Homelab evolves.

## 📄 License

The software is free for non-commercial use. Carefully read [LICENSE.MD](LICENSE.md)

The solution is provided as is, I make no claims to security or industry best practices. This project started as my own Homelab solution and I just wanted to share it with the world.

## AI Disclaimer

This repository is co-authored with the assistance of AI.
