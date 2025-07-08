# Simplified Proxmox infrastructure analysis script
# This script analyzes existing Proxmox containers and generates Terraform configuration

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

# Local values for processing
locals {
  timestamp  = formatdate("YYYY-MM-DD_hhmm", timestamp())
  output_dir = "${path.module}/generated"
}

# Create output directory
resource "local_file" "create_output_dir" {
  content  = "# Generated Proxmox infrastructure analysis\n# Generated at: ${local.timestamp}\n"
  filename = "${local.output_dir}/README.md"
}

# Analyze existing containers
resource "null_resource" "analyze_containers" {
  depends_on = [local_file.create_output_dir]

  triggers = {
    timestamp = local.timestamp
  }

  provisioner "local-exec" {
    command = <<-EOT
      mkdir -p ${local.output_dir}

      echo "Analyzing Proxmox infrastructure..."

      # Get list of containers
      ssh -o StrictHostKeyChecking=no ${var.proxmox_ssh_user}@${var.proxmox_host} "pct list" > ${local.output_dir}/containers_raw.txt

      # Get list of VMs
      ssh -o StrictHostKeyChecking=no ${var.proxmox_ssh_user}@${var.proxmox_host} "qm list" > ${local.output_dir}/vms_raw.txt

      # Get storage info
      ssh -o StrictHostKeyChecking=no ${var.proxmox_ssh_user}@${var.proxmox_host} "pvesm status" > ${local.output_dir}/storage_raw.txt

      # Get available templates
      ssh -o StrictHostKeyChecking=no ${var.proxmox_ssh_user}@${var.proxmox_host} "pveam available" > ${local.output_dir}/templates_available.txt

      # Get installed templates
      ssh -o StrictHostKeyChecking=no ${var.proxmox_ssh_user}@${var.proxmox_host} "pveam list local" > ${local.output_dir}/templates_installed.txt

      echo "Raw data collection complete."
    EOT
  }
}

# Generate detailed container configurations
resource "null_resource" "generate_container_configs" {
  depends_on = [null_resource.analyze_containers]

  provisioner "local-exec" {
    command = <<-EOT
      # Process container list and generate configs for each
      tail -n +2 ${local.output_dir}/containers_raw.txt | while read line; do
        if [ -n "$line" ]; then
          VMID=$(echo "$line" | awk '{print $1}')
          STATUS=$(echo "$line" | awk '{print $2}')
          NAME=$(echo "$line" | awk '{print $3}')

          if [ -n "$VMID" ] && [ "$VMID" != "VMID" ]; then
            echo "Processing container $VMID ($NAME)..."

            # Get detailed config for this container
            ssh -o StrictHostKeyChecking=no ${var.proxmox_ssh_user}@${var.proxmox_host} "pct config $VMID" > ${local.output_dir}/container_$VMID.config

            # Generate basic Terraform config
            cat > ${local.output_dir}/container_$VMID.tf << EOF
# Container $VMID - $NAME
# Status: $STATUS
resource "proxmox_lxc" "container_$VMID" {
  target_node     = "${var.proxmox_node}"
  hostname        = "$NAME"
  vmid            = $VMID
  unprivileged    = true
  onboot          = false
  start           = $([ "$STATUS" = "running" ] && echo "true" || echo "false")
  description     = "Imported from existing container $VMID"

  # Note: Update these values based on the actual configuration in container_$VMID.config
  cores  = 1
  memory = 512

  rootfs {
    storage = "local-lvm"
    size    = "8G"
  }

  network {
    name   = "eth0"
    bridge = "vmbr0"
    ip     = "dhcp"
  }

  features {
    nesting = true
  }
}
EOF
          fi
        fi
      done

      echo "Container configurations generated."
    EOT
  }
}

# Generate summary report
resource "local_file" "analysis_summary" {
  depends_on = [null_resource.generate_container_configs]

  content = <<-EOT
# Proxmox Infrastructure Analysis Summary
Generated at: ${local.timestamp}

## Analysis Files Generated

### Raw Data Files:
- `containers_raw.txt` - List of all containers
- `vms_raw.txt` - List of all VMs
- `storage_raw.txt` - Storage status
- `templates_available.txt` - Available templates
- `templates_installed.txt` - Installed templates

### Container Configurations:
- `container_*.config` - Detailed configuration for each container
- `container_*.tf` - Generated Terraform configuration for each container

## Next Steps

1. Review the generated `container_*.tf` files in the `generated` directory
2. Update the resource configurations with actual values from the `.config` files
3. Combine the individual `.tf` files into a main infrastructure file
4. Test the configurations with `terraform plan`

## Manual Configuration Required

The generated Terraform files contain placeholder values. You'll need to:

1. **Update resource allocations** (CPU, memory, disk size) from the `.config` files
2. **Configure networking** with actual IP addresses and network settings
3. **Set correct OS templates** based on what's actually installed
4. **Add any custom configurations** like mount points, features, etc.

## Example Usage

```bash
# Copy generated files to your terraform directory
cp generated/container_*.tf ./

# Initialize terraform
terraform init

# Review the plan
terraform plan

# Apply if everything looks correct
terraform apply
```

## Configuration Notes

- All containers are set to `unprivileged = true` by default
- Network is set to DHCP by default - update with static IPs if needed
- Storage is set to `local-lvm` by default - update based on your setup
- Check the `.config` files for actual mounted volumes and features

EOT

  filename = "${local.output_dir}/ANALYSIS_SUMMARY.md"
}

# Generate a combined infrastructure file
resource "local_file" "combined_infrastructure" {
  depends_on = [null_resource.generate_container_configs]

  content = <<-EOT
# Combined Proxmox Infrastructure
# Generated from existing infrastructure analysis at: ${local.timestamp}
#
# IMPORTANT: This file contains placeholder values!
# Review and update all configurations before applying.

terraform {
  required_version = ">= 1.0"
  required_providers {
    proxmox = {
      source  = "telmate/proxmox"
      version = "~> 2.9"
    }
  }
}

provider "proxmox" {
  pm_api_url          = var.proxmox_api_url
  pm_api_token_id     = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure     = true
  pm_debug            = false
  pm_timeout          = 600
}

# Variables
variable "proxmox_api_url" {
  description = "Proxmox API URL"
  type        = string
}

variable "proxmox_api_token_id" {
  description = "Proxmox API Token ID"
  type        = string
}

variable "proxmox_api_token_secret" {
  description = "Proxmox API Token Secret"
  type        = string
  sensitive   = true
}

variable "proxmox_node" {
  description = "Proxmox node name"
  type        = string
  default     = "${var.proxmox_node}"
}

# NOTE: Individual container configurations will be appended here
# Check the individual container_*.tf files for specific configurations
# You'll need to manually copy and update them in this file

EOT

  filename = "${local.output_dir}/combined_infrastructure.tf"
}

# Outputs
output "analysis_complete" {
  value = "Infrastructure analysis complete! Check the 'generated' directory for results."
  depends_on = [
    local_file.analysis_summary,
    local_file.combined_infrastructure
  ]
}

output "generated_files" {
  value = {
    summary_file      = "${local.output_dir}/ANALYSIS_SUMMARY.md"
    combined_tf       = "${local.output_dir}/combined_infrastructure.tf"
    raw_data_dir      = local.output_dir
    individual_configs = "${local.output_dir}/container_*.tf"
  }
  depends_on = [
    local_file.analysis_summary,
    local_file.combined_infrastructure
  ]
}

output "next_steps" {
  value = [
    "1. Review generated files in the 'generated' directory",
    "2. Update container configurations with actual values from .config files",
    "3. Copy and customize the Terraform files for your infrastructure",
    "4. Test with 'terraform plan' before applying"
  ]
  depends_on = [
    local_file.analysis_summary,
    local_file.combined_infrastructure
  ]
}
