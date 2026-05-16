# Variables for Proxmox Containers Infrastructure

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
  validation {
    condition     = can(regex("^\\d{1,3}(\\.\\d{1,3}){2}$", var.network_subnet))
    error_message = "Network subnet must be a valid IPv4 address in the format 'x.x.x'."
  }
}

variable "network_netmask" {
  description = "Network netmask for containers"
  type        = number
  default     = 24
  validation {
    condition     = var.network_netmask >= 0 && var.network_netmask <= 32
    error_message = "Network netmask must be a valid number between 0 and 32."
  }
}

variable "container_mac_address" {
  description = "MAC address for the container's network interface"
  type        = string
  default     = null
  validation {
    condition     = var.container_mac_address == null || can(regex("^([0-9A-Fa-f]{2}[:]){5}([0-9A-Fa-f]{2})$", var.container_mac_address))
    error_message = "Container MAC address must be null or a valid MAC address in the format 'XX:XX:XX:XX:XX:XX'."
  }
}

variable "network_default_gateway" {
  description = "Default network gateway for containers (overriden with network_gateway if set)"
  type        = string
  validation {
    condition     = can(regex("^\\d{1,3}(\\.\\d{1,3}){3}$", var.network_default_gateway))
    error_message = "Network default gateway must be a valid IPv4 address."
  }
}

variable "network_gateway" {
  description = "Network gateway for containers (if different from network_default_gateway)"
  type        = string
  default     = ""
  validation {
    condition     = can(regex("^\\d{1,3}(\\.\\d{1,3}){3}$", var.network_gateway)) || var.network_gateway == ""
    error_message = "Network gateway must be a valid IPv4 address or empty if not used."
  }
}

variable "container_id" {
  description = "Container ID (also used as last octet of IP)"
  type        = number
  validation {
    condition     = var.container_id >= 100 && var.container_id <= 255
    error_message = "Container ID must be a number between 100 and 255 (inclusive)."
  }
}

variable "container_hostname" {
  description = "Container hostname"
  type        = string
}

variable "container_memory" {
  description = "Container memory in MB"
  type        = number
  default     = 0
}

variable "container_swap" {
  description = "Container swap memory in MB"
  type        = number
  default     = 0
}

variable "container_cores" {
  description = "Container CPU cores"
  type        = number
  default     = 0
}

variable "container_description" {
  description = "Container description"
  type        = string
}

variable "container_template" {
  description = "Container OS template"
  type        = string
}

variable "container_unprivileged" {
  description = "Whether container is unprivileged"
  type        = bool
  default     = true
}

variable "container_nesting" {
  description = "Whether container has nesting feature enabled"
  type        = bool
  default     = false
}

variable "container_onboot" {
  description = "Whether container starts on boot"
  type        = bool
  default     = false
}

variable "container_start" {
  description = "Whether to start container after creation"
  type        = bool
  default     = true
}

variable "container_storage" {
  description = "Storage pool for container"
  type        = string
}

variable "container_storage_size" {
  description = "Storage size for container"
  type        = string
}

variable "container_environment_variables" {
  description = "Environment variables to set in the container"
  type        = map(string)
  default     = {}
}