# Generated Proxmox Infrastructure
# Generated at: 2025-07-08 11:29:04
# Proxmox Host: 192.168.4.99

terraform {
  required_version = ">= 1.0"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.79.0"
    }
    # null = {
    #   source  = "hashicorp/null"
    #   version = "~> 3.0"
    # }
  }
}

provider "proxmox" {
  endpoint = var.proxmox_api_url
  api_token = "${var.proxmox_api_token_id}=${var.proxmox_api_token_secret}"
  insecure = true
}