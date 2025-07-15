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
}

variable "vm_disk_0_img_path" {
  description = "Path to VM disk image for Proxmox"
  type        = string
  default     = ""
}
