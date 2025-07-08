#!/usr/bin/env python3
"""
Standalone Proxmox Infrastructure Analysis Script
Analyzes existing Proxmox infrastructure and generates Terraform code

Usage:
    python3 analyze-proxmox-standalone.py <proxmox_host> <proxmox_user> [output_dir]

Example:
    python3 analyze-proxmox-standalone.py 192.168.4.30 root ./generated
"""

import subprocess
import json
import os
import sys
import re
from datetime import datetime

class ProxmoxAnalyzer:
    def __init__(self, proxmox_host, proxmox_user, output_dir=None):
        self.proxmox_host = proxmox_host
        self.proxmox_user = proxmox_user
        self.output_dir = output_dir or f"./generated-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
        self.timestamp = datetime.now().strftime('%Y-%m-%d %H:%M:%S')

        # Ensure output directory exists
        os.makedirs(self.output_dir, exist_ok=True)
        print(f"Output directory: {self.output_dir}")

    def run_ssh_command(self, cmd):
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

    def get_container_config(self, vmid):
        """Get detailed container configuration"""
        cmd = f"pct config {vmid}"
        config_output = self.run_ssh_command(cmd)

        config = {}
        for line in config_output.split('\n'):
            if ':' in line and not line.startswith('#'):
                key, value = line.split(':', 1)
                config[key.strip()] = value.strip()

        return config

    def get_vm_config(self, vmid):
        """Get detailed VM configuration"""
        cmd = f"qm config {vmid}"
        config_output = self.run_ssh_command(cmd)

        config = {}
        for line in config_output.split('\n'):
            if ':' in line and not line.startswith('#'):
                key, value = line.split(':', 1)
                config[key.strip()] = value.strip()

        return config

    def analyze_containers(self):
        """Analyze all containers"""
        print("Analyzing containers...")
        containers_output = self.run_ssh_command("pct list")

        containers = []
        for line in containers_output.split('\n')[1:]:  # Skip header
            if line.strip():
                parts = line.strip().split()
                if len(parts) >= 3:
                    containers.append({
                        "vmid": parts[0],
                        "status": parts[1],
                        "name": parts[2]
                    })

        print(f"Found {len(containers)} containers")
        return containers

    def analyze_vms(self):
        """Analyze all VMs"""
        print("Analyzing VMs...")
        vms_output = self.run_ssh_command("qm list")

        vms = []
        for line in vms_output.split('\n')[1:]:  # Skip header
            if line.strip():
                parts = line.strip().split()
                if len(parts) >= 3:
                    vms.append({
                        "vmid": parts[0],
                        "name": parts[1],
                        "status": parts[2]
                    })

        print(f"Found {len(vms)} VMs")
        return vms

    def analyze_storage(self):
        """Analyze storage configuration"""
        print("Analyzing storage...")
        storage_output = self.run_ssh_command("pvesm status")

        storage_configs = []
        for line in storage_output.split('\n')[1:]:  # Skip header
            if line.strip():
                parts = line.strip().split()
                if len(parts) >= 6:
                    storage_configs.append({
                        "name": parts[0],
                        "type": parts[1],
                        "status": parts[2],
                        "total": parts[3],
                        "used": parts[4],
                        "available": parts[5]
                    })

        print(f"Found {len(storage_configs)} storage configurations")
        return storage_configs

    def generate_main_tf(self):
        """Generate main.tf"""
        return f'''# Generated Proxmox Infrastructure
# Generated at: {self.timestamp}
# Proxmox Host: {self.proxmox_host}

terraform {{
  required_version = ">= 1.0"
  required_providers {{
    proxmox = {{
      source  = "telmate/proxmox"
      version = "~> 2.9"
    }}
  }}
}}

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

    def generate_containers_tf(self, containers):
        """Generate containers.tf"""
        content = f'''# Generated Container Configuration
# Generated at: {self.timestamp}
# Found {len(containers)} containers

'''

        for container in containers:
            vmid = container["vmid"]
            name = container["name"]
            print(f"Processing container {vmid} - {name}")

            config = self.get_container_config(vmid)

            # Parse rootfs
            rootfs = config.get('rootfs', 'local-lvm:8')
            storage = rootfs.split(':')[0] if ':' in rootfs else 'local-lvm'
            size = rootfs.split(':')[1] if ':' in rootfs and len(rootfs.split(':')) > 1 else '8'

            # Parse network configuration
            network_config = ""
            net_configs = [k for k in config.keys() if k.startswith('net')]
            if net_configs:
                net_key = net_configs[0]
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
            else:
                network_config = '''
  network {
    name   = "eth0"
    bridge = "vmbr0"
    ip     = "dhcp"
  }'''

            content += f'''
# Container {vmid} - {name}
resource "proxmox_lxc" "container_{vmid}" {{
  target_node     = "{config.get('node', 'proxmox')}"
  hostname        = "{name}"
  vmid            = {vmid}
  ostemplate      = "local:vztmpl/{config.get('ostemplate', 'ubuntu-22.04-standard_22.04-1_amd64.tar.zst')}"
  unprivileged    = {str(config.get('unprivileged', '1') == '1').lower()}
  onboot          = {str(config.get('onboot', '0') == '1').lower()}
  start           = {str(container["status"] == "running").lower()}
  description     = "Container imported from existing infrastructure"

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

        return content

    def generate_vms_tf(self, vms):
        """Generate vms.tf"""
        content = f'''# Generated VM Configuration
# Generated at: {self.timestamp}
# Found {len(vms)} VMs

'''

        for vm in vms:
            vmid = vm["vmid"]
            name = vm["name"]
            print(f"Processing VM {vmid} - {name}")

            config = self.get_vm_config(vmid)

            content += f'''
# VM {vmid} - {name}
resource "proxmox_vm_qemu" "vm_{vmid}" {{
  target_node = "{config.get('node', 'proxmox')}"
  name        = "{name}"
  vmid        = {vmid}
  desc        = "VM imported from existing infrastructure"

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

  # Note: Disk and network configurations need manual review
  # The following resources are ignored to prevent conflicts
  lifecycle {{
    ignore_changes = [
      network,
      disk,
    ]
  }}
}}
'''

        return content

    def generate_variables_tf(self):
        """Generate variables.tf"""
        return f'''# Variables for Proxmox Infrastructure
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

    def generate_tfvars_example(self):
        """Generate terraform.tfvars.example"""
        return f'''# Terraform Variables Example
# Generated at: {self.timestamp}
# Copy this file to terraform.tfvars and update with your values

proxmox_api_url          = "https://{self.proxmox_host}:8006/api2/json"
proxmox_api_token_id     = "your-token-id@pam!your-token-name"
proxmox_api_token_secret = "your-secret-token-value"
proxmox_node            = "proxmox"
'''

    def generate_summary_md(self, containers, vms, storage_configs):
        """Generate analysis summary"""
        content = f'''# Proxmox Infrastructure Analysis Summary
Generated at: {self.timestamp}
Proxmox Host: {self.proxmox_host}

## Infrastructure Overview
- **Containers**: {len(containers)}
- **VMs**: {len(vms)}
- **Storage**: {len(storage_configs)}

## Containers Found ({len(containers)})
'''

        for container in containers:
            config = self.get_container_config(container["vmid"])
            content += f'''
### {container["name"]} (ID: {container["vmid"]})
- **Status**: {container["status"]}
- **Memory**: {config.get('memory', 'N/A')} MB
- **Cores**: {config.get('cores', 'N/A')}
- **Template**: {config.get('ostemplate', 'N/A')}
- **Node**: {config.get('node', 'N/A')}
- **Unprivileged**: {config.get('unprivileged', 'N/A')}
- **Root FS**: {config.get('rootfs', 'N/A')}
'''

        content += f'''
## VMs Found ({len(vms)})
'''

        for vm in vms:
            config = self.get_vm_config(vm["vmid"])
            content += f'''
### {vm["name"]} (ID: {vm["vmid"]})
- **Status**: {vm["status"]}
- **Memory**: {config.get('memory', 'N/A')} MB
- **Cores**: {config.get('cores', 'N/A')}
- **Sockets**: {config.get('sockets', 'N/A')}
- **OS Type**: {config.get('ostype', 'N/A')}
- **Boot**: {config.get('boot', 'N/A')}
'''

        content += f'''
## Storage Configuration ({len(storage_configs)})
'''

        for storage in storage_configs:
            content += f'''
### {storage["name"]} ({storage["type"]})
- **Status**: {storage["status"]}
- **Total**: {storage["total"]}
- **Used**: {storage["used"]}
- **Available**: {storage["available"]}
'''

        content += '''
## Generated Files
- `main.tf` - Main Terraform configuration
- `variables.tf` - Variable definitions
- `containers.tf` - Container resources
- `vms.tf` - VM resources
- `terraform.tfvars.example` - Example variables file
- `analysis_summary.md` - This summary file

## Next Steps
1. **Review generated files**: Check all the generated Terraform files
2. **Setup credentials**: Copy `terraform.tfvars.example` to `terraform.tfvars`
3. **Update variables**: Edit `terraform.tfvars` with your actual API credentials
4. **Initialize Terraform**: Run `terraform init` in this directory
5. **Plan deployment**: Run `terraform plan` to review changes
6. **Customize as needed**: Modify resource configurations for your requirements
7. **Apply changes**: Run `terraform apply` to manage infrastructure

## Important Notes
- The generated configurations are based on the current state of your infrastructure
- Network configurations may need manual adjustment
- VM disk configurations require manual review and configuration
- Always test in a non-production environment first
- Consider using `terraform import` for existing resources instead of recreating them

## API Token Setup
To use this configuration, you'll need to create an API token in Proxmox:
1. Go to Datacenter → Permissions → API Tokens
2. Create a new token with appropriate permissions
3. Update the `terraform.tfvars` file with your token details
'''

        return content

    def run_analysis(self):
        """Run the complete analysis"""
        print(f"Starting Proxmox infrastructure analysis...")
        print(f"Host: {self.proxmox_host}")
        print(f"User: {self.proxmox_user}")
        print(f"Output: {self.output_dir}")
        print("-" * 50)

        try:
            # Analyze infrastructure
            containers = self.analyze_containers()
            vms = self.analyze_vms()
            storage_configs = self.analyze_storage()

            print("-" * 50)
            print("Generating Terraform files...")

            # Generate Terraform files
            files = {
                "main.tf": self.generate_main_tf(),
                "variables.tf": self.generate_variables_tf(),
                "containers.tf": self.generate_containers_tf(containers),
                "vms.tf": self.generate_vms_tf(vms),
                "terraform.tfvars.example": self.generate_tfvars_example(),
                "analysis_summary.md": self.generate_summary_md(containers, vms, storage_configs)
            }

            # Write files
            for filename, content in files.items():
                filepath = os.path.join(self.output_dir, filename)
                with open(filepath, 'w') as f:
                    f.write(content)
                print(f"Generated: {filepath}")

            print("-" * 50)
            print("Analysis complete!")
            print(f"Files generated in: {self.output_dir}")
            print("\nNext steps:")
            print("1. Review the generated files")
            print("2. Copy terraform.tfvars.example to terraform.tfvars")
            print("3. Update terraform.tfvars with your API credentials")
            print("4. Run 'terraform init' and 'terraform plan'")

        except Exception as e:
            print(f"Error during analysis: {e}")
            sys.exit(1)

def main():
    if len(sys.argv) < 3:
        print("Usage: python3 analyze-proxmox-standalone.py <proxmox_host> <proxmox_user> [output_dir]")
        print("Example: python3 analyze-proxmox-standalone.py 192.168.4.30 root ./generated")
        sys.exit(1)

    proxmox_host = sys.argv[1]
    proxmox_user = sys.argv[2]
    output_dir = sys.argv[3] if len(sys.argv) > 3 else None

    analyzer = ProxmoxAnalyzer(proxmox_host, proxmox_user, output_dir)
    analyzer.run_analysis()

if __name__ == "__main__":
    main()
