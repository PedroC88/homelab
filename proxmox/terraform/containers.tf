# Container Resource Definitions
# This file contains the resource definitions for LXC containers

# Download the OS template if it doesn't exist
resource "null_resource" "download_template" {
  triggers = {
    template_name = var.container_template
    storage = var.container_storage
  }

  provisioner "local-exec" {
    command = <<-EOF
      # Extract template filename from full path (e.g., "local:vztmpl/ubuntu-22.04-standard_22.04-1_amd64.tar.zst" -> "ubuntu-22.04-standard_22.04-1_amd64.tar.zst")
      TEMPLATE_FILE=$(basename "${var.container_template}")

      # Check if template exists using pveam
      if ! pveam list ${var.container_storage} | grep -q "$TEMPLATE_FILE"; then
        echo "Template $TEMPLATE_FILE not found in storage ${var.container_storage}, downloading..."
        pveam update
        pveam download ${var.container_storage} "$TEMPLATE_FILE"
        echo "Template $TEMPLATE_FILE downloaded successfully"
      else
        echo "Template $TEMPLATE_FILE already exists in storage ${var.container_storage}"
      fi
    EOF

    environment = {
      PROXMOX_VE_ENDPOINT = var.proxmox_api_url
      PROXMOX_VE_API_TOKEN = "${var.proxmox_api_token_id}=${var.proxmox_api_token_secret}"
    }
  }
}

resource "proxmox_lxc" "container" {
  depends_on = [null_resource.download_template]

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
