# Container Resource Definitions
# This file contains the resource definitions for LXC containers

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
