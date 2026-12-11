#!/bin/bash

# Load global helpers
globalHelpersPath='../../global-helpers.sh'
if [[ ! -f $globalHelpersPath ]]; then
    echo -e "\033[0;31mFailed to load '$globalHelpersPath'. Exiting now...\033[0m"
    exit 1
fi
source $globalHelpersPath

# Constants that shouldn't be modified
TEMP_DIR="./tmp"
mkdir -p "$TEMP_DIR"
scriptRootPath=$(pwd)

generate-source-code-variables-yml() {
    mkdir -p "$scriptRootPath/ansible/variables"
    touch "$scriptRootPath/ansible/variables/source-code-variables.yml"

    sed -i -E "s#temp_dir:.*#temp_dir: $scriptRootPath/$TEMP_DIR#" ansible/variables/source-code-variables.yml
    sed -i -E "s#ssh_path:.*#ssh_path: $SSH_KEYS_PATH#" ansible/variables/source-code-variables.yml
    sed -i -E "s#ansible_dir:.*#ansible_dir: $scriptRootPath/$ansible_relative_path#" ansible/variables/source-code-variables.yml
    sed -i -E "s#variable_templates_dir:.*#variable_templates_dir: $scriptRootPath/ansible/variables/templates#" ansible/variables/source-code-variables.yml
    # sed -i -E "s#ansible_inventories_dir:.*#ansible_inventories_dir: $scriptRootPath/$ansible_inventories_relative_path#" ansible/variables/source-code-variables.yml
    # sed -i -E "s#ansible_ssh_private_key_file=.*#ansible_ssh_private_key_file=$SSH_KEYS_PATH/proxmox_id_ed25519#" ansible/inventories/pve1-inventory.ini
    # sed -i -E "s#terraform_dir:.*#terraform_dir: $scriptRootPath/$terraform_relative_path#" ansible/variables/source-code-variables.yml
    # sed -i -E "s#terraform_templates_vms_dir:.*#terraform_templates_vms_dir: $scriptRootPath/$terraform_instances_vms_relative_path#" ansible/variables/source-code-variables.yml
}

run-playbook() {
    playbook_name=$1

    if ! ansible-playbook \
            -i "./ansible/inventories/mikrotik-inventory.ini" \
            -e "@./ansible/variables/source-code-variables.yml" \
            -e "@./ansible/variables/mikrotik-variables.yml" \
            -e "@./ansible/variables/$playbook_name-variables.yml" \
            ansible/playbooks/${playbook_name}.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
}