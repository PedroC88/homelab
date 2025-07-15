# Configuration Reference

This document provides a comprehensive reference for all configuration options available in the HomeLab Proxmox infrastructure management system.

## 📋 Configuration File Overview

### File Structure
```
proxmox/ansible/variables/
├── proxmox-infrastructure.yml    # Core infrastructure settings
├── requirements.yml              # Ansible requirements
├── source-code-variables.yml     # Source code paths
├── user-account.yml              # User account settings
├── containers/                   # Container configurations
│   └── plex-variables.yml        # Plex container settings
├── security/                     # Security configurations
│   └── user-account.yml          # Security user settings
└── templates/                    # Jinja2 templates
    ├── container-config.tfvars.j2
    └── proxmox-infrastructure.tfvars.j2
```

## 🏗️ Infrastructure Configuration

### File: `proxmox-infrastructure.yml`

#### Proxmox Server Settings
```yaml
# Proxmox Server Configuration
proxmox_server_ip: "192.168.4.99"
  # Description: IP address of your Proxmox VE server
  # Type: String (IP address)
  # Required: Yes
  # Example: "10.0.1.100"

proxmox_server_port: "8006"
  # Description: Web UI and API port for Proxmox
  # Type: String (port number)
  # Required: Yes
  # Default: "8006"

proxmox_node: "proxmox"
  # Description: Name of the Proxmox node
  # Type: String
  # Required: Yes
  # Note: Must match the node name in Proxmox cluster
```

#### API Authentication
```yaml
# Proxmox API Configuration
proxmox_api_token_id: "root@pam!ansible"
  # Description: API token identifier
  # Type: String
  # Required: Yes
  # Format: "user@realm!tokenname"
  # Example: "automation@pve!deploy"

proxmox_api_token_secret: "your-token-secret"
  # Description: API token secret
  # Type: String (UUID format)
  # Required: Yes
  # Security: Keep secret, never commit to version control
  # Example: "2b2974d3-d279-483c-963c-9ca57e038666"
```

#### Network Configuration
```yaml
# Network Configuration
proxmox_network_subnet: "192.168.4"
  # Description: Network subnet for containers (without CIDR)
  # Type: String
  # Required: Yes
  # Example: "10.0.1" for 10.0.1.0/24 network

proxmox_network_netmask: "24"
  # Description: Network mask in CIDR notation
  # Type: String
  # Required: Yes
  # Common values: "24" (/24), "16" (/16), "8" (/8)

proxmox_network_gateway: "192.168.4.1"
  # Description: Default gateway for container network
  # Type: String (IP address)
  # Required: Yes
  # Example: "10.0.1.1"
```

#### Storage Configuration
```yaml
# Storage Configuration
proxmox_storage_container_templates: local
  # Description: Storage for container templates
  # Type: String
  # Required: Yes
  # Common values: "local", "shared-storage"

proxmox_storage_container_path: "/var/lib/vz/template/cache"
  # Description: File system path for templates
  # Type: String (absolute path)
  # Required: Yes
  # Default: "/var/lib/vz/template/cache"

proxmox_storage_node: "local-lvm"
  # Description: Storage backend for containers
  # Type: String
  # Required: Yes
  # Common values: "local-lvm", "local-zfs", "shared-storage"
```

## 📦 Container Configuration

### File: `containers/plex-variables.yml`

#### Container Identity
```yaml
# Container Identity
container_id: 100
  # Description: Unique container ID (also used as IP last octet)
  # Type: Integer
  # Required: Yes
  # Range: 100-999 (recommended)
  # Note: Must be unique across all containers

container_type: "plex"
  # Description: Container type identifier
  # Type: String
  # Required: Yes
  # Used for: Playbook selection, file naming
  # Examples: "plex", "nextcloud", "homeassistant"

container_hostname: "plex.local"
  # Description: Container hostname
  # Type: String
  # Required: Yes
  # Format: Valid hostname
  # Examples: "plex.local", "media.domain.com"

container_description: "Plex Media Server container"
  # Description: Human-readable container description
  # Type: String
  # Required: Yes
  # Used for: Proxmox UI display
```

#### Resource Allocation
```yaml
# Resource Allocation
container_memory: 4096
  # Description: Memory allocation in MB
  # Type: Integer
  # Required: Yes
  # Minimum: 512 (for basic containers)
  # Recommended: 2048+ (for media servers)
  # Maximum: Limited by host memory

container_cores: 2
  # Description: Number of CPU cores
  # Type: Integer
  # Required: Yes
  # Minimum: 1
  # Maximum: Host CPU cores
  # Note: Fractional cores not supported in this config

container_storage_size: 8
  # Description: Storage size in GB
  # Type: Integer
  # Required: Yes
  # Minimum: 4 (for basic OS)
  # Recommended: 8+ (for applications)
  # Note: Can be expanded later
```

#### Container Options
```yaml
# Container Options
container_unprivileged: true
  # Description: Run container in unprivileged mode
  # Type: Boolean
  # Required: Yes
  # Default: true (recommended for security)
  # Note: Some applications may require privileged mode

container_onboot: true
  # Description: Start container on host boot
  # Type: Boolean
  # Required: Yes
  # Default: true (for services)
  # Use false for: Development, testing containers

container_start: true
  # Description: Start container after creation
  # Type: Boolean
  # Required: Yes
  # Default: true
  # Use false for: Template creation

container_storage: "local-lvm"
  # Description: Storage backend for container
  # Type: String
  # Required: Yes
  # Must match: Available storage in Proxmox
  # Common values: "local-lvm", "local-zfs"
```

#### Template Configuration
```yaml
# Template Configuration
container_template: "ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst"
  # Description: Container template filename
  # Type: String
  # Required: Yes
  # Format: Template filename from Proxmox repository
  # Examples:
  #   - "ubuntu-24.04-standard_24.04-1_amd64.tar.zst"
  #   - "debian-12-standard_12.2-1_amd64.tar.zst"
  #   - "centos-9-stream-default_20221109_amd64.tar.xz"
```

## 🔧 Source Code Configuration

### File: `source-code-variables.yml`

```yaml
# Source Code Paths (Auto-generated)
terraform_dir: /absolute/path/to/terraform
  # Description: Absolute path to Terraform directory
  # Type: String (absolute path)
  # Auto-generated: Yes
  # Used by: Ansible playbooks

ansible_dir: /absolute/path/to/ansible
  # Description: Absolute path to Ansible directory
  # Type: String (absolute path)
  # Auto-generated: Yes
  # Used by: Ansible playbooks

variable_templates_dir: /absolute/path/to/templates
  # Description: Absolute path to template directory
  # Type: String (absolute path)
  # Auto-generated: Yes
  # Used by: Template generation
```

## 🔐 Security Configuration

### File: `security/user-account.yml`

```yaml
# User Account Configuration
default_user: "root"
  # Description: Default user for container operations
  # Type: String
  # Required: Yes
  # Common values: "root", "ubuntu", "debian"

ssh_key_type: "rsa"
  # Description: SSH key type for authentication
  # Type: String
  # Required: Yes
  # Options: "rsa", "ed25519", "ecdsa"
  # Recommended: "ed25519" or "rsa"

ssh_key_bits: 2048
  # Description: SSH key strength in bits
  # Type: Integer
  # Required: Yes (for RSA keys)
  # Minimum: 2048 (for RSA)
  # Recommended: 4096 (for RSA)
```

## 🎛️ Ansible Requirements

### File: `requirements.yml`

```yaml
# Ansible Collections
collections:
  - name: community.general
    version: ">=7.0.0"
    # Description: General-purpose Ansible modules
    # Required: Yes
    # Used for: Various utility tasks

  - name: ansible.posix
    version: ">=1.4.0"
    # Description: POSIX-specific modules
    # Required: Yes
    # Used for: File operations, system tasks

# Python Requirements
python_requirements:
  - requests>=2.25.0
    # Description: HTTP library for API calls
    # Required: Yes
    # Used for: Proxmox API communication

  - jinja2>=3.0.0
    # Description: Template engine
    # Required: Yes
    # Used for: Configuration file generation
```

## 📊 Template Configuration

### Infrastructure Template: `proxmox-infrastructure.tfvars.j2`

```terraform
# Proxmox Infrastructure Configuration
# This file is generated from Ansible configuration
# Generated on {{ ansible_date_time.iso8601 }}

# Proxmox API Configuration
proxmox_api_url = "https://{{ proxmox_server_ip }}:{{ proxmox_server_port }}/api2/json"
  # Generated from: proxmox_server_ip, proxmox_server_port
  # Purpose: Terraform provider endpoint

proxmox_api_token_id = "{{ proxmox_api_token_id }}"
  # Generated from: proxmox_api_token_id
  # Purpose: API authentication

proxmox_api_token_secret = "{{ proxmox_api_token_secret }}"
  # Generated from: proxmox_api_token_secret
  # Purpose: API authentication secret

proxmox_node = "{{ proxmox_node }}"
  # Generated from: proxmox_node
  # Purpose: Target Proxmox node

# Network Configuration
network_subnet = "{{ proxmox_network_subnet }}"
  # Generated from: proxmox_network_subnet
  # Purpose: Container network base

network_netmask = "{{ proxmox_network_netmask }}"
  # Generated from: proxmox_network_netmask
  # Purpose: Network mask

network_gateway = "{{ proxmox_network_gateway }}"
  # Generated from: proxmox_network_gateway
  # Purpose: Default gateway
```

### Container Template: `container-config.tfvars.j2`

```terraform
# {{ container_type | title }} Container Configuration
# Generated by Ansible on {{ ansible_date_time.iso8601 }}
# This file contains settings specific to the {{ container_type }} container

# Container Identity
container_id          = {{ container_id }}
  # Generated from: container_id
  # Purpose: Unique container identifier

container_hostname    = "{{ container_hostname }}"
  # Generated from: container_hostname
  # Purpose: Container network name

container_description = "{{ container_description }}"
  # Generated from: container_description
  # Purpose: Human-readable description

container_template    = "{{ container_template }}"
  # Generated from: container_template
  # Purpose: OS template selection

# Container Configuration
container_unprivileged = {{ container_unprivileged | lower }}
  # Generated from: container_unprivileged
  # Purpose: Security mode

container_onboot      = {{ container_onboot | lower }}
  # Generated from: container_onboot
  # Purpose: Auto-start behavior

container_start       = {{ container_start | lower }}
  # Generated from: container_start
  # Purpose: Initial start state

container_storage     = "{{ container_storage }}"
  # Generated from: container_storage
  # Purpose: Storage backend

container_storage_size = "{{ container_storage_size }}"
  # Generated from: container_storage_size
  # Purpose: Storage allocation

# Resource Allocation
container_memory = {{ container_memory }}
  # Generated from: container_memory
  # Purpose: Memory allocation

container_cores  = {{ container_cores }}
  # Generated from: container_cores
  # Purpose: CPU allocation
```

## 📝 Configuration Examples

### Example 1: Basic Plex Setup
```yaml
# Infrastructure
proxmox_server_ip: "192.168.1.100"
proxmox_node: "pve-node1"
proxmox_network_subnet: "192.168.1"
proxmox_network_gateway: "192.168.1.1"

# Container
container_id: 100
container_hostname: "plex.local"
container_memory: 4096
container_cores: 2
container_storage_size: 20
```

### Example 2: High-Performance Setup
```yaml
# Infrastructure
proxmox_server_ip: "10.0.1.10"
proxmox_node: "pve-cluster"
proxmox_network_subnet: "10.0.1"

# Container
container_id: 200
container_hostname: "plex-4k.local"
container_memory: 8192
container_cores: 4
container_storage_size: 50
container_storage: "local-zfs"
```

### Example 3: Development Environment
```yaml
# Infrastructure
proxmox_server_ip: "192.168.56.10"
proxmox_node: "dev-proxmox"
proxmox_network_subnet: "192.168.56"

# Container
container_id: 150
container_hostname: "plex-dev.local"
container_memory: 2048
container_cores: 1
container_storage_size: 10
container_onboot: false
container_start: false
```

## 🔧 Configuration Validation

### Required Validations

1. **Network Consistency**:
   - `proxmox_server_ip` must be in same network as containers
   - `container_id` must be unique
   - Network range must not conflict with existing services

2. **Resource Limits**:
   - `container_memory` must not exceed host memory
   - `container_cores` must not exceed host CPU cores
   - `container_storage_size` must fit in available storage

3. **API Token**:
   - Token must exist in Proxmox
   - Token must have required permissions
   - Token secret must be kept secure

### Validation Script
```bash
#!/bin/bash
# Basic configuration validation

# Check required files exist
config_files=(
    "proxmox-infrastructure.yml"
    "containers/plex-variables.yml"
)

for file in "${config_files[@]}"; do
    if [[ ! -f "ansible/variables/$file" ]]; then
        echo "Error: Missing configuration file: $file"
        exit 1
    fi
done

# Check API token format
token_id=$(grep -oP 'proxmox_api_token_id: "\K[^"]*' ansible/variables/proxmox-infrastructure.yml)
if [[ ! "$token_id" =~ ^[^@]+@[^!]+![^[:space:]]+$ ]]; then
    echo "Error: Invalid API token format"
    exit 1
fi

echo "Configuration validation passed"
```

## 🔄 Configuration Updates

### Updating Infrastructure Settings
```bash
# 1. Edit configuration
nano proxmox/ansible/variables/proxmox-infrastructure.yml

# 2. Regenerate Terraform configuration
cd proxmox/
./convert-config.sh infrastructure

# 3. Apply changes
cd terraform/
terraform plan -var-file="variables/proxmox-infrastructure.tfvars"
terraform apply -var-file="variables/proxmox-infrastructure.tfvars"
```

### Updating Container Settings
```bash
# 1. Edit container configuration
nano proxmox/ansible/variables/containers/plex-variables.yml

# 2. Regenerate container configuration
cd proxmox/
./convert-config.sh container plex

# 3. Apply changes
cd terraform/
terraform plan -var-file="variables/containers/plex.tfvars"
terraform apply -var-file="variables/containers/plex.tfvars"
```

This configuration reference provides complete documentation for all available settings and their usage in the HomeLab infrastructure system.
