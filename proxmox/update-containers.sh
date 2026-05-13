#!/bin/bash

apt update && apt upgrade -y && apt autoremove -y && dpkg --configure -a && apt clean

# Update Proxmox containers
pct list | grep -oP "^\d+" | while read -r container_id; do
    echo "Updating container $container_id..."
    pct exec $container_id -- bash -c "apt update && apt upgrade -y && apt autoremove -y && dpkg --configure -a && apt clean"
done

# qm list | grep -oP "^\d+" | while read -r vm_id; do
#     echo "Updating VM $vm_id..."
#     #qm guest exec "$vm_id" -- apt update && apt upgrade -y && apt autoremove -y && dpkg --configure -a && apt clean
# done