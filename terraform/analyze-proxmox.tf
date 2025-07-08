# Terraform script to analyze existing Proxmox infrastructure
# This script reads existing containers and templates and generates infrastructure as code

terraform {
  required_version = ">= 1.0"
  required_providers {
    proxmox = {
      source  = "telmate/proxmox"
      version = "~> 2.9"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.1"
    }
  }
}

# Configure the Proxmox provider
provider "proxmox" {
  pm_api_url          = var.proxmox_api_url
  pm_api_token_id     = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure     = true
  pm_debug            = false
  pm_timeout          = 600
}

# Data source to get all nodes
data "proxmox_version" "version" {}

# Local values for processing
locals {
  # Generate timestamp for output files
  timestamp = formatdate("YYYY-MM-DD_hhmm", timestamp())

  # Output directory for generated files
  output_dir = "${path.module}/generated"
}

# Resource to create output directory
resource "local_file" "create_output_dir" {
  content  = "# Generated Proxmox infrastructure analysis\n# Generated at: ${local.timestamp}\n"
  filename = "${local.output_dir}/README.md"
}

# Null resource to execute proxmox analysis commands
resource "null_resource" "analyze_proxmox" {
  depends_on = [local_file.create_output_dir]

  # Trigger re-analysis when needed
  triggers = {
    timestamp = local.timestamp
  }

  # Execute commands to gather Proxmox information
  provisioner "local-exec" {
    command = <<-EOT
      # Create output directory
      mkdir -p ${local.output_dir}

      # Get list of all containers
      echo "Analyzing Proxmox containers..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pct list" > ${local.output_dir}/containers_list.txt

      # Get list of all VMs
      echo "Analyzing Proxmox VMs..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "qm list" > ${local.output_dir}/vms_list.txt

      # Get available templates
      echo "Analyzing available templates..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pveam available" > ${local.output_dir}/available_templates.txt

      # Get installed templates
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pveam list local" > ${local.output_dir}/installed_templates.txt

      # Get storage information
      echo "Analyzing storage configuration..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pvesm status" > ${local.output_dir}/storage_status.txt

      # Get network configuration
      echo "Analyzing network configuration..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "ip addr show" > ${local.output_dir}/network_config.txt

      # Get node information
      echo "Analyzing node information..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pvesh get /nodes" > ${local.output_dir}/nodes_info.txt

      echo "Analysis complete! Files saved in ${local.output_dir}/"
    EOT
  }
}

# Generate detailed container analysis
resource "null_resource" "analyze_containers" {
  depends_on = [null_resource.analyze_proxmox]

  provisioner "local-exec" {
    command = <<-EOT
      # Parse container information and generate detailed configs
      python3 << 'EOF'
import subprocess
import json
import os

output_dir = "${local.output_dir}"
proxmox_host = "${var.proxmox_host}"
proxmox_user = "${var.proxmox_ssh_user}"

def run_ssh_command(cmd):
    try:
        result = subprocess.run(
            ["ssh", f"{proxmox_user}@{proxmox_host}", cmd],
            capture_output=True, text=True, check=True
        )
        return result.stdout.strip()
    except subprocess.CalledProcessError as e:
        print(f"Error executing command: {cmd}")
        print(f"Error: {e.stderr}")
        return ""

def parse_container_list():
    containers = []
    try:
        with open(f"{output_dir}/containers_list.txt", "r") as f:
            lines = f.readlines()[1:]  # Skip header
            for line in lines:
                if line.strip():
                    parts = line.strip().split()
                    if len(parts) >= 3:
                        containers.append({
                            "vmid": parts[0],
                            "status": parts[1],
                            "name": parts[2] if len(parts) > 2 else f"ct-{parts[0]}"
                        })
    except FileNotFoundError:
        print("Container list not found")
    return containers

def get_container_config(vmid):
    cmd = f"pct config {vmid}"
    config_output = run_ssh_command(cmd)

    config = {}
    for line in config_output.split('\n'):
        if ':' in line and not line.startswith('#'):
            key, value = line.split(':', 1)
            config[key.strip()] = value.strip()

    return config

def generate_terraform_config():
    containers = parse_container_list()

    terraform_content = '''# Generated Terraform configuration for existing Proxmox containers
# Generated at: ''' + "${local.timestamp}" + '''

terraform {
  required_version = ">= 1.0"
  required_providers {
    proxmox = {
      source  = "telmate/proxmox"
      version = "~> 2.9"
    }
  }
}

'''

    for container in containers:
        vmid = container["vmid"]
        name = container["name"]
        config = get_container_config(vmid)

        if config:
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
    storage = "{config.get('rootfs', 'local-lvm:8').split(':')[0]}"
    size    = "{config.get('rootfs', 'local-lvm:8').split(':')[1] if ':' in config.get('rootfs', 'local-lvm:8') else '8'}G"
  }}

'''

            # Add network configuration if exists
            net_configs = [k for k in config.keys() if k.startswith('net')]
            for net_key in net_configs:
                net_value = config[net_key]
                if 'ip=' in net_value:
                    ip_part = [part for part in net_value.split(',') if part.strip().startswith('ip=')]
                    if ip_part:
                        ip_addr = ip_part[0].replace('ip=', '')
                        terraform_content += f'''
  # Network interface
  network {{
    name   = "eth0"
    bridge = "vmbr0"
    ip     = "{ip_addr}"
    gw     = "dhcp"
  }}
'''

            terraform_content += f'''
  # Features
  features {{
    nesting = true
  }}
}}

'''

    # Write the generated Terraform configuration
    with open(f"{output_dir}/generated_infrastructure.tf", "w") as f:
        f.write(terraform_content)

    print(f"Generated Terraform configuration saved to {output_dir}/generated_infrastructure.tf")

def generate_variables_file():
    variables_content = '''# Variables for generated Proxmox infrastructure
# Generated at: ''' + "${local.timestamp}" + '''

variable "proxmox_api_url" {
  description = "Proxmox API URL"
  type        = string
  default     = "''' + "${var.proxmox_api_url}" + '''"
}

variable "proxmox_api_token_id" {
  description = "Proxmox API Token ID"
  type        = string
  default     = "''' + "${var.proxmox_api_token_id}" + '''"
}

variable "proxmox_api_token_secret" {
  description = "Proxmox API Token Secret"
  type        = string
  sensitive   = true
  default     = "''' + "${var.proxmox_api_token_secret}" + '''"
}

variable "proxmox_node" {
  description = "Proxmox node name"
  type        = string
  default     = "proxmox"
}
'''

    with open(f"{output_dir}/variables.tf", "w") as f:
        f.write(variables_content)

    print(f"Generated variables file saved to {output_dir}/variables.tf")

def generate_summary():
    containers = parse_container_list()

    summary_content = f'''# Proxmox Infrastructure Analysis Summary
Generated at: {local.timestamp}

## Containers Found: {len(containers)}

'''

    for container in containers:
        config = get_container_config(container["vmid"])
        summary_content += f'''
### Container {container["vmid"]} - {container["name"]}
- Status: {container["status"]}
- Memory: {config.get('memory', 'N/A')} MB
- Cores: {config.get('cores', 'N/A')}
- Template: {config.get('ostemplate', 'N/A')}
- Node: {config.get('node', 'N/A')}
'''

    with open(f"{output_dir}/analysis_summary.md", "w") as f:
        f.write(summary_content)

    print(f"Analysis summary saved to {output_dir}/analysis_summary.md")

# Main execution
if __name__ == "__main__":
    generate_terraform_config()
    generate_variables_file()
    generate_summary()
    print("Infrastructure analysis complete!")

EOF
    EOT

    interpreter = ["bash", "-c"]
  }
}

# Output information about the analysis
output "analysis_complete" {
  value = "Infrastructure analysis complete! Check the '${local.output_dir}' directory for generated files."
  depends_on = [null_resource.analyze_containers]
}

output "generated_files" {
  value = {
    infrastructure_tf = "${local.output_dir}/generated_infrastructure.tf"
    variables_tf      = "${local.output_dir}/variables.tf"
    summary_md        = "${local.output_dir}/analysis_summary.md"
    raw_data_dir      = local.output_dir
  }
  depends_on = [null_resource.analyze_containers]
}
