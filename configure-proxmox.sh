#!/bin/bash

# User-editable variables
PROMOX_IP="192.168.4.30"
PROMOX_USER="root"

# Constants that shouldn't be modified
YES_REGEX='^-?([Yy]([Ee][Ss])?)$'
ANSIBLE_SSH_PRIVATE_KEY_FILE="./ansible/proxmox/pve/ansible-ssh-key"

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
    rm -f "$2" "$2.pub"
    ssh-keygen -t ed25519 -C "$1" -f "$2" -q -N ""
    echo "SSH key generated at $2"

    [[ "$3" =~ $YES_REGEX ]] && ssh-copy-id -i ./ansible/proxmox/pve/ansible-ssh-key.pub ${PROMOX_USER}@${PROMOX_IP}
}

update-system -yes
install-ansible
generate-ssh-key ${PROMOX_USER}@pam "$ANSIBLE_SSH_PRIVATE_KEY_FILE" -yes
ansible-playbook -i ./ansible/proxmox/pve/inventory.ini \
    --extra-vars "@./ansible/proxmox/pve/variables.yml" \
    ./ansible/proxmox/pve/update-hosts.yml
ansible-playbook -i ./ansible/proxmox/pve/inventory.ini \
    --extra-vars "@./ansible/proxmox/pve/variables.yml" \
    ./ansible/proxmox/pve/configure-permissions.yml
