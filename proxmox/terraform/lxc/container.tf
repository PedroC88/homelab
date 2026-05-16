# Container Resource Definitions for Proxmox
# This file contains the resource definitions for LXC containers in Proxmox using Terraform.

# Download the OS template if it doesn't exist
resource "proxmox_virtual_environment_download_file" "container_template" {
  content_type        = "vztmpl"
  datastore_id        = "local"
  node_name           = var.proxmox_node
  url                 = "http://download.proxmox.com/images/system/${var.container_template}"
  file_name           = var.container_template
  overwrite           = false
  overwrite_unmanaged = true
  # If the file is still always redownloaded, this may be a provider limitation.
  # Ensure your provider is up to date and check for open issues regarding this resource.
}

resource "proxmox_virtual_environment_container" "container" {
  depends_on = [proxmox_virtual_environment_download_file.container_template]

  node_name   = var.proxmox_node
  vm_id       = var.container_id
  description = var.container_description
  cpu {
    architecture = "amd64"
    cores        = var.container_cores
  }
  memory {
    dedicated = var.container_memory
    swap      = var.container_swap
  }
  disk {
    datastore_id = var.container_storage
    size         = var.container_storage_size
  }
  network_interface {
    name     = "eth0"
    bridge   = "vmbr0"
    mac_address = var.container_mac_address
    enabled  = true
    firewall = true
  }
  operating_system {
    template_file_id = proxmox_virtual_environment_download_file.container_template.id
    //TODO: This must be set in a variable
    type = "ubuntu"
  }
  initialization {
    hostname = var.container_hostname
    ip_config {
      ipv4 {
        address = "${var.network_subnet}.${var.container_id}/${var.network_netmask}"
        gateway = var.network_gateway != "" ? var.network_gateway : var.network_default_gateway
      }
    }
  }
  features {
    nesting = var.container_nesting
  }
  start_on_boot = var.container_onboot
  started       = false
  unprivileged  = var.container_unprivileged
  environment_variables = var.container_environment_variables
}
