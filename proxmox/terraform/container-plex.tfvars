# Plex Container Configuration
# This file contains settings specific to the Plex container

# Container Identity
container_id          = 100
container_hostname    = "plex.local"
container_description = "Plex Media Server container"
container_template    = "local:vztmpl/ubuntu-22.04-standard_22.04-1_amd64.tar.zst"

# Container Configuration
container_unprivileged = true
container_onboot      = true
container_start       = true
container_storage     = "local-lvm"
container_storage_size = "8G"

# Resource Allocation
container_memory = 4096
container_cores  = 2
