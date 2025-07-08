#!/bin/bash

# Wrapper script for container management with Terraform and Ansible
# Usage: ./manage-container.sh <action> <container_type> [options]

set -e

SCRIPT_DIR=$(dirname "$0")
ACTION="$1"
CONTAINER_TYPE="$2"

usage() {
    echo "Usage: $0 <action> <container_type> [options]"
    echo ""
    echo "Actions:"
    echo "  create   - Create a new container"
    echo "  destroy  - Remove an existing container"
    echo "  test     - Test the configuration without deploying"
    echo ""
    echo "Container Types:"
    echo "  plex     - Plex Media Server"
    echo "  (more can be added as needed)"
    echo ""
    echo "Options:"
    echo "  -i <inventory_file>  - Custom inventory file (default: inventory.ini)"
    echo "  -e <extra_vars>      - Extra variables to pass to Ansible"
    echo ""
    echo "Examples:"
    echo "  $0 create plex"
    echo "  $0 destroy plex"
    echo "  $0 test plex"
}

if [ $# -lt 2 ]; then
    usage
    exit 1
fi

INVENTORY_FILE="$SCRIPT_DIR/inventory.ini"
EXTRA_VARS=""

# Parse additional options
shift 2
while [[ $# -gt 0 ]]; do
    case $1 in
        -i|--inventory)
            INVENTORY_FILE="$2"
            shift 2
            ;;
        -e|--extra-vars)
            EXTRA_VARS="$2"
            shift 2
            ;;
        *)
            echo "Unknown option: $1"
            usage
            exit 1
            ;;
    esac
done

# Check if inventory file exists
if [ ! -f "$INVENTORY_FILE" ]; then
    echo "Error: Inventory file not found: $INVENTORY_FILE"
    exit 1
fi

case $ACTION in
    create)
        echo "Creating $CONTAINER_TYPE container..."
        ansible-playbook -i "$INVENTORY_FILE" "$SCRIPT_DIR/install-container.yml" \
            -e "container_type=$CONTAINER_TYPE" $EXTRA_VARS
        ;;
    destroy)
        echo "Destroying $CONTAINER_TYPE container..."
        ansible-playbook -i "$INVENTORY_FILE" "$SCRIPT_DIR/destroy-container.yml" \
            -e "container_type=$CONTAINER_TYPE" $EXTRA_VARS
        ;;
    test)
        echo "Testing configuration for $CONTAINER_TYPE container..."
        bash "$SCRIPT_DIR/test-workflow.sh"
        ;;
    *)
        echo "Unknown action: $ACTION"
        usage
        exit 1
        ;;
esac
