# Proxmox Infrastructure Configuration
# This file contains reusable infrastructure settings for all containers

# Proxmox API Configuration
proxmox_api_url          = "https://192.168.4.99:8006/api2/json"
proxmox_api_token_id     = "your-token-id@pam!your-token-name"
proxmox_api_token_secret = "your-secret-token-value"
proxmox_node            = "proxmox"

# Network Configuration
network_subnet          = "192.168.4"
network_netmask         = "24"
network_gateway         = "192.168.4.1"
