# Variables for Proxmox Virtual Machines Infrastructure

variable "proxmox_api_url" {
  description = "Proxmox API URL"
  type        = string
}

variable "proxmox_api_token_id" {
  description = "Proxmox API Token ID"
  type        = string
}

variable "proxmox_api_token_secret" {
  description = "Proxmox API Token Secret"
  type        = string
  sensitive   = true
}

variable "proxmox_node" {
  description = "Proxmox node name"
  type        = string
}

variable "network_subnet" {
  description = "Network subnet for containers (first 3 octets)"
  type        = string
}

variable "network_netmask" {
  description = "Network netmask for containers"
  type        = string
}

variable "network_gateway" {
  description = "Network gateway for containers"
  type        = string
  default     = null
}

variable "network_default_gateway" {
  description = "Default network gateway for containers if no specific gateway is provided"
  type        = string
}

variable "vm_network_mac_address" {
  description = "MAC address for the Virtual Machine's network interface"
  type        = string
  nullable    = true
}

variable "vm_hostname" {
  description = "Virtual Machine hostname"
  type        = string
}

variable "vm_id" {
  description = "Virtual Machine ID"
  type        = number
}

variable "vm_description" {
  description = "Virtual Machine description"
  type        = string
}

variable "vm_cores" {
  description = "Number of CPU cores allocated to the Virtual Machine"
  type        = number
}

variable "vm_memory_total" {
  description = "Total memory allocated to the Virtual Machine in MB"
  type        = number
  default     = 512
}

variable "vm_memory_floating" {
  description = "Floating memory allocated to the Virtual Machine in MB"
  type        = number
  default     = 0
}

variable "vm_storage" {
  description = "Storage type for the Virtual Machine"
  type        = string
}

variable "vm_storage_size" {
  description = "Size of the storage for the Virtual Machine in GB"
  type        = string
}

variable "vm_disk_0_content_type" {
  description = "Content type for the first disk of the Virtual Machine"
  type        = string
}

variable "vm_disk_0_file_format" {
  description = "File format for the first disk of the Virtual Machine (e.g., 'qcow2', 'raw', 'iso')"
  type        = string
}

variable "vm_disk_0_img_path" {
  description = "Path to VM disk image for Proxmox"
  type        = string
}

variable "vm_disk_0_interface" {
  description = "Disk interface for the Virtual Machine"
  type        = string
}

variable "vm_disk_0_mount_as_cdrom" {
  description = "Whether to mount the disk as a CD-ROM"
  type        = bool
  default     = false
}

variable "vm_onboot" {
  description = "Whether the Virtual Machine should start on boot"
  type        = bool
}

variable "vm_start" {
  description = "Whether to start the Virtual Machine after creation"
  type        = bool
}

variable "vm_startup_order" {
  description = "Startup order for the Virtual Machine"
  type        = number
  default     = 100
}

variable "vm_startup_delay" {
  description = "Startup delay for the Virtual Machine in seconds"
  type        = number
  default     = 0
}

variable "vm_qemu_agent_enabled" {
  description = "Whether to enable QEMU Guest Agent for the Virtual Machine"
  type        = bool
  default     = false
}

variable "vm_os_type" {
  description = "Operating system type for the Virtual Machine"
  type        = string
}

variable "vm_bios_type" {
  description = "BIOS type for the Virtual Machine"
  type        = string
}

variable "vm_machine_type" {
  description = "Machine type for the Virtual Machine (e.g., 'q35', 'i440fx')"
  type        = string
  default     = "q35"
}

variable "vm_vga_type" {
  description = "VGA type for the Virtual Machine (e.g., 'std', 'virtio', 'qxl')"
  type        = string
  default     = "std"
}

variable "vm_setup_cloud_init" {
  description = "Whether to set up cloud-init for the Virtual Machine"
  type        = bool
  default     = false
}

variable "vm_root_user" {
  description = "Root user for the Virtual Machine"
  type        = string
  default     = null
}

variable "vm_root_password" {
  description = "Root password for the Virtual Machine"
  type        = string
  sensitive   = true
  default     = null
}

variable "vm_root_ssh_key_path" {
  description = "Path to the SSH key for the root user of the Virtual Machine"
  type        = string
  default     = null
}