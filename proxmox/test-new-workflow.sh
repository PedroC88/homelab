#!/bin/bash
# Test script to verify the new Ansible-to-Terraform workflow

set -e

echo "Testing the new Ansible-to-Terraform workflow..."
echo "================================================"

# Test 1: Check if all required files exist
echo "1. Checking if required files exist..."
required_files=(
    "ansible/variables/proxmox-infrastructure.yml"
    "ansible/variables/containers/plex-variables.yml"
    "terraform/variables/proxmox-infrastructure.tfvars.j2"
    "terraform/variables/containers/container-config.tfvars.j2"
    "terraform/variables.tf"
    "ansible/playbooks/containers/install-container-new.yml"
)

for file in "${required_files[@]}"; do
    if [ -f "$file" ]; then
        echo "✓ $file exists"
    else
        echo "✗ $file is missing"
        exit 1
    fi
done

# Test 2: Check if old .tfvars files are gone
echo -e "\n2. Checking if old .tfvars files are removed..."
old_files=(
    "terraform/proxmox-infrastructure.tfvars"
    "terraform/container-plex.tfvars"
    "terraform/terraform.tfvars.example"
)

for file in "${old_files[@]}"; do
    if [ ! -f "$file" ]; then
        echo "✓ $file is properly removed"
    else
        echo "✗ $file still exists and should be removed"
        exit 1
    fi
done

# Test 3: Check if Terraform config directory structure exists
echo -e "\n3. Checking directory structure..."
if [ ! -d "terraform/config" ]; then
    echo "! terraform/config directory will be created by the playbook"
else
    echo "✓ terraform/config directory exists"
fi

# Test 4: Check if all variables in Terraform match the template
echo -e "\n4. Checking if all required variables are defined in Terraform..."
required_vars=(
    "proxmox_api_url"
    "proxmox_api_token_id"
    "proxmox_api_token_secret"
    "proxmox_node"
    "network_subnet"
    "network_netmask"
    "network_gateway"
    "container_id"
    "container_hostname"
    "container_description"
    "container_template"
    "container_unprivileged"
    "container_onboot"
    "container_start"
    "container_storage"
    "container_storage_size"
    "container_memory"
    "container_cores"
)

for var in "${required_vars[@]}"; do
    if grep -q "variable \"$var\"" terraform/variables.tf; then
        echo "✓ Variable $var is defined in terraform/variables.tf"
    else
        echo "✗ Variable $var is missing from terraform/variables.tf"
        exit 1
    fi
done

echo -e "\n✅ All tests passed!"
echo "The new workflow should work correctly."
echo ""
echo "To use the new workflow:"
echo "1. Edit configuration in ansible/variables/ files"
echo "2. Run: cd ansible/playbooks/containers && ansible-playbook -i inventory.ini install-container-new.yml -e 'container_type=plex'"
echo "3. The .tfvars files will be auto-generated in terraform/config/ and Terraform will be run automatically"
