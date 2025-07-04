#!/bin/bash

# User-editable variables
PROXMOX_IP="192.168.4.30"
PROXMOX_USER_ROOT="root"
PROXMOX_USER_ANSIBLE="ansible"

# Constants that shouldn't be modified
YES_REGEX='^-?([Yy]([Ee][Ss])?)$'
ANSIBLE_SSH_PRIVATE_KEY_PATH="./ansible/proxmox/tmp/ssh"
rm -rf "$ANSIBLE_SSH_PRIVATE_KEY_PATH"
mkdir -p "$ANSIBLE_SSH_PRIVATE_KEY_PATH"
ANSIBLE_SSH_PRIVATE_KEY_ROOT_FILE="${ANSIBLE_SSH_PRIVATE_KEY_PATH}/ansible-ssh-root-key"
ANSIBLE_SSH_PRIVATE_KEY_USER_FILE="${ANSIBLE_SSH_PRIVATE_KEY_PATH}/ansible-ssh-user-key"
next_container_id=$(grep -Po '(?<=proxmox_virtualization_first_id: )(\d*)' ./variables/proxmox-infrastructure.yml)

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
    ansible-galaxy collection install -r ./variables/requirements.yml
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
#### REMOVE THE CODE FOR THE NEW ANSIBLE USER AND CONTINUE USING ROOT ####
#### The main reason to use ansible was to avoid using the root user directly ####
#### But many of the tools required to manage Proxmox are not available to non-root users ####
#### So we would need to grant Ansible the same permissions as the root user, which defeats the purpose ####
# echo "A new connection will be established to Proxmox, follow the instructions below:"
# echo " 1.- Copy the command at the bottom of this list"
# echo " 2.- Type the password for user: $PROXMOX_USER_ROOT"
# echo " 3.- Paste the command you copied at step 1 and press Enter"
# echo " 4.- When prompted, enter the password for user: $PROXMOX_USER_ANSIBLE"
# echo "command > id -u $PROXMOX_USER_ANSIBLE &>/dev/null || (useradd -m $PROXMOX_USER_ANSIBLE && usermod -aG sudo $PROXMOX_USER_ANSIBLE && echo '$PROXMOX_USER_ANSIBLE ALL=(ALL) NOPASSWD:ALL' >> /etc/sudoers.d/$PROXMOX_USER_ANSIBLE && passwd $PROXMOX_USER_ANSIBLE) && exit"
# ssh $PROXMOX_USER_ROOT@${PROXMOX_IP}

ansible-playbook -i ./inventories/inventory-root.ini \
    --extra-vars "@./variables/ansible-account.yml" \
    ./playbooks/update-hosts.yml
# ansible-playbook -i ./inventories/inventory-root.ini \
#     --extra-vars "@./variables/ansible-account.yml" \
#     ./playbooks/configure-permissions.yml

# Use new Ansible user to configure user for the owner of the Proxmox cluster
# generate-ssh-key "${PROXMOX_USER_ANSIBLE}" "@pam" "$ANSIBLE_SSH_PRIVATE_KEY_USER_FILE" -yes
ssh "${PROXMOX_USER_ROOT}"@${PROXMOX_IP} "echo 'export PATH=\$PATH:/usr/sbin:/sbin' >> ~/.bashrc"
ansible-playbook -i ./inventories/inventory-root.ini \
    --extra-vars "@./variables/user-account.yml" \
    ./playbooks/configure-permissions.yml

# Download latest Ubuntu LXC template on Proxmox
#next_container_id=$((next_container_id + 2)) ##################TEMPORAY LINE BECAUSER THERE ARE 2 EXINSTING CONTAINERS/VMS. REMOVE WHEN STARTING FROM SCRATCH
ansible-playbook -i ./inventories/inventory-root.ini \
    --extra-vars "container_template_filter=ubuntu" \
    --extra-vars "@./variables/proxmox-infrastructure.yml" \
    --extra-vars "@./variables/plex-container.yml" \
    --extra-vars "container_id=${next_container_id}" \
    ./playbooks/install-container.yml
