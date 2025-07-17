# Virtual Machine Definition for Proxmox
# This file defines the configuration for a virtual machine in Proxmox using Terraform.

#Upload the disk image to Proxmox directory storage (supports qcow2)
resource "proxmox_virtual_environment_file" "vm_template" {
  content_type = "import"
  datastore_id = "local"
  node_name    = var.proxmox_node
  source_file {
    path = var.vm_disk_0_img_path
  }
}

resource "proxmox_virtual_environment_vm" "vm" {
  node_name      = var.proxmox_node
  vm_id          = var.vm_id
  name           = var.vm_hostname
  description    = var.vm_description
  bios           = var.vm_bios_type
  operating_system {
    type         = var.vm_os_type
  }
  cpu {
    type         = "x86-64-v2-AES"
    sockets      = 1
    cores        = var.vm_cores
  }
  memory {
    floating     = var.vm_memory
  }
  network_device {
    bridge       = "vmbr0"
  }
  initialization {
    ip_config {
      ipv4 {
        address  = "${var.network_subnet}.${var.vm_id}/${var.network_netmask}"
        gateway  = var.network_gateway
      }
    }
  }
  disk {
    datastore_id = var.vm_storage
    import_from  = proxmox_virtual_environment_file.vm_template.id
    file_format  = "raw"
    interface    = "scsi0"
    size         = var.vm_storage_size
  }
  efi_disk {
    datastore_id = var.vm_storage
    type         = "4m"
    file_format  = "raw"
  }
  on_boot        = var.vm_onboot
  started        = false
}