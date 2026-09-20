# Virtual Machine Definition for Proxmox
# This file defines the configuration for a virtual machine in Proxmox using Terraform.

#Upload the disk image to Proxmox directory storage (supports qcow2)
resource "proxmox_virtual_environment_file" "vm_template" {
  content_type = var.vm_disk_0_content_type
  datastore_id = "local"
  node_name    = var.proxmox_node
  source_file {
    path       = var.vm_disk_0_img_path
  }
}

resource "proxmox_virtual_environment_vm" "vm" {
  # === VM IDENTITY AND SETTINGS ===
  node_name      = var.proxmox_node
  vm_id          = var.vm_id
  name           = var.vm_hostname
  description    = var.vm_description
  bios           = var.vm_bios_type
  machine        = var.vm_machine_type
  agent {
    enabled      = var.vm_qemu_agent_enabled
  }
  operating_system {
    type         = var.vm_os_type
  }

  # === CPU, GPU, MEMORY AND NETWORK ===
  cpu {
    type         = "x86-64-v2-AES"
    sockets      = 1
    cores        = var.vm_cores
  }
  memory {
    dedicated    = var.vm_memory_total
    floating     = var.vm_memory_floating
  }
  network_device {
    bridge       = "vmbr0"
    firewall     = true
    enabled      = true
    disconnected = false
    mac_address  = var.vm_network_mac_address
  }
  vga {
    type         = var.vm_vga_type
  }

  # ** Not sure how this affects other VM deployments, but I don't have time to test it right now. **
  # Required for Debian/Ubuntu cloud images: without a serial console, cloud-init's
  # first-boot disk resize (growpart) can race with kernel init and cause a kernel panic.
  serial_device {
    device = "socket"
  }

  # === DISKS ===
  dynamic "efi_disk" {
    for_each = var.vm_bios_type == "ovmf" ? [1] : []
    content {
      datastore_id = var.vm_storage
      file_format  = "raw"
      type         = "4m"
      pre_enrolled_keys = false
    }
  }

  disk {
    datastore_id = var.vm_storage
    interface    = var.vm_disk_0_interface
    size         = var.vm_storage_size
    discard      = startswith(var.vm_disk_0_interface, "virtio") ? "on" : "true"
    import_from  = var.vm_disk_0_mount_as_cdrom ? null : proxmox_virtual_environment_file.vm_template.id
    file_format  = var.vm_disk_0_mount_as_cdrom ? null : var.vm_disk_0_file_format
  }

  dynamic "cdrom" {
    for_each       = var.vm_disk_0_mount_as_cdrom ? [1] : []
    content {
      file_id      = proxmox_virtual_environment_file.vm_template.id
    }
  }

  # === BOOT AND STARTUP ===
  on_boot        = var.vm_onboot
  started        = var.vm_start
  startup {
    order = var.vm_startup_order
    up_delay = var.vm_startup_delay
    down_delay = 120 # Time it takes before reporting a shutdown failure (in seconds)
  }
  initialization {
    datastore_id = var.vm_storage

    # I only deploy Linux kernels 6 and 7 and Windows 11, so the options below are limited to those two
    # This can be updated later if other operating systems are deployed.
    type = var.vm_os_type == "win11" ? "configdrive2" : "nocloud"

    ip_config {
      ipv4 {
        address  = "dhcp" # VMs need their IP address hardcoded on the network
      }
    }

    dynamic "user_account" {
      for_each = var.vm_setup_cloud_init ? [1] : []
      content {
        username   = var.vm_root_user
        password   = var.vm_root_password
        keys       = var.vm_root_ssh_key_path != null ? [trimspace(file(var.vm_root_ssh_key_path))] : null
      }
    }
  }
}
