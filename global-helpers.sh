#!/bin/bash

# Constants that shouldn't be modified
GLOBAL_TEMP_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)" || {
    echo "Failed to resolve the global helpers directory." >&2
    return 1
}
GLOBAL_TEMP_DIR="$GLOBAL_TEMP_DIR/tmp"
SSL_CERTIFICATES_PATH="$GLOBAL_TEMP_DIR/ssl_certs"
SSH_KEYS_PATH="$GLOBAL_TEMP_DIR/ssh_keys"
mkdir -p "$GLOBAL_TEMP_DIR" "$SSL_CERTIFICATES_PATH" "$SSH_KEYS_PATH"

YES_REGEX='^-?([Yy]([Ee][Ss])?)$'
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color
FINAL_MESSAGE_ERROR="
${RED}*******************************************************************************************
There was an error with the last script, review the output and re-run the script as needed.
*******************************************************************************************${NC}"
FINAL_MESSAGE_SUCCESS="${GREEN}*******************************************************************************************
All scripts executed successfully, you can now use the Proxmox web interface
at: https://${PROXMOX_SERVER_IP}:${PROXMOX_SERVER_PORT}
*******************************************************************************************${NC}"