# Main Terraform Configuration
# This file includes all the resource modules

module "containers" {
  source = "./resources"

  # Pass all variables to the module
  proxmox_api_url = var.proxmox_api_url
  proxmox_api_token_id = var.proxmox_api_token_id
  proxmox_api_token_secret = var.proxmox_api_token_secret
  proxmox_node = var.proxmox_node

  # Container configuration
  container_id = var.container_id
  container_hostname = var.container_hostname
  container_description = var.container_description
  container_template = var.container_template
  container_unprivileged = var.container_unprivileged
  container_onboot = var.container_onboot
  container_start = var.container_start
  container_storage = var.container_storage
  container_storage_size = var.container_storage_size
  container_memory = var.container_memory
  container_cores = var.container_cores

  # Network configuration
  network_subnet = var.network_subnet
  network_netmask = var.network_netmask
  network_gateway = var.network_gateway
}
