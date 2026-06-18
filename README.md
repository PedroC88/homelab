# Homelab - Proxmox Container Management 🏠

A complete infrastructure-as-code solution for managing Proxmox containers and VMs using Ansible and Terraform. Deploy media servers, backup solutions, and development environments with automated SSL certificates, SSH keys, and security hardening.

## ⚠️ Important Considerations Before Using the Project

### Prerequisites

Be sure to install
- ansible
- terraform
- openssl

### 🔄 TrueNAS Deployment Strategy

TrueNAS requires manual installation and configuration as they don't provide an unattended installer. Follow this two-phase deployment approach:

**Phase 1: TrueNAS Setup**
1. Configure `configure-proxmox.yml` with:
   ```yaml
   # ...: yes                               # Deploy everything before TrueNAS
   deployTrueNasVM: yes                     # Deploy TrueNAS VM
   deployProxmoxBackupServerContainer: no   # Skip all other services
   # ...: no
   ```
2. Run `./configure-proxmox.sh` to create the TrueNAS VM
3. **Manually install TrueNAS** using the Proxmox web interface
4. **Configure storage pools, datasets, shares and permissions** for your services using the TrueNAS web interface

**Pase 2: Setup other VMs (optional)**<br>
Regular VMs, such as Ubuntu or Debian, do not have unattended installers. If you'll be using any of these, be sure to also install it after (or together with) TrueNAS, before deploying dependent services.

**Phase 3: Services Deployment**
1. Update `configure-proxmox.yml` to enable desired services:
   ```yaml
   # ...: no                                # Skyp everything before TrueNAS
   deployTrueNasVM: no                      # Already deployed
   deployProxmoxBackupServerContainer: yes  # Now enable services
   # ...: yes
   ```
2. Run `./configure-proxmox.sh` again to deploy remaining services

### 🔐 Security Considerations

After deployment completion, **immediately secure your certificates and keys**:

- **SSL CA Certificate**: Move `tmp/ssl_certs/rootCA.crt` and `tmp/ssl_certs/rootCA.key` to a secure, encrypted location
- **SSH Keys**: Move all keys from `tmp/ssh_keys/` to a secure backup location
- **Keep backups**: These certificates and keys are required for ongoing system management
- **Access Control**: Ensure only trusted people have access to these security files

⚠️ **Warning**: Loss of these certificates or SSH keys will require regeneration and redeployment of security components.

## 🚀 Quick Start Guide

### Prerequisites
- **Proxmox VE** 9.0+ with API access
- **Linux workstation** (Ubuntu/Debian recommended)
- **Network access** to Proxmox server
- **Sudo privileges** on workstation

### Step 1: Configure Infrastructure Settings

Edit the main infrastructure configuration file:

```bash
nano proxmox/ansible/variables/proxmox-infrastructure.yml
```

**Update these settings for your environment**:
```yaml
# Your Proxmox server details
proxmox_server_ip: "YOUR_PROXMOX_IP"          # e.g., "192.168.1.100"
proxmox_api_token_id: "root@pam!ansible"      # API token from Proxmox
proxmox_api_token_secret: "YOUR_API_TOKEN"    # API token secret

# Network configuration (match your home network)
proxmox_network_subnet: "YOUR_SUBNET"         # e.g., "192.168.1" (without CIDR)
proxmox_network_gateway: "YOUR_GATEWAY"       # e.g., "192.168.1.1"
```

### Step 2: Configure Service Settings

Edit the configuration for each service you want to deploy:

**For containers** (Proxmox Backup Server, etc.):
```bash
nano proxmox/ansible/variables/containers/proxmox-backup-variables.yml
```

**Important settings to customize**:
- `container_id`: Becomes the last octet of IP address
- `container_default_user`: Your preferred username (will be created with sudo access)

**For VMs** (TrueNAS, Home Assistant):
```bash
nano proxmox/ansible/variables/vms/trueNAS-variables.yml
```

**Important**: The `container_id` or `vm_id` becomes the last octet of the IP address:
- Container ID `114` → IP address `192.168.1.114` (if subnet is `192.168.1`)
- VM ID `200` → IP address `192.168.1.200`

### Step 3: Choose What to Deploy

Edit the deployment control file:

```bash
nano proxmox/configure-proxmox.yml
```

**Set only the services you want to `yes`** (see Considerations section above for TrueNAS strategy):
```yaml
# ...: yes
deployTrueNasVM: yes                    # Start with TrueNAS first
deployProxmoxBackupServerContainer: no  # Enable in Phase 2
# ...: no
```

### Step 4: Run the Deployment

```bash
cd proxmox/
./configure-proxmox.sh
```

The script will automatically:
- Generate SSL certificates for Proxmox and services
- Create and deploy SSH keys for passwordless access
- Install Ansible and dependencies
- Deploy selected containers/VMs using Terraform
- Configure application services

### Step 5: Access Your Services

**SSH Access**:
```bash
# SSH into PBS container (use your configured container_default_user or root)
ssh <container_default_user>@192.168.1.101 -i tmp/ssh_keys/pbs_id_ed25519
# OR use root for administrative access
ssh root@192.168.1.101 -i tmp/ssh_keys/pbs_id_ed25519
```

**Service URLs**:
- **Proxmox Backup Server**: `https://192.168.1.101:8007`
- **TrueNAS**: `http://192.168.1.200`
- **Home Assistant**: `http://192.168.1.201:8123`

*Replace `192.168.1` with your actual network subnet.*

## ✨ Key Features

- **🔧 Hybrid Infrastructure Management**: Ansible + Terraform for robust deployment
- **🔐 Advanced Security**: SSL certificates, SSH keys, user namespace mapping (idmap)
- **🚀 Service Automation**: Automated PBS setup with secure integration
- **📊 Infrastructure as Code**: Version-controlled, reproducible deployments
- **🛡️ Unprivileged Containers**: Enhanced security with proper permission management
- **🔄 State Management**: Terraform state tracking with rollback capabilities
- **🔒 Secure PBS Integration**: Automatic SSL fingerprint detection and password prompts

## 🎯 Supported Services

| Service | Type | Description | Port | VM/Container ID | Startup Order | Startup Delay |
|---------|------|-------------|------|----------------|----------------|---------------|
| **TrueNAS** | Virtual Machine | Storage Server | 80 | 100 | 25 | 60s |
| **PBS** | Container | Backup Server | 8007 | 101 | -> 50 | - |
| **Monitor** | Container | Hardware Monitoring | 3000/9090 | 102 | -> 10 | - |
| **OpenVPN** | Virtual Machine | VPN Server | 1194 | 106 | 25 | 30s |
| **Plex** | Container | Media Server | 32400 | 111 | -> 50 | - |
| **Torrents** | Container | Media Acquisition | 8080 | 112 | -> 50 | - |
| **Home Assistant** | Virtual Machine | Home Automation | 8123 | 110 | 10 | 0s |

**\*Boot Order**: Containers use Proxmox's boot order (`container_onboot: true`) rather than explicit startup sequencing. All containers are configured to start automatically on host boot.

## 📁 Project Structure

```
proxmox/
├── configure-proxmox.sh          # Main deployment script
├── configure-proxmox.yml         # Deployment settings
├── load-helper-functions.sh      # Helper functions
├── ansible/                      # Configuration management
│   ├── inventories/              # Host definitions
│   ├── playbooks/                # Automation playbooks
│   └── variables/                # Configuration files
└── terraform/                    # Infrastructure provisioning
    ├── containers/               # Container definitions
    └── vms/                      # Virtual machine definitions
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

## 📚 Documentation

| Document | Purpose |
|----------|---------|
| [GETTING_STARTED.md](proxmox/docs/GETTING_STARTED.md) | Step-by-step setup guide |
| [CONFIGURATION.md](proxmox/docs/CONFIGURATION.md) | Complete configuration reference |
| [ARCHITECTURE.md](proxmox/docs/ARCHITECTURE.md) | System design and architecture |
| [TROUBLESHOOTING.md](proxmox/docs/TROUBLESHOOTING.md) | Common issues and solutions |
| [proxmox/README.md](proxmox/README.md) | Proxmox-specific documentation |

## 🔧 Manual Operations

**Deploy specific container**:
```bash
ansible-playbook ansible/playbooks/containers/install-container.yml \
  -e "@ansible/variables/containers/proxmox-backup-variables.yml"
```

**Configure service only**:
```bash
ansible-playbook ansible/playbooks/containers/proxmox-backup-setup.yml \
  -e "@ansible/variables/containers/proxmox-backup-variables.yml"
```

## 🛠️ Requirements

- **Proxmox VE** 8.0+ with API access
- **Linux workstation** (Ubuntu/Debian recommended)
- **Network access** to Proxmox server
- **Sudo privileges** on workstation

## 🔒 Security Features

- **Unprivileged containers** with user namespace mapping
- **SSL certificate** generation and installation
- **SSH key** automation with proper permissions
- **Service isolation** with dedicated users
- **API token** authentication (no root passwords)

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Test changes in a development environment
4. Update documentation as needed
5. Submit a pull request

## 📄 License

This project is open source. See individual files for specific licensing information.

---

**Need help?** Check the [TROUBLESHOOTING.md](proxmox/docs/TROUBLESHOOTING.md) guide or review the detailed documentation in the links above.
