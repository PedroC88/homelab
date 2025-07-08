# VM Resource Definitions
# This file contains the resource definitions for VMs (if needed in the future)

# Example VM resource (commented out for now)
# resource "proxmox_vm_qemu" "vm" {
#   name        = var.vm_name
#   target_node = var.proxmox_node
#   clone       = var.vm_template
#   full_clone  = true
#   cores       = var.vm_cores
#   memory      = var.vm_memory
#   scsihw      = "virtio-scsi-pci"
#   bootdisk    = "scsi0"
#
#   disk {
#     type    = "scsi"
#     storage = var.vm_storage
#     size    = var.vm_disk_size
#   }
#
#   network {
#     model  = "virtio"
#     bridge = "vmbr0"
#   }
# }
