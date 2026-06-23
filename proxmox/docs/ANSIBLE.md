# Ansible Configuration Management 📋

This directory contains the Ansible configuration management components of the Homelab system. Ansible handles configuration generation, service installation, and ongoing management of the Proxmox infrastructure and containers.

## 🎯 Purpose

The Ansible configuration serves as the control layer that:

- **Manages configuration templates and variables** with dynamic generation
- **Generates Terraform configuration files** from templates using Jinja2
- **Orchestrates container deployment and setup** with proper sequencing
- **Handles SSL certificates and SSH key management** with error resilience
- **Configures container services** with automated installation and setup
- **Provides idempotent operations** that can be safely run multiple times

## 📁 Directory Structure

```
ansible/
├── ansible.cfg                       # Ansible configuration
├── inventories/                      # Host and group definitions
│   ├── proxmox-inventory.ini            # Main inventory file
│   └── containers/                   # Container-specific inventories
│       ├── airvpn-inventory.ini      # AirVPN container hosts
│       ├── openvpn-inventory.ini     # OpenVPN container hosts
│       ├── proxmox-backup-inventory.ini # Backup server hosts
│       ├── ssltest-inventory.ini     # SSL testing hosts
│       ├── tests-inventory.ini       # Test environment hosts
│       └── torrents-inventory.ini    # qBittorrent hosts
├── playbooks/                       # Automation playbooks
│   ├── containers/                   # Container-specific playbooks
│   │   ├── configure-container-ssh.yml # SSH setup for containers
│   │   ├── install-container.yml     # Container deployment
│   │   ├── openvpn-setup.yml        # OpenVPN configuration
│   │   ├── plex-setup.yml           # Plex Media Server setup
│   │   ├── proxmox-backup-setup.yml # Backup server setup
│   │   ├── torrents-setup.yml       # qBittorrent setup
│   │   └── support-files/           # Supporting files and scripts
│   ├── proxmox/                     # Proxmox server configuration
│   │   ├── configure-mount-points.yml # NAS mount configuration
│   │   ├── configure-permissions.yml  # Permission management
│   │   ├── configure-storage.yml     # Storage configuration
│   │   ├── enable-passthrough.yml    # GPU/device passthrough
│   │   └── update-hosts.yml          # Host file management
│   └── vms/                         # Virtual machine playbooks
│       ├── install-virtual-machine.yml # VM deployment
│       └── trueNAS-setup.yml        # TrueNAS configuration
└── variables/                       # Configuration variables
    ├── proxmox-infrastructure.yml    # Core infrastructure config
    ├── requirements.yml              # Ansible requirements
    ├── source-code-variables.yml     # Auto-generated paths
    ├── user-account.yml              # User configuration
    ├── containers/                   # Container configurations
    │   ├── openvpn-variables.yml     # OpenVPN settings
    │   ├── plex-variables.yml        # Plex settings
    │   ├── proxmox-backup-variables.yml # Backup server settings
    │   └── torrents-variables.yml    # qBittorrent settings
    ├── security/                     # Security configurations
    │   └── user-account.yml          # Security user settings
    ├── templates/                    # Jinja2 templates
    │   ├── container-config.tfvars.j2   # Container Terraform template
    │   └── proxmox-infrastructure.tfvars.j2 # Infrastructure template
    └── vms/                          # Virtual machine configurations
        └── trueNAS-variables.yml     # TrueNAS VM settings
```

## 🔧 Configuration Files

### Infrastructure Configuration

**File**: `variables/proxmox-infrastructure.yml`

Contains core infrastructure settings:

```yaml
# Proxmox Server Configuration
proxmox_server_ip: "192.168.1.100"
proxmox_server_port: "8006"
proxmox_node: "proxmox"

# API Configuration
proxmox_api_token_id: "root@pam!ansible"
proxmox_api_token_secret: "your-token-secret"

# Network Configuration
proxmox_network_subnet: "192.168.1"
proxmox_network_netmask: "24"
proxmox_network_gateway: "192.168.1.1"

# Storage Configuration
proxmox_storage_main: "local"
proxmox_storage_node: "m2-thin-pool"
```

### Container Configurations

Each container has its own configuration file in `variables/containers/`:

#### Proxmox Backup Server (`proxmox-backup-variables.yml`)
```yaml
container_id: 114
container_type: "proxmox-backup"
container_hostname: "backup.local"
container_memory: 4096
container_cores: 2
container_storage_size: 8
container_default_user: "your_username"
container_default_user_group: "backup"
container_default_user_home_path: "/var/lib/proxmox-backup"
```

### Ansible Configuration

**File**: `ansible.cfg`

```ini
[defaults]
host_key_checking = False
timeout = 30
gathering = smart
fact_caching = memory
retry_files_enabled = False

[inventory]
enable_plugins = ini

[ssh_connection]
ssh_args = -o ControlMaster=auto -o ControlPersist=60s
pipelining = True
```

## 📚 Playbook Reference

### Container Playbooks

#### `install-container.yml`
**Purpose**: Deploy container infrastructure using Terraform

**Key Tasks**:
- Generate Terraform configuration from templates
- Validate configuration syntax
- Apply Terraform to create container
- Configure user namespace mapping (idmap)
- Set up basic container structure

**Usage**:
```bash
ansible-playbook playbooks/containers/install-container.yml \
  -e "@variables/containers/plex-variables.yml"
```

#### `plex-setup.yml`
**Purpose**: Configure Plex Media Server in container

**Key Tasks**:
- Update container packages
- Install Plex Media Server
- Create plex user and group
- Configure systemd service
- Set up proper permissions
- Enable and start service

**Features**:
- Automatic repository configuration
- Service user creation with proper home directory
- Systemd service management
- Permission handling for media access

#### `torrents-setup.yml`
**Purpose**: Configure qBittorrent torrent client

**Key Tasks**:
- Install qBittorrent-nox (headless version)
- Create qbittorrent service user
- Configure systemd service
- Set up web UI access
- Handle license acceptance

**Features**:
- Automated license acceptance with timeout
- Web UI configuration for remote access
- Service isolation with dedicated user
- Download directory setup

#### `openvpn-setup.yml`
**Purpose**: Configure OpenVPN server

**Key Tasks**:
- Install OpenVPN and Easy-RSA
- Generate Certificate Authority (CA)
- Create server certificates
- Configure OpenVPN server
- Set up client certificate generation

**Features**:
- PKI infrastructure setup
- Server configuration with security hardening
- Client certificate management
- Network routing configuration

#### `proxmox-backup-setup.yml`
**Purpose**: Configure Proxmox Backup Server

**Key Tasks**:
- Configure Proxmox Backup Server repositories
- Install PBS packages
- Set up backup user and permissions
- Configure SSL certificates
- Create datastore configuration
- Start backup services

**Features**:
- Repository management (no-subscription)
- SSL certificate integration
- Datastore configuration for NAS mounts
- Service startup and health checks

### Proxmox Server Playbooks

#### `configure-mount-points.yml`
**Purpose**: Configure NAS mounts on Proxmox host

**Key Tasks**:
- Create SMB credentials
- Configure fstab entries
- Create mount directories
- Mount NAS shares
- Configure container mount points

#### `configure-storage.yml`
**Purpose**: Configure Proxmox storage settings

**Key Tasks**:
- Configure storage pools
- Set up backup storage
- Configure template storage
- Optimize storage settings

#### `enable-passthrough.yml`
**Purpose**: Enable GPU and device passthrough

**Key Tasks**:
- Configure IOMMU groups
- Enable GPU passthrough
- Configure device permissions
- Update GRUB configuration

### VM Playbooks

#### `install-virtual-machine.yml`
**Purpose**: Deploy virtual machines using Terraform

**Key Tasks**:
- Generate VM Terraform configuration
- Apply VM infrastructure
- Configure VM settings
- Set up network configuration

## 🔄 Template System

### Jinja2 Templates

The system uses Jinja2 templates to generate Terraform configuration dynamically:

#### Infrastructure Template (`templates/proxmox-infrastructure.tfvars.j2`)
```terraform
# Auto-generated Proxmox infrastructure configuration
# Generated on {{ ansible_date_time.iso8601 }}

proxmox_api_url = "https://{{ proxmox_server_ip }}:{{ proxmox_server_port }}/api2/json"
proxmox_api_token_id = "{{ proxmox_api_token_id }}"
proxmox_api_token_secret = "{{ proxmox_api_token_secret }}"
proxmox_node = "{{ proxmox_node }}"

network_subnet = "{{ proxmox_network_subnet }}"
network_netmask = {{ proxmox_network_netmask }}
network_gateway = "{{ proxmox_network_gateway }}"
```

#### Container Template (`templates/container-config.tfvars.j2`)
```terraform
# Container configuration for {{ container_type }}
# Generated on {{ ansible_date_time.iso8601 }}

container_id = {{ container_id }}
container_hostname = "{{ container_hostname }}"
container_memory = {{ container_memory }}
container_cores = {{ container_cores }}
container_storage_size = {{ container_storage_size }}

# Network configuration
container_ip = "{{ proxmox_network_subnet }}.{{ container_id }}"
container_gateway = "{{ proxmox_network_gateway }}"
```

### Template Processing

Templates are processed automatically during deployment:

1. **Variable Collection**: Gather variables from configuration files
2. **Template Rendering**: Process Jinja2 templates with variables
3. **File Generation**: Create Terraform .tfvars files
4. **Validation**: Verify generated configuration syntax
5. **Deployment**: Apply generated configuration

## 🔒 Security Management

### SSH Key Management

Ansible handles SSH key generation and deployment:

#### Key Generation
- Uses ED25519 algorithm for modern security
- Generates unique keys per service
- Proper file permissions (600 for private, 644 for public)
- Automatic key deployment to target hosts

#### Key Deployment
```yaml
- name: Copy SSH public key to container
  ansible.builtin.copy:
    src: "{{ ssh_keys_path }}/{{ container_type }}_id_ed25519.pub"
    dest: "{{ container_default_user_home_path }}/.ssh/authorized_keys"
    owner: "{{ container_default_user }}"
    group: "{{ container_default_user_group }}"
    mode: '0600'
```

### SSL Certificate Management

#### Certificate Generation
- Self-signed root CA creation
- Service-specific certificate generation
- Proper certificate validation
- Browser-compatible formats

#### Certificate Deployment
```yaml
- name: Generate SSL certificate for service
  community.crypto.x509_certificate:
    path: "{{ cert_path }}/{{ service_name }}.crt"
    privatekey_path: "{{ cert_path }}/{{ service_name }}.key"
    csr_path: "{{ cert_path }}/{{ service_name }}.csr"
    provider: selfsigned
```

### User Management

#### Service Users
Each service runs under a dedicated user account:

```yaml
- name: Create service user
  ansible.builtin.user:
    name: "{{ service_user }}"
    group: "{{ service_group }}"
    home: "{{ service_home }}"
    shell: /bin/bash
    create_home: yes
    system: yes
```

#### Permission Management
```yaml
- name: Set service directory permissions
  ansible.builtin.file:
    path: "{{ service_directory }}"
    owner: "{{ service_user }}"
    group: "{{ service_group }}"
    mode: '0755'
    recurse: yes
```

## 🛠️ Usage Examples

### Basic Operations

#### Deploy Container Infrastructure
```bash
# Deploy Proxmox Backup Server container infrastructure only
ansible-playbook playbooks/containers/install-container.yml \
  -e "@variables/containers/proxmox-backup-variables.yml"

# Deploy with custom settings
ansible-playbook playbooks/containers/install-container.yml \
  -e "@variables/containers/proxmox-backup-variables.yml" \
  -e "container_memory=8192"
```

#### Configure Services
```bash
# Configure Proxmox Backup Server
ansible-playbook playbooks/containers/proxmox-backup-setup.yml \
  -e "@variables/containers/proxmox-backup-variables.yml"
```

#### Proxmox Configuration
```bash
# Configure NAS mount points
ansible-playbook playbooks/proxmox/configure-mount-points.yml \
  -e "@variables/proxmox-infrastructure.yml"

# Configure storage
ansible-playbook playbooks/proxmox/configure-storage.yml \
  -e "@variables/proxmox-infrastructure.yml"
```

### Advanced Operations

#### Multiple Container Deployment
```bash
# Deploy multiple containers
for service in proxmox-backup; do
  ansible-playbook playbooks/containers/install-container.yml \
    -e "@variables/containers/${service}-variables.yml"
done
```

#### Selective Configuration
```bash
# Configure only SSH for containers
ansible-playbook playbooks/containers/configure-container-ssh.yml \
  -e "@variables/containers/proxmox-backup-variables.yml"
```

#### Custom Inventory
```bash
# Use specific inventory
ansible-playbook -i inventories/containers/proxmox-backup-inventory.ini \
  playbooks/containers/proxmox-backup-setup.yml
```

## 🔍 Debugging and Troubleshooting

### Ansible Debugging

#### Verbose Output
```bash
# Enable verbose output
ansible-playbook -vvv playbooks/containers/proxmox-backup-setup.yml \
  -e "@variables/containers/proxmox-backup-variables.yml"
```

#### Debug Tasks
```yaml
- name: Debug variable values
  ansible.builtin.debug:
    var: container_hostname

- name: Debug template output
  ansible.builtin.debug:
    msg: "Generated IP: {{ proxmox_network_subnet }}.{{ container_id }}"
```

#### Task Validation
```bash
# Check playbook syntax
ansible-playbook --syntax-check playbooks/containers/proxmox-backup-setup.yml

# List tasks
ansible-playbook --list-tasks playbooks/containers/proxmox-backup-setup.yml

# List hosts
ansible-playbook --list-hosts playbooks/containers/proxmox-backup-setup.yml
```

### Common Issues

#### Connection Problems
```bash
# Test connectivity
ansible all -i inventories/proxmox-inventory.ini -m ping

# Check SSH access
ansible all -i inventories/proxmox-inventory.ini -m command -a "hostname"
```

#### Variable Issues
```bash
# Validate variables
ansible-playbook playbooks/containers/proxmox-backup-setup.yml \
  -e "@variables/containers/proxmox-backup-variables.yml" \
  --check

# Show facts
ansible all -i inventories/proxmox-inventory.ini -m setup
```

#### Template Generation
```bash
# Test template rendering
ansible-playbook playbooks/generate-terraform-config.yml \
  -e "@variables/proxmox-infrastructure.yml" \
  --check
```

## 📊 Performance and Best Practices

### Ansible Optimization

#### Efficient Task Design
- Use `changed_when` to control change detection
- Implement proper error handling with `failed_when`
- Use `tags` for selective execution
- Leverage `ansible.builtin.include_vars` for dynamic variables

#### Connection Optimization
```ini
# ansible.cfg optimizations
[ssh_connection]
ssh_args = -o ControlMaster=auto -o ControlPersist=60s
pipelining = True
```

### Security Best Practices

#### Variable Protection
- Use Ansible Vault for sensitive data
- Keep API tokens in secure variables
- Use proper file permissions for SSH keys
- Implement secret rotation procedures

#### Access Control
- Use dedicated service accounts
- Implement least privilege principle
- Regular security audits
- Monitor access logs

## 🔄 Maintenance and Updates

### Regular Maintenance

#### Update Ansible Collections
```bash
# Update all collections
ansible-galaxy collection install -r variables/requirements.yml --upgrade

# Check collection versions
ansible-galaxy collection list
```

#### Configuration Validation
```bash
# Validate all playbooks
find playbooks/ -name "*.yml" -exec ansible-playbook --syntax-check {} \;

# Test inventory
ansible-inventory -i inventories/proxmox-inventory.ini --list
```

#### Backup Configuration
```bash
# Backup variables
tar -czf variables-backup-$(date +%Y%m%d).tar.gz variables/

# Backup entire Ansible directory
tar -czf ansible-backup-$(date +%Y%m%d).tar.gz ../ansible/
```

This Ansible configuration management system provides comprehensive automation capabilities for the Homelab infrastructure. The modular design allows for easy extension and customization while maintaining security and operational excellence.
