# Container Deployment and Configuration 📦

This directory contains Ansible playbooks for deploying and configuring containerized services in the HomeLab infrastructure. Each playbook handles the complete lifecycle of a specific service, from container creation to service configuration and startup.

## 🎯 Overview

The container playbooks provide automated deployment and configuration for various services running in LXC containers on Proxmox VE. Each service follows a consistent pattern for deployment, security hardening, and service management.

### Supported Services

| Service | Playbook | Purpose | Default Port |
|---------|----------|---------|--------------|
| **Container Infrastructure** | `install-container.yml` | Deploy base container | N/A |
| **SSH Configuration** | `configure-container-ssh.yml` | Configure SSH access | 22 |
| **Plex Media Server** | `plex-setup.yml` | Media streaming server | 32400 |
| **qBittorrent** | `torrents-setup.yml` | Torrent client | 8080 |
| **OpenVPN Server** | `openvpn-setup.yml` | VPN server | 1194/UDP |
| **Proxmox Backup Server** | `proxmox-backup-setup.yml` | Backup solution | 8007 |

## 🚀 Deployment Process

### Standard Deployment Workflow

All container deployments follow this sequence:

1. **Infrastructure Deployment**: Create container using Terraform
2. **SSH Configuration**: Set up SSH access and keys
3. **Base System Setup**: Update packages and install dependencies
4. **Service Installation**: Install and configure the specific service
5. **User Management**: Create service users with proper permissions
6. **Service Configuration**: Configure application-specific settings
7. **System Integration**: Set up systemd services and startup
8. **Health Verification**: Verify service is running correctly

### Two-Phase Deployment

#### Phase 1: Infrastructure (`install-container.yml`)
- Generate Terraform configuration from Ansible templates
- Deploy LXC container with proper resource allocation
- Configure user namespace mapping (idmap) for security
- Set up basic networking and storage

#### Phase 2: Service Configuration (service-specific playbooks)
- Install application packages
- Create service users and groups
- Configure service settings
- Set up systemd services
- Start and enable services

## 📚 Playbook Reference

### Base Infrastructure Playbook

#### `install-container.yml`
**Purpose**: Deploy container infrastructure using Terraform

**Key Tasks**:
1. **Generate Configuration**: Create Terraform .tfvars from templates
2. **Validate Settings**: Check configuration syntax and requirements
3. **Deploy Container**: Apply Terraform to create LXC container
4. **Configure Security**: Set up user namespace mapping (idmap)
5. **Network Setup**: Configure IP addressing and routing
6. **Storage Setup**: Configure storage mounts and permissions

**Usage**:
```bash
ansible-playbook playbooks/containers/install-container.yml \
  -e "@variables/containers/plex-variables.yml"
```

**Features**:
- **Dynamic configuration generation**: Jinja2 templates create Terraform configs
- **Security hardening**: Automatic idmap configuration for container isolation
- **Resource validation**: Ensures sufficient resources before deployment
- **Error handling**: Robust error recovery and rollback capabilities

### SSH Configuration Playbook

#### `configure-container-ssh.yml`
**Purpose**: Configure SSH access for containers

**Key Tasks**:
1. **SSH Server Installation**: Install and configure OpenSSH server
2. **Key Management**: Deploy SSH public keys for authentication
3. **Security Configuration**: Harden SSH settings and disable password auth
4. **User Setup**: Create users with proper SSH access
5. **Service Management**: Enable and start SSH service

**Features**:
- **Passwordless authentication**: SSH key-based access only
- **Security hardening**: Disable password authentication and root login
- **Multi-user support**: Configure access for multiple users
- **Service integration**: Proper systemd service management

### Application Setup Playbooks

#### Plex Setup (`plex-setup.yml`)
**Purpose**: Configure Plex Media Server in container

**Key Tasks**:
1. **System Updates**: Update container OS and install dependencies
2. **Repository Setup**: Add Plex official repository with GPG verification
3. **Service Installation**: Install Plex Media Server package
4. **User Management**: Create plex user and group with proper permissions
5. **Directory Setup**: Create and configure Plex directories
6. **Service Configuration**: Configure systemd service and auto-start
7. **Permission Management**: Set proper ownership for Plex files
8. **Health Check**: Verify Plex service is running

**Features**:
- **Official repository**: Uses Plex official APT repository
- **Security isolation**: Runs as dedicated plex user
- **Automatic updates**: Configures for automatic security updates
- **Media mount support**: Ready for NAS/SMB mount integration

**Post-Deployment**:
- Access web interface: `http://container-ip:32400/web`
- Complete initial setup wizard
- Configure media libraries

#### Torrents Setup (`torrents-setup.yml`)
**Purpose**: Configure qBittorrent torrent client

**Key Tasks**:
1. **System Updates**: Update packages and install dependencies
2. **qBittorrent Installation**: Install qBittorrent-nox (headless version)
3. **User Configuration**: Create qbittorrent service user
4. **Service Configuration**: Set up systemd service with proper permissions
5. **Web UI Setup**: Configure web interface for remote access
6. **License Acceptance**: Automated license acceptance with timeout handling
7. **Download Directories**: Create and configure download folders
8. **Service Startup**: Enable and start qBittorrent service

**Features**:
- **Headless operation**: No GUI required, web interface only
- **Automatic license handling**: Handles license acceptance automatically
- **Service isolation**: Runs as dedicated qbittorrent user
- **Timeout management**: Handles service startup delays gracefully
- **Download path configuration**: Configurable download directories

**Post-Deployment**:
- Access web interface: `http://container-ip:8080`
- Default credentials: `admin` / `adminadmin` (change immediately)
- Configure download paths and connection settings

#### OpenVPN Setup (`openvpn-setup.yml`)
**Purpose**: Configure OpenVPN server for remote access

**Key Tasks**:
1. **Package Installation**: Install OpenVPN and Easy-RSA
2. **PKI Setup**: Initialize Public Key Infrastructure
3. **CA Generation**: Create Certificate Authority
4. **Server Certificates**: Generate server certificate and key
5. **DH Parameters**: Generate Diffie-Hellman parameters
6. **Server Configuration**: Configure OpenVPN server settings
7. **Network Configuration**: Set up routing and firewall rules
8. **Client Template**: Create client configuration template
9. **Service Management**: Enable and start OpenVPN service

**Features**:
- **Full PKI infrastructure**: Complete certificate management
- **Security hardening**: Strong encryption and authentication
- **Client certificate management**: Easy client certificate generation
- **Network routing**: Proper routing configuration for VPN access
- **Firewall integration**: iptables rules for VPN traffic

**Post-Deployment**:
- Generate client certificates using Easy-RSA
- Configure client with generated .ovpn file
- Test VPN connectivity and routing

#### Proxmox Backup Setup (`proxmox-backup-setup.yml`)
**Purpose**: Configure Proxmox Backup Server

**Key Tasks**:
1. **Repository Cleanup**: Remove conflicting repositories
2. **Repository Setup**: Add Proxmox Backup Server repository
3. **Package Installation**: Install PBS packages and dependencies
4. **User Management**: Create backup user and group
5. **Directory Setup**: Create PBS configuration and data directories
6. **SSL Configuration**: Set up SSL certificates for web interface
7. **Datastore Configuration**: Configure backup datastore
8. **Service Management**: Configure and start PBS services
9. **Health Verification**: Verify all services are running

**Features**:
- **Repository management**: Proper APT repository configuration
- **SSL integration**: Uses project SSL certificates
- **Datastore configuration**: Supports NAS mount points
- **Service orchestration**: Manages multiple PBS services
- **Configuration validation**: Verifies configuration before startup

**Post-Deployment**:
- Access web interface: `https://container-ip:8007`
- Configure backup jobs in Proxmox VE
- Set up retention policies and schedules

## 🔧 Configuration Patterns

### Common Configuration Elements

All service playbooks follow these patterns:

#### System Preparation
```yaml
- name: Update system packages
  ansible.builtin.apt:
    update_cache: yes
    upgrade: dist
    cache_valid_time: 3600

- name: Install common dependencies
  ansible.builtin.apt:
    name:
      - curl
      - wget
      - gnupg
      - ca-certificates
    state: present
```

#### Service User Creation
```yaml
- name: Create service group
  ansible.builtin.group:
    name: "{{ service_group }}"
    state: present

- name: Create service user
  ansible.builtin.user:
    name: "{{ service_user }}"
    group: "{{ service_group }}"
    home: "{{ service_home }}"
    shell: /bin/bash
    create_home: yes
    system: yes
```

#### Directory Management
```yaml
- name: Create service directories
  ansible.builtin.file:
    path: "{{ item }}"
    state: directory
    owner: "{{ service_user }}"
    group: "{{ service_group }}"
    mode: '0755'
  loop:
    - "{{ service_config_dir }}"
    - "{{ service_data_dir }}"
    - "{{ service_log_dir }}"
```

#### Systemd Service Configuration
```yaml
- name: Create systemd service file
  ansible.builtin.template:
    src: "{{ service_name }}.service.j2"
    dest: "/etc/systemd/system/{{ service_name }}.service"
    owner: root
    group: root
    mode: '0644'
  notify:
    - Reload systemd
    - Restart service

- name: Enable and start service
  ansible.builtin.systemd:
    name: "{{ service_name }}"
    enabled: yes
    state: started
    daemon_reload: yes
```

### Error Handling Patterns

#### Retry Logic
```yaml
- name: Start service with retry
  ansible.builtin.systemd:
    name: "{{ service_name }}"
    state: started
  register: service_start
  retries: 3
  delay: 10
  until: service_start is succeeded
```

#### Health Checks
```yaml
- name: Wait for service to be ready
  ansible.builtin.wait_for:
    port: "{{ service_port }}"
    host: "{{ ansible_default_ipv4.address }}"
    delay: 10
    timeout: 60
    msg: "Service not ready after 60 seconds"
```

#### Conditional Tasks
```yaml
- name: Configure service only if enabled
  ansible.builtin.template:
    src: config.j2
    dest: "{{ config_file }}"
  when: service_enabled | default(true)
  notify: Restart service
```

## 🛠️ Usage Examples

### Basic Deployment

#### Deploy Single Container
```bash
# Deploy Plex infrastructure
ansible-playbook playbooks/containers/install-container.yml \
  -e "@variables/containers/plex-variables.yml"

# Configure Plex service
ansible-playbook playbooks/containers/plex-setup.yml \
  -e "@variables/containers/plex-variables.yml"
```

#### Deploy Multiple Containers
```bash
# Deploy all media services
for service in plex torrents; do
  echo "Deploying $service..."
  ansible-playbook playbooks/containers/install-container.yml \
    -e "@variables/containers/${service}-variables.yml"

  ansible-playbook playbooks/containers/${service}-setup.yml \
    -e "@variables/containers/${service}-variables.yml"
done
```

### Advanced Deployment

#### Custom Configuration
```bash
# Deploy with custom settings
ansible-playbook playbooks/containers/install-container.yml \
  -e "@variables/containers/plex-variables.yml" \
  -e "container_memory=8192" \
  -e "container_cores=4"

# Deploy with custom inventory
ansible-playbook -i inventories/containers/plex-inventory.ini \
  playbooks/containers/plex-setup.yml
```

#### Environment-Specific Deployment
```bash
# Production deployment
ansible-playbook playbooks/containers/plex-setup.yml \
  -e "@variables/environments/production/plex-variables.yml"

# Development deployment
ansible-playbook playbooks/containers/plex-setup.yml \
  -e "@variables/environments/development/plex-variables.yml"
```

### Maintenance Operations

#### Service Management
```bash
# Restart specific service
ansible-playbook playbooks/containers/plex-setup.yml \
  -e "@variables/containers/plex-variables.yml" \
  --tags restart

# Update service configuration only
ansible-playbook playbooks/containers/plex-setup.yml \
  -e "@variables/containers/plex-variables.yml" \
  --tags config
```

#### Container Updates
```bash
# Update container packages
ansible-playbook playbooks/containers/update-packages.yml \
  -e "@variables/containers/plex-variables.yml"

# Reconfigure SSH access
ansible-playbook playbooks/containers/configure-container-ssh.yml \
  -e "@variables/containers/plex-variables.yml"
```

## 🔒 Security Considerations

### User Namespace Mapping

All containers use unprivileged mode with user namespace mapping:

```yaml
# Automatic idmap configuration in install-container.yml
- name: Configure user namespace mapping
  ansible.builtin.shell: |
    OFFSET=$(( {{ container_id }} * 65536 ))
    echo "lxc.idmap: u 0 $OFFSET 65536" >> /etc/pve/lxc/{{ container_id }}.conf
    echo "lxc.idmap: g 0 $OFFSET 65536" >> /etc/pve/lxc/{{ container_id }}.conf
```

### Service Isolation

Each service runs under its own user account:

```yaml
# Service user isolation
container_default_user_group: "plex"        # Service-specific group
container_default_user_home_path: "/var/lib/plex"  # Isolated home directory
```

### Permission Management

Proper file and directory permissions:

```yaml
# Secure permission setup
- name: Set service directory permissions
  ansible.builtin.file:
    path: "{{ service_directory }}"
    owner: "{{ service_user }}"
    group: "{{ service_group }}"
    mode: '0750'
    recurse: yes
```

## 🐛 Troubleshooting

### Common Issues

#### Service Start Failures
```bash
# Check service status
ansible all -i inventories/containers/plex-inventory.ini \
  -m ansible.builtin.systemd \
  -a "name=plexmediaserver state=started"

# View service logs
ansible all -i inventories/containers/plex-inventory.ini \
  -m ansible.builtin.command \
  -a "journalctl -u plexmediaserver -n 20"
```

#### Permission Issues
```bash
# Fix service permissions
ansible-playbook playbooks/containers/plex-setup.yml \
  -e "@variables/containers/plex-variables.yml" \
  --tags permissions

# Check file ownership
ansible all -i inventories/containers/plex-inventory.ini \
  -m ansible.builtin.command \
  -a "ls -la /var/lib/plexmediaserver"
```

#### Network Connectivity
```bash
# Test network connectivity
ansible all -i inventories/containers/plex-inventory.ini \
  -m ansible.builtin.command \
  -a "ping -c 3 8.8.8.8"

# Check listening ports
ansible all -i inventories/containers/plex-inventory.ini \
  -m ansible.builtin.command \
  -a "netstat -tlnp"
```

### Debug Mode

#### Enable Verbose Output
```bash
# Run with maximum verbosity
ansible-playbook -vvv playbooks/containers/plex-setup.yml \
  -e "@variables/containers/plex-variables.yml"
```

#### Dry Run Mode
```bash
# Check what would be changed
ansible-playbook --check playbooks/containers/plex-setup.yml \
  -e "@variables/containers/plex-variables.yml"

# Show differences
ansible-playbook --check --diff playbooks/containers/plex-setup.yml \
  -e "@variables/containers/plex-variables.yml"
```

## 📊 Performance Optimization

### Resource Allocation

Optimize resource allocation based on service requirements:

```yaml
# High-performance Plex configuration
container_memory: 8192        # 8GB for 4K transcoding
container_cores: 4            # 4 cores for multiple streams
container_storage_size: 16    # 16GB for metadata cache

# Lightweight qBittorrent configuration
container_memory: 2048        # 2GB sufficient for downloads
container_cores: 1            # 1 core sufficient
container_storage_size: 8     # 8GB for OS and app
```

### Service Tuning

Optimize service configurations:

```yaml
# Plex optimization
plex_transcoder_temp_directory: "/tmp/plex"
plex_metadata_cache_size: "2048"
plex_transcode_threads: "{{ container_cores }}"

# qBittorrent optimization
qbittorrent_max_connections: "500"
qbittorrent_max_uploads: "20"
qbittorrent_disk_cache: "256"
```

## 📈 Monitoring and Maintenance

### Health Monitoring

#### Service Health Checks
```yaml
- name: Check service health
  ansible.builtin.uri:
    url: "http://{{ ansible_default_ipv4.address }}:{{ service_port }}/status"
    method: GET
    status_code: 200
  register: health_check
  failed_when: health_check.status != 200
```

#### Resource Monitoring
```bash
# Check container resource usage
ansible all -i inventories/containers/plex-inventory.ini \
  -m ansible.builtin.command \
  -a "df -h"

ansible all -i inventories/containers/plex-inventory.ini \
  -m ansible.builtin.command \
  -a "free -h"
```

### Regular Maintenance

#### Package Updates
```bash
# Update all container packages
ansible all -i inventories/containers/plex-inventory.ini \
  -m ansible.builtin.apt \
  -a "update_cache=yes upgrade=dist"
```

#### Log Rotation
```yaml
- name: Configure log rotation
  ansible.builtin.copy:
    content: |
      {{ service_log_path }} {
        daily
        rotate 7
        compress
        delaycompress
        missingok
        notifempty
        create 644 {{ service_user }} {{ service_group }}
      }
    dest: "/etc/logrotate.d/{{ service_name }}"
```

This container deployment system provides comprehensive automation for deploying and managing containerized services in the HomeLab infrastructure. The modular design allows for easy extension and customization while maintaining security and operational excellence.
