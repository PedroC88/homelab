# Root Terraform Configuration
# This file includes all resource definitions

# Import the provider configuration
terraform {
  required_providers {
    proxmox = {
      source  = "telmate/proxmox"
      version = "~> 2.9"
    }
  }
}

# Configure the Proxmox Provider
provider "proxmox" {
  pm_api_url = var.proxmox_api_url
  pm_api_token_id = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure = true
}

# Import container resources
resource "proxmox_lxc" "container" {
  target_node     = var.proxmox_node
  hostname        = var.container_hostname
  vmid            = var.container_id
  ostemplate      = var.container_template
  unprivileged    = var.container_unprivileged
  onboot          = var.container_onboot
  start           = var.container_start
  description     = var.container_description

  # Resource allocation
  cores  = var.container_cores
  memory = var.container_memory

  # Root filesystem
  rootfs {
    storage = var.container_storage
    size    = var.container_storage_size
  }

  # Network configuration
  network {
    name   = "eth0"
    bridge = "vmbr0"
    ip     = "${var.network_subnet}.${var.container_id}/${var.network_netmask}"
    gw     = var.network_gateway
  }

  # Features
  features {
    nesting = true
  }
}
