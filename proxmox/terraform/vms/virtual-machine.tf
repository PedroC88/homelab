# Virtual Machine Definition for Proxmox
# This file defines the configuration for a virtual machine in Proxmox using Terraform.

#Upload the disk image to Proxmox
resource "proxmox_virtual_environment_file" "vm_template" {
  content_type = "import"
  datastore_id = "local"
  node_name    = var.proxmox_node
  source_file {
    path = var.vm_disk_0_img_path
  }
}