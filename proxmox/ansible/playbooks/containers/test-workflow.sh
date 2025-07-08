#!/bin/bash

# Test script for the new Terraform-based container deployment workflow
# This simulates the workflow without actually deploying to Proxmox

set -e

echo "Testing Terraform-based container deployment workflow..."

# Set up test environment
SCRIPT_DIR=$(dirname "$0")
TERRAFORM_DIR="$SCRIPT_DIR/../../terraform"
CONTAINER_TYPE="plex"
CONTAINER_ID=100

# Check if all required files exist
echo "Checking required files..."
if [ ! -f "$TERRAFORM_DIR/main.tf" ]; then
    echo "Error: main.tf not found in $TERRAFORM_DIR"
    exit 1
fi

if [ ! -f "$TERRAFORM_DIR/variables.tf" ]; then
    echo "Error: variables.tf not found in $TERRAFORM_DIR"
    exit 1
fi

if [ ! -f "$TERRAFORM_DIR/containers.tf" ]; then
    echo "Error: containers.tf not found in $TERRAFORM_DIR"
    exit 1
fi

if [ ! -f "$TERRAFORM_DIR/proxmox-infrastructure.tfvars" ]; then
    echo "Error: proxmox-infrastructure.tfvars not found in $TERRAFORM_DIR"
    exit 1
fi

if [ ! -f "templates/container-config.tfvars.j2" ]; then
    echo "Error: container-config.tfvars.j2 template not found"
    exit 1
fi

echo "✓ All required files found"

# Test terraform configuration
echo "Testing Terraform configuration..."
cd "$TERRAFORM_DIR"

# Initialize Terraform
terraform init > /dev/null 2>&1
echo "✓ Terraform initialized"

# Validate configuration
terraform validate > /dev/null 2>&1
echo "✓ Terraform configuration valid"

# Test with example .tfvars file
if [ -f "container-plex.tfvars" ]; then
    echo "Testing with existing container-plex.tfvars..."
    terraform plan -var-file="proxmox-infrastructure.tfvars" -var-file="container-plex.tfvars" > /dev/null 2>&1
    echo "✓ Terraform plan successful"
else
    echo "! No container-plex.tfvars found, skipping plan test"
fi

echo "All tests passed! The workflow is ready for use."
echo "Run the main playbook with: ansible-playbook -i inventory.ini install-container.yml -e 'container_type=plex'"
