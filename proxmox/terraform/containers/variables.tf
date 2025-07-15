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
}

variable "network_netmask" {
  description = "Network netmask for containers"
  type        = string
}

variable "network_gateway" {
  description = "Network gateway for containers"
  type        = string
}

variable "container_id" {
  description = "Container ID (also used as last octet of IP)"
  type        = number
  default     = 100
}

variable "container_hostname" {
  description = "Container hostname"
  type        = string
  default     = ""
}

variable "container_memory" {
  description = "Container memory in MB"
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
  default     = ""
}

variable "container_template" {
  description = "Container OS template"
  type        = string
  default     = ""
}

variable "container_unprivileged" {
  description = "Whether container is unprivileged"
  type        = bool
  default     = true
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
  default     = ""
}

variable "container_storage_size" {
  description = "Storage size for container"
  type        = string
  default     = ""
}
