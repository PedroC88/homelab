# Generated Proxmox Infrastructure
# Generated at: 2025-07-08 11:29:04
# Proxmox Host: 192.168.4.99

terraform {
  required_version = ">= 1.0"
  required_providers {
    proxmox = {
      source  = "telmate/proxmox"
      version = "~> 2.9"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
  }
}

provider "proxmox" {
  pm_api_url          = var.proxmox_api_url
  pm_api_token_id     = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure     = true
  pm_debug            = false
  pm_timeout          = 600
}

# Data source to get cluster information
data "proxmox_version" "version" {}

# Output cluster information
output "proxmox_version" {
  value = data.proxmox_version.version
}
