#!/bin/bash

# User-editable variables
PROXMOX_IP="192.168.4.30"
PROXMOX_USER_ROOT="root"
PROXMOX_USER_ANSIBLE="ansible"

# Constants that shouldn't be modified
YES_REGEX='^-?([Yy]([Ee][Ss])?)$'
ANSIBLE_SSH_PRIVATE_KEY_PATH="./ansible/proxmox/pve"
ANSIBLE_SSH_PRIVATE_KEY_ROOT_FILE="${ANSIBLE_SSH_PRIVATE_KEY_PATH}/ansible-ssh-root-key"
ANSIBLE_SSH_PRIVATE_KEY_USER_FILE="${ANSIBLE_SSH_PRIVATE_KEY_PATH}/ansible-ssh-user-key"

# Bash functions for managing apt packages
update-system() {
    shouldUpgrade=0

    echo "Updating apt package lists..."
    apt update -y

    if [ $# -eq 0 ]; then
        echo "Upgrade packages? [y/N]: "
        read -r response
        echo "Response: $response"
        [[ "$response" =~ $YES_REGEX ]] && shouldUpgrade=1
    else
        [[ "$1" =~ $YES_REGEX ]] && shouldUpgrade=1
    fi

    if [ "$shouldUpgrade" -eq 1 ]; then
        echo "Upgrading installed packages..."
        apt full-upgrade -y
    fi

    apt autoremove -y
}

install-ansible() {
    echo "Installing Ansible via apt..."

    apt update -y
    apt install -y software-properties-common
    add-apt-repository --yes --update ppa:ansible/ansible
    apt install -y ansible-core
    apt autoremove -y

    ansible --version
    ansible-galaxy collection install -r ./ansible/proxmox/pve/requirements.yml
}

generate-ssh-key() {
    echo "Generating SSH key..."
    rm -f "$3" "$3.pub"
    ssh-keygen -t ed25519 -C "$1$2" -f "$3" -q -N ""
    echo "SSH key generated at $3"

    [[ "$4" =~ $YES_REGEX ]] && ssh-copy-id -i "$3.pub" "$1@${PROXMOX_IP}"
}

# Update remote host
update-system -yes

# Install Ansible and configure ansible user in remote host
install-ansible
generate-ssh-key "${PROXMOX_USER_ROOT}" "@pam" "$ANSIBLE_SSH_PRIVATE_KEY_ROOT_FILE" -yes
ansible-playbook -i ./ansible/proxmox/pve/inventory-root.ini \
    --extra-vars "@./ansible/proxmox/pve/variables/ansible-account.yml" \
    ./ansible/proxmox/pve/update-hosts.yml
ansible-playbook -i ./ansible/proxmox/pve/inventory-root.ini \
    --extra-vars "@./ansible/proxmox/pve/variables/ansible-account.yml" \
    ./ansible/proxmox/pve/configure-permissions.yml

# Use new Ansible user to configure user for the owner of the Proxmox cluster
generate-ssh-key "${PROXMOX_USER_ANSIBLE}" "@pam" "$ANSIBLE_SSH_PRIVATE_KEY_USER_FILE" -yes
ansible-playbook -i ./ansible/proxmox/pve/inventory.ini \
    --extra-vars "@./ansible/proxmox/pve/variables/user-account.yml" \
    ./ansible/proxmox/pve/configure-permissions.yml