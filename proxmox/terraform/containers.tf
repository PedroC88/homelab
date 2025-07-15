# Container Resource Definitions
# This file contains the resource definitions for LXC containers

# Download the OS template if it doesn't exist
resource "proxmox_virtual_environment_download_file" "container_template" {
  content_type = "vztmpl"
  datastore_id = "local"
  node_name    = var.proxmox_node
  url          = "http://download.proxmox.com/images/system/${var.container_template}"
  file_name    = var.container_template
}

resource "proxmox_virtual_environment_container" "container" {
  depends_on = [proxmox_virtual_environment_download_file.container_template]

  node_name = var.proxmox_node
  vm_id = var.container_id
  description = var.container_description
  cpu {
    architecture = "amd64"
    cores        = var.container_cores
  }
  memory {
    dedicated = var.container_memory
  }
  disk {
    datastore_id = var.container_storage
    size         = var.container_storage_size
  }
  network_interface {
    name   = "eth0"
    bridge = "vmbr0"
    enabled = true
  }
  operating_system {
    template_file_id = proxmox_virtual_environment_download_file.container_template.id
  }
  initialization {
    hostname = var.container_hostname
    ip_config {
      ipv4 {
        address = "${var.network_subnet}.${var.container_id}/${var.network_netmask}"
        gateway = var.network_gateway
      }
    }
  }
  features {
    nesting = true
  }
  start_on_boot = var.container_onboot
  started = var.container_start
  unprivileged = var.container_unprivileged
}

################# target_node     = var.proxmox_node
################# hostname        = var.container_hostname
################# vmid            = var.container_id
################# ostemplate      = var.container_template
################# unprivileged    = var.container_unprivileged
################# onboot          = var.container_onboot
################# start           = var.container_start
################# description     = var.container_description

################# # Resource allocation
################# cores  = var.container_cores
################# memory = var.container_memory

################# # Root filesystem
################# rootfs {
#################   storage = var.container_storage
#################   size    = var.container_storage_size
################# }

################# # Network configuration
################# network {
#################   name   = "eth0"
#################   bridge = "vmbr0"
#################   ip     = "${var.network_subnet}.${var.container_id}/${var.network_netmask}"
#################   gw     = var.network_gateway
################# }

################# # Features
################# features {
#################   nesting = true
################# }
#################}
