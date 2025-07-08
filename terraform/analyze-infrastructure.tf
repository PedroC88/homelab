# Comprehensive Proxmox Infrastructure Analysis and Code Generation
# This script analyzes existing Proxmox infrastructure and generates Terraform code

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
    null = {
      source  = "hashicorp/null"
      version = "~> 3.1"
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

# Local values for processing
locals {
  timestamp = formatdate("YYYY-MM-DD_hhmm", timestamp())
  output_dir = "${path.module}/generated"

  # Analysis scripts
  analysis_script = templatefile("${path.module}/scripts/analyze-proxmox.py", {
    proxmox_host = var.proxmox_host
    proxmox_user = var.proxmox_ssh_user
    output_dir   = local.output_dir
    timestamp    = local.timestamp
  })
}

# Create output directory
resource "local_file" "create_output_dir" {
  content  = "# Generated Proxmox infrastructure analysis\n# Generated at: ${local.timestamp}\n"
  filename = "${local.output_dir}/README.md"
}

# Create Python analysis script
resource "local_file" "analysis_script" {
  content  = local.analysis_script
  filename = "${path.module}/scripts/analyze-proxmox.py"
  depends_on = [local_file.create_output_dir]
}

# Execute comprehensive Proxmox analysis
resource "null_resource" "analyze_infrastructure" {
  depends_on = [local_file.analysis_script]

  triggers = {
    timestamp = local.timestamp
  }

  provisioner "local-exec" {
    command = <<-EOT
      # Ensure output directory exists
      mkdir -p ${local.output_dir}
      mkdir -p ${path.module}/scripts

      # Execute comprehensive analysis
      echo "Starting comprehensive Proxmox infrastructure analysis..."

      # Basic system information
      echo "Gathering system information..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pveversion --verbose" > ${local.output_dir}/system_version.txt
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pvesh get /nodes" > ${local.output_dir}/nodes_info.json

      # Container information
      echo "Analyzing containers..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pct list" > ${local.output_dir}/containers_list.txt

      # VM information
      echo "Analyzing VMs..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "qm list" > ${local.output_dir}/vms_list.txt

      # Template information
      echo "Analyzing templates..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pveam available" > ${local.output_dir}/available_templates.txt
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pveam list local" > ${local.output_dir}/installed_templates.txt

      # Storage information
      echo "Analyzing storage..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pvesm status" > ${local.output_dir}/storage_status.txt
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pvesh get /storage" > ${local.output_dir}/storage_config.json

      # Network information
      echo "Analyzing network configuration..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "ip addr show" > ${local.output_dir}/network_interfaces.txt
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "brctl show" > ${local.output_dir}/bridge_info.txt

      # User and permissions
      echo "Analyzing users and permissions..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pveum user list" > ${local.output_dir}/users_list.txt
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pveum group list" > ${local.output_dir}/groups_list.txt

      # Backup information
      echo "Analyzing backup configuration..."
      ssh ${var.proxmox_ssh_user}@${var.proxmox_host} "pvesh get /cluster/backup" > ${local.output_dir}/backup_config.json

      echo "Basic data collection complete!"
    EOT
  }
}

# Generate detailed analysis and Terraform code
resource "null_resource" "generate_terraform_code" {
  depends_on = [null_resource.analyze_infrastructure]

  provisioner "local-exec" {
    command = <<-EOT
      # Execute Python analysis script
      python3 ${path.module}/scripts/analyze-proxmox.py
    EOT
  }
}

# Output information about the analysis
output "analysis_complete" {
  value = "Infrastructure analysis complete! Check the '${local.output_dir}' directory for generated files."
  depends_on = [null_resource.generate_terraform_code]
}

output "generated_files" {
  value = {
    containers_tf     = "${local.output_dir}/containers.tf"
    vms_tf           = "${local.output_dir}/vms.tf"
    storage_tf       = "${local.output_dir}/storage.tf"
    network_tf       = "${local.output_dir}/network.tf"
    users_tf         = "${local.output_dir}/users.tf"
    main_tf          = "${local.output_dir}/main.tf"
    variables_tf     = "${local.output_dir}/variables.tf"
    terraform_tfvars = "${local.output_dir}/terraform.tfvars.example"
    summary_md       = "${local.output_dir}/analysis_summary.md"
    raw_data_dir     = local.output_dir
  }
  depends_on = [null_resource.generate_terraform_code]
}

output "next_steps" {
  value = <<-EOT
    Next steps:
    1. Review the generated files in ${local.output_dir}/
    2. Copy ${local.output_dir}/terraform.tfvars.example to terraform.tfvars
    3. Update terraform.tfvars with your actual values
    4. Run 'terraform init' in the generated directory
    5. Run 'terraform plan' to see what would be created
    6. Customize the generated resources as needed
    7. Run 'terraform apply' to manage your infrastructure
  EOT
  depends_on = [null_resource.generate_terraform_code]
}
