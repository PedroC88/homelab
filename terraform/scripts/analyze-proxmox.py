#!/usr/bin/env python3
"""
Comprehensive Proxmox Infrastructure Analysis Script
Analyzes existing Proxmox infrastructure and generates Terraform code
"""

import subprocess
import json
import os
import sys
import re
from datetime import datetime
from typing import Dict, List, Any, Optional

class ProxmoxAnalyzer:
    def __init__(self, proxmox_host: str, proxmox_user: str, output_dir: str, timestamp: str):
        self.proxmox_host = proxmox_host
        self.proxmox_user = proxmox_user
        self.output_dir = output_dir
        self.timestamp = timestamp
        self.containers = []
        self.vms = []
        self.templates = []
        self.storage_configs = []
        self.network_configs = []
        self.users = []
        self.groups = []

        # Ensure output directory exists
        os.makedirs(self.output_dir, exist_ok=True)

    def run_ssh_command(self, cmd: str) -> str:
        """Execute SSH command on Proxmox host"""
        try:
            result = subprocess.run(
                ["ssh", f"{self.proxmox_user}@{self.proxmox_host}", cmd],
                capture_output=True, text=True, check=True
            )
            return result.stdout.strip()
        except subprocess.CalledProcessError as e:
            print(f"Error executing command: {cmd}")
            print(f"Error: {e.stderr}")
            return ""

    def parse_container_list(self) -> List[Dict]:
        """Parse container list from pct list output"""
        containers = []
        try:
            with open(f"{self.output_dir}/containers_list.txt", "r") as f:
                lines = f.readlines()
                for line in lines[1:]:  # Skip header
                    if line.strip():
                        parts = line.strip().split()
                        if len(parts) >= 3:
                            containers.append({
                                "vmid": parts[0],
                                "status": parts[1],
                                "name": parts[2] if len(parts) > 2 else f"ct-{parts[0]}",
                                "lock": parts[3] if len(parts) > 3 else None
                            })
        except FileNotFoundError:
            print("Container list file not found")
        return containers

    def get_container_config(self, vmid: str) -> Dict:
        """Get detailed container configuration"""
        cmd = f"pct config {vmid}"
        config_output = self.run_ssh_command(cmd)

        config = {}
        for line in config_output.split('\n'):
            if ':' in line and not line.startswith('#'):
                key, value = line.split(':', 1)
                config[key.strip()] = value.strip()

        return config

    def parse_vm_list(self) -> List[Dict]:
        """Parse VM list from qm list output"""
        vms = []
        try:
            with open(f"{self.output_dir}/vms_list.txt", "r") as f:
                lines = f.readlines()
                for line in lines[1:]:  # Skip header
                    if line.strip():
                        parts = line.strip().split()
                        if len(parts) >= 3:
                            vms.append({
                                "vmid": parts[0],
                                "name": parts[1],
                                "status": parts[2],
                                "memory": parts[3] if len(parts) > 3 else None,
                                "bootdisk": parts[4] if len(parts) > 4 else None,
                                "pid": parts[5] if len(parts) > 5 else None
                            })
        except FileNotFoundError:
            print("VM list file not found")
        return vms

    def get_vm_config(self, vmid: str) -> Dict:
        """Get detailed VM configuration"""
        cmd = f"qm config {vmid}"
        config_output = self.run_ssh_command(cmd)

        config = {}
        for line in config_output.split('\n'):
            if ':' in line and not line.startswith('#'):
                key, value = line.split(':', 1)
                config[key.strip()] = value.strip()

        return config

    def parse_storage_config(self) -> List[Dict]:
        """Parse storage configuration"""
        storage_configs = []
        try:
            with open(f"{self.output_dir}/storage_status.txt", "r") as f:
                lines = f.readlines()
                for line in lines[1:]:  # Skip header
                    if line.strip():
                        parts = line.strip().split()
                        if len(parts) >= 6:
                            storage_configs.append({
                                "name": parts[0],
                                "type": parts[1],
                                "status": parts[2],
                                "total": parts[3],
                                "used": parts[4],
                                "available": parts[5],
                                "percentage": parts[6] if len(parts) > 6 else None
                            })
        except FileNotFoundError:
            print("Storage status file not found")
        return storage_configs

    def generate_containers_tf(self) -> str:
        """Generate Terraform configuration for containers"""
        terraform_content = f'''# Generated Proxmox LXC Container Configuration
# Generated at: {self.timestamp}

'''

        for container in self.containers:
            vmid = container["vmid"]
            name = container["name"]
            config = self.get_container_config(vmid)

            if config:
                # Parse network configuration
                network_config = ""
                net_configs = [k for k in config.keys() if k.startswith('net')]
                for net_key in net_configs:
                    net_value = config[net_key]
                    bridge = "vmbr0"
                    ip = "dhcp"

                    # Parse bridge
                    if 'bridge=' in net_value:
                        bridge_part = [part for part in net_value.split(',') if part.strip().startswith('bridge=')]
                        if bridge_part:
                            bridge = bridge_part[0].replace('bridge=', '')

                    # Parse IP
                    if 'ip=' in net_value:
                        ip_part = [part for part in net_value.split(',') if part.strip().startswith('ip=')]
                        if ip_part:
                            ip = ip_part[0].replace('ip=', '')

                    network_config = f'''
  network {{
    name   = "eth0"
    bridge = "{bridge}"
    ip     = "{ip}"
  }}'''

                # Parse rootfs
                rootfs = config.get('rootfs', 'local-lvm:8')
                storage = rootfs.split(':')[0] if ':' in rootfs else 'local-lvm'
                size = rootfs.split(':')[1] if ':' in rootfs and len(rootfs.split(':')) > 1 else '8'

                terraform_content += f'''
# Container {vmid} - {name}
resource "proxmox_lxc" "container_{vmid}" {{
  target_node     = "{config.get('node', 'proxmox')}"
  hostname        = "{name}"
  vmid            = {vmid}
  ostemplate      = "local:vztmpl/{config.get('ostemplate', 'ubuntu-22.04-standard_22.04-1_amd64.tar.zst')}"
  unprivileged    = {str(config.get('unprivileged', '1') == '1').lower()}
  onboot          = {str(config.get('onboot', '0') == '1').lower()}
  start           = {str(container["status"] == "running").lower()}
  description     = "Imported from existing container {vmid}"

  # Resource allocation
  cores  = {config.get('cores', '1')}
  memory = {config.get('memory', '512')}

  # Root filesystem
  rootfs {{
    storage = "{storage}"
    size    = "{size}G"
  }}
{network_config}

  # Features
  features {{
    nesting = {str(config.get('features', '').find('nesting=1') != -1).lower()}
  }}
}}

'''

        return terraform_content

    def generate_vms_tf(self) -> str:
        """Generate Terraform configuration for VMs"""
        terraform_content = f'''# Generated Proxmox VM Configuration
# Generated at: {self.timestamp}

'''

        for vm in self.vms:
            vmid = vm["vmid"]
            name = vm["name"]
            config = self.get_vm_config(vmid)

            if config:
                terraform_content += f'''
# VM {vmid} - {name}
resource "proxmox_vm_qemu" "vm_{vmid}" {{
  target_node = "{config.get('node', 'proxmox')}"
  name        = "{name}"
  vmid        = {vmid}
  desc        = "Imported from existing VM {vmid}"

  # Resource allocation
  cores   = {config.get('cores', '1')}
  sockets = {config.get('sockets', '1')}
  memory  = {config.get('memory', '1024')}

  # Boot configuration
  boot    = "{config.get('boot', 'order=scsi0;ide2;net0')}"
  onboot  = {str(config.get('onboot', '0') == '1').lower()}

  # OS configuration
  os_type = "{config.get('ostype', 'l26')}"

  # Agent
  agent = {str(config.get('agent', '0') == '1').lower()}

  # TODO: Add disk and network configuration
  # This requires more detailed parsing of the config

  lifecycle {{
    ignore_changes = [
      network,
      disk,
    ]
  }}
}}

'''

        return terraform_content

    def generate_storage_tf(self) -> str:
        """Generate Terraform configuration for storage"""
        terraform_content = f'''# Generated Proxmox Storage Configuration
# Generated at: {self.timestamp}
# NOTE: Most storage configurations are typically managed at the host level
# These resources are for reference and may need manual configuration

'''

        for storage in self.storage_configs:
            if storage["type"] not in ["dir", "lvm", "zfs"]:
                continue

            terraform_content += f'''
# Storage: {storage["name"]} ({storage["type"]})
# Status: {storage["status"]}
# Total: {storage["total"]}, Used: {storage["used"]}, Available: {storage["available"]}
#
# resource "proxmox_storage" "{storage["name"]}" {{
#   storage_id = "{storage["name"]}"
#   type       = "{storage["type"]}"
#   # Additional configuration needed based on storage type
# }}

'''

        return terraform_content

    def generate_main_tf(self) -> str:
        """Generate main Terraform configuration"""
        return f'''# Main Terraform configuration for Proxmox infrastructure
# Generated at: {self.timestamp}

terraform {{
  required_version = ">= 1.0"
  required_providers {{
    proxmox = {{
      source  = "telmate/proxmox"
      version = "~> 2.9"
    }}
  }}
}}

# Configure the Proxmox provider
provider "proxmox" {{
  pm_api_url          = var.proxmox_api_url
  pm_api_token_id     = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure     = true
  pm_debug            = false
  pm_timeout          = 600
}}

# Data source to get cluster information
data "proxmox_version" "version" {{}}

# Output cluster information
output "proxmox_version" {{
  value = data.proxmox_version.version
}}
'''

    def generate_variables_tf(self) -> str:
        """Generate variables file"""
        return f'''# Variables for Proxmox infrastructure
# Generated at: {self.timestamp}

variable "proxmox_api_url" {{
  description = "Proxmox API URL"
  type        = string
  default     = "https://{self.proxmox_host}:8006/api2/json"
}}

variable "proxmox_api_token_id" {{
  description = "Proxmox API Token ID"
  type        = string
}}

variable "proxmox_api_token_secret" {{
  description = "Proxmox API Token Secret"
  type        = string
  sensitive   = true
}}

variable "proxmox_node" {{
  description = "Proxmox node name"
  type        = string
  default     = "proxmox"
}}
'''

    def generate_tfvars_example(self) -> str:
        """Generate terraform.tfvars example file"""
        return f'''# Terraform variables for Proxmox infrastructure
# Generated at: {self.timestamp}
# Copy this file to terraform.tfvars and update with your actual values

proxmox_api_url          = "https://{self.proxmox_host}:8006/api2/json"
proxmox_api_token_id     = "your-token-id@pam!your-token-name"
proxmox_api_token_secret = "your-secret-token-value"
proxmox_node            = "proxmox"
'''

    def generate_summary_md(self) -> str:
        """Generate analysis summary"""
        summary = f'''# Proxmox Infrastructure Analysis Summary
Generated at: {self.timestamp}

## Overview
- **Containers Found**: {len(self.containers)}
- **VMs Found**: {len(self.vms)}
- **Storage Configurations**: {len(self.storage_configs)}

## Containers ({len(self.containers)})
'''

        for container in self.containers:
            config = self.get_container_config(container["vmid"])
            summary += f'''
### Container {container["vmid"]} - {container["name"]}
- **Status**: {container["status"]}
- **Memory**: {config.get('memory', 'N/A')} MB
- **Cores**: {config.get('cores', 'N/A')}
- **Template**: {config.get('ostemplate', 'N/A')}
- **Node**: {config.get('node', 'N/A')}
- **Unprivileged**: {config.get('unprivileged', 'N/A')}
- **Root FS**: {config.get('rootfs', 'N/A')}
'''

        summary += f'''
## VMs ({len(self.vms)})
'''

        for vm in self.vms:
            config = self.get_vm_config(vm["vmid"])
            summary += f'''
### VM {vm["vmid"]} - {vm["name"]}
- **Status**: {vm["status"]}
- **Memory**: {config.get('memory', 'N/A')} MB
- **Cores**: {config.get('cores', 'N/A')}
- **Sockets**: {config.get('sockets', 'N/A')}
- **OS Type**: {config.get('ostype', 'N/A')}
- **Boot**: {config.get('boot', 'N/A')}
'''

        summary += f'''
## Storage ({len(self.storage_configs)})
'''

        for storage in self.storage_configs:
            summary += f'''
### Storage: {storage["name"]}
- **Type**: {storage["type"]}
- **Status**: {storage["status"]}
- **Total**: {storage["total"]}
- **Used**: {storage["used"]}
- **Available**: {storage["available"]}
'''

        summary += f'''
## Next Steps
1. Review the generated Terraform files
2. Update `terraform.tfvars` with your actual API token values
3. Run `terraform init` to initialize the workspace
4. Run `terraform plan` to see what would be created
5. Customize the resources as needed for your environment
6. Run `terraform apply` to start managing your infrastructure

## Files Generated
- `main.tf` - Main Terraform configuration
- `variables.tf` - Variable definitions
- `containers.tf` - Container resources
- `vms.tf` - VM resources
- `storage.tf` - Storage configurations (reference)
- `terraform.tfvars.example` - Example variables file
- `analysis_summary.md` - This summary file

## Notes
- The generated configurations are based on the current state of your infrastructure
- You may need to adjust resource specifications (CPU, memory, disk) to match your desired state
- Network configurations may need manual adjustment
- Storage configurations are provided as reference and may need manual setup
- Always test in a non-production environment first
'''

        return summary

    def run_analysis(self):
        """Run the complete analysis and generate all files"""
        print("Starting Proxmox infrastructure analysis...")

        # Parse existing data
        self.containers = self.parse_container_list()
        self.vms = self.parse_vm_list()
        self.storage_configs = self.parse_storage_config()

        print(f"Found {len(self.containers)} containers, {len(self.vms)} VMs, {len(self.storage_configs)} storage configs")

        # Generate Terraform files
        print("Generating Terraform configurations...")

        # Main configuration
        with open(f"{self.output_dir}/main.tf", "w") as f:
            f.write(self.generate_main_tf())

        # Variables
        with open(f"{self.output_dir}/variables.tf", "w") as f:
            f.write(self.generate_variables_tf())

        # Containers
        with open(f"{self.output_dir}/containers.tf", "w") as f:
            f.write(self.generate_containers_tf())

        # VMs
        with open(f"{self.output_dir}/vms.tf", "w") as f:
            f.write(self.generate_vms_tf())

        # Storage
        with open(f"{self.output_dir}/storage.tf", "w") as f:
            f.write(self.generate_storage_tf())

        # Example tfvars
        with open(f"{self.output_dir}/terraform.tfvars.example", "w") as f:
            f.write(self.generate_tfvars_example())

        # Summary
        with open(f"{self.output_dir}/analysis_summary.md", "w") as f:
            f.write(self.generate_summary_md())

        print("Analysis complete! Files generated:")
        print(f"  - {self.output_dir}/main.tf")
        print(f"  - {self.output_dir}/variables.tf")
        print(f"  - {self.output_dir}/containers.tf")
        print(f"  - {self.output_dir}/vms.tf")
        print(f"  - {self.output_dir}/storage.tf")
        print(f"  - {self.output_dir}/terraform.tfvars.example")
        print(f"  - {self.output_dir}/analysis_summary.md")

if __name__ == "__main__":
    # These will be filled in by Terraform template
    proxmox_host = "${proxmox_host}"
    proxmox_user = "${proxmox_user}"
    output_dir = "${output_dir}"
    timestamp = "${timestamp}"

    analyzer = ProxmoxAnalyzer(proxmox_host, proxmox_user, output_dir, timestamp)
    analyzer.run_analysis()
