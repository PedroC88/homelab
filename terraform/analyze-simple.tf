# Simplified Proxmox Infrastructure Analysis
# This script can be run directly without template dependencies

terraform {
  required_version = ">= 1.0"
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.1"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.1"
    }
  }
}

# Local values
locals {
  timestamp = formatdate("YYYY-MM-DD_hhmm", timestamp())
  output_dir = "${path.module}/generated"
}

# Create output directory
resource "local_file" "create_output_dir" {
  content  = "# Generated Proxmox infrastructure analysis\n# Generated at: ${local.timestamp}\n"
  filename = "${local.output_dir}/README.md"
}

# Create the analysis script directly
resource "local_file" "analysis_script" {
  content = <<-EOF
#!/usr/bin/env python3
"""
Proxmox Infrastructure Analysis Script
"""

import subprocess
import json
import os
import sys
import re
from datetime import datetime

class ProxmoxAnalyzer:
    def __init__(self, proxmox_host, proxmox_user, output_dir, timestamp):
        self.proxmox_host = proxmox_host
        self.proxmox_user = proxmox_user
        self.output_dir = output_dir
        self.timestamp = timestamp
        self.containers = []
        self.vms = []
        self.storage_configs = []

        os.makedirs(self.output_dir, exist_ok=True)

    def run_ssh_command(self, cmd):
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
        cmd = f"pct config {vmid}"
        config_output = self.run_ssh_command(cmd)

        config = {}
        for line in config_output.split('\n'):
            if ':' in line and not line.startswith('#'):
                key, value = line.split(':', 1)
                config[key.strip()] = value.strip()

        return config

    def get_vm_config(self, vmid):
        cmd = f"qm config {vmid}"
        config_output = self.run_ssh_command(cmd)

        config = {}
        for line in config_output.split('\n'):
            if ':' in line and not line.startswith('#'):
                key, value = line.split(':', 1)
                config[key.strip()] = value.strip()

        return config

    def analyze_containers(self):
        # Get container list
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

        return containers

    def analyze_vms(self):
        # Get VM list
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

        return vms

    def analyze_storage(self):
        # Get storage status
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

        return storage_configs

    def generate_terraform_files(self):
        # Generate main.tf
        main_tf = f'''# Generated Proxmox Infrastructure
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

provider "proxmox" {{
  pm_api_url          = var.proxmox_api_url
  pm_api_token_id     = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure     = true
  pm_debug            = false
  pm_timeout          = 600
}}
'''

        # Generate containers.tf
        containers_tf = f'''# Generated Container Configuration
# Generated at: {self.timestamp}

'''

        for container in self.containers:
            vmid = container["vmid"]
            name = container["name"]
            config = self.get_container_config(vmid)

            # Parse rootfs
            rootfs = config.get('rootfs', 'local-lvm:8')
            storage = rootfs.split(':')[0] if ':' in rootfs else 'local-lvm'
            size = rootfs.split(':')[1] if ':' in rootfs and len(rootfs.split(':')) > 1 else '8'

            containers_tf += f'''
resource "proxmox_lxc" "container_{vmid}" {{
  target_node     = "{config.get('node', 'proxmox')}"
  hostname        = "{name}"
  vmid            = {vmid}
  ostemplate      = "local:vztmpl/{config.get('ostemplate', 'ubuntu-22.04-standard_22.04-1_amd64.tar.zst')}"
  unprivileged    = {str(config.get('unprivileged', '1') == '1').lower()}
  onboot          = {str(config.get('onboot', '0') == '1').lower()}
  start           = {str(container["status"] == "running").lower()}
  description     = "Container imported from existing infrastructure"

  cores  = {config.get('cores', '1')}
  memory = {config.get('memory', '512')}

  rootfs {{
    storage = "{storage}"
    size    = "{size}G"
  }}

  network {{
    name   = "eth0"
    bridge = "vmbr0"
    ip     = "dhcp"
  }}

  features {{
    nesting = true
  }}
}}
'''

        # Generate VMs.tf
        vms_tf = f'''# Generated VM Configuration
# Generated at: {self.timestamp}

'''

        for vm in self.vms:
            vmid = vm["vmid"]
            name = vm["name"]
            config = self.get_vm_config(vmid)

            vms_tf += f'''
resource "proxmox_vm_qemu" "vm_{vmid}" {{
  target_node = "{config.get('node', 'proxmox')}"
  name        = "{name}"
  vmid        = {vmid}
  desc        = "VM imported from existing infrastructure"

  cores   = {config.get('cores', '1')}
  memory  = {config.get('memory', '1024')}

  boot    = "{config.get('boot', 'order=scsi0;ide2;net0')}"
  onboot  = {str(config.get('onboot', '0') == '1').lower()}

  os_type = "{config.get('ostype', 'l26')}"
  agent   = {str(config.get('agent', '0') == '1').lower()}

  # Note: Disk and network configurations need manual review
  lifecycle {{
    ignore_changes = [
      network,
      disk,
    ]
  }}
}}
'''

        # Generate variables.tf
        variables_tf = f'''# Variables for Proxmox Infrastructure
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

        # Generate terraform.tfvars.example
        tfvars_example = f'''# Terraform Variables Example
# Copy this file to terraform.tfvars and update with your values

proxmox_api_url          = "https://{self.proxmox_host}:8006/api2/json"
proxmox_api_token_id     = "your-token-id@pam!your-token-name"
proxmox_api_token_secret = "your-secret-token-value"
proxmox_node            = "proxmox"
'''

        # Generate summary
        summary = f'''# Proxmox Infrastructure Analysis Summary
Generated at: {self.timestamp}

## Infrastructure Overview
- **Containers**: {len(self.containers)}
- **VMs**: {len(self.vms)}
- **Storage**: {len(self.storage_configs)}

## Containers Found
'''

        for container in self.containers:
            config = self.get_container_config(container["vmid"])
            summary += f'''
### {container["name"]} (ID: {container["vmid"]})
- Status: {container["status"]}
- Memory: {config.get('memory', 'N/A')} MB
- Cores: {config.get('cores', 'N/A')}
- Template: {config.get('ostemplate', 'N/A')}
'''

        summary += f'''
## VMs Found
'''

        for vm in self.vms:
            config = self.get_vm_config(vm["vmid"])
            summary += f'''
### {vm["name"]} (ID: {vm["vmid"]})
- Status: {vm["status"]}
- Memory: {config.get('memory', 'N/A')} MB
- Cores: {config.get('cores', 'N/A')}
- OS Type: {config.get('ostype', 'N/A')}
'''

        summary += f'''
## Storage Configuration
'''

        for storage in self.storage_configs:
            summary += f'''
### {storage["name"]} ({storage["type"]})
- Status: {storage["status"]}
- Total: {storage["total"]}
- Used: {storage["used"]}
- Available: {storage["available"]}
'''

        summary += '''
## Next Steps
1. Review generated Terraform files
2. Copy terraform.tfvars.example to terraform.tfvars
3. Update terraform.tfvars with your API credentials
4. Run terraform init
5. Run terraform plan to review changes
6. Customize configurations as needed
7. Run terraform apply to manage infrastructure
'''

        # Write all files
        with open(f"{self.output_dir}/main.tf", "w") as f:
            f.write(main_tf)

        with open(f"{self.output_dir}/containers.tf", "w") as f:
            f.write(containers_tf)

        with open(f"{self.output_dir}/vms.tf", "w") as f:
            f.write(vms_tf)

        with open(f"{self.output_dir}/variables.tf", "w") as f:
            f.write(variables_tf)

        with open(f"{self.output_dir}/terraform.tfvars.example", "w") as f:
            f.write(tfvars_example)

        with open(f"{self.output_dir}/analysis_summary.md", "w") as f:
            f.write(summary)

        print("Analysis complete! Generated files:")
        print(f"  - {self.output_dir}/main.tf")
        print(f"  - {self.output_dir}/containers.tf")
        print(f"  - {self.output_dir}/vms.tf")
        print(f"  - {self.output_dir}/variables.tf")
        print(f"  - {self.output_dir}/terraform.tfvars.example")
        print(f"  - {self.output_dir}/analysis_summary.md")

    def run_analysis(self):
        print("Starting Proxmox infrastructure analysis...")

        self.containers = self.analyze_containers()
        self.vms = self.analyze_vms()
        self.storage_configs = self.analyze_storage()

        print(f"Found {len(self.containers)} containers, {len(self.vms)} VMs, {len(self.storage_configs)} storage configs")

        self.generate_terraform_files()

if __name__ == "__main__":
    # Configuration - update these values
    proxmox_host = "${var.proxmox_host}"
    proxmox_user = "${var.proxmox_ssh_user}"
    output_dir = "${local.output_dir}"
    timestamp = "${local.timestamp}"

    analyzer = ProxmoxAnalyzer(proxmox_host, proxmox_user, output_dir, timestamp)
    analyzer.run_analysis()
EOF

  filename = "${path.module}/scripts/analyze-proxmox-simple.py"
  depends_on = [local_file.create_output_dir]
}

# Execute the analysis
resource "null_resource" "run_analysis" {
  depends_on = [local_file.analysis_script]

  triggers = {
    timestamp = local.timestamp
  }

  provisioner "local-exec" {
    command = <<-EOT
      echo "Starting Proxmox infrastructure analysis..."

      # Create output directory
      mkdir -p ${local.output_dir}

      # Run the analysis
      python3 ${path.module}/scripts/analyze-proxmox-simple.py

      echo "Analysis complete!"
    EOT
  }
}

# Output the results
output "analysis_complete" {
  value = "Infrastructure analysis complete! Check the '${local.output_dir}' directory for generated files."
  depends_on = [null_resource.run_analysis]
}

output "generated_files" {
  value = {
    main_tf           = "${local.output_dir}/main.tf"
    containers_tf     = "${local.output_dir}/containers.tf"
    vms_tf           = "${local.output_dir}/vms.tf"
    variables_tf     = "${local.output_dir}/variables.tf"
    terraform_tfvars = "${local.output_dir}/terraform.tfvars.example"
    summary_md       = "${local.output_dir}/analysis_summary.md"
  }
  depends_on = [null_resource.run_analysis]
}

output "next_steps" {
  value = <<-EOT
    Next steps:
    1. Review the generated files in ${local.output_dir}/
    2. Copy terraform.tfvars.example to terraform.tfvars
    3. Update terraform.tfvars with your actual API credentials
    4. Run 'terraform init' in the generated directory
    5. Run 'terraform plan' to review what would be created
    6. Customize the generated resources as needed
    7. Run 'terraform apply' to manage your infrastructure
  EOT
  depends_on = [null_resource.run_analysis]
}
