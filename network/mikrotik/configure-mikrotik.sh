#!/bin/bash

# Load mikrotik helpers
helpersPath='./mikrotik-helpers.sh'
if [[ ! -f $helpersPath ]]; then
    echo -e "\033[0;31mFailed to load '$helpersPath'. Exiting now...\033[0m"
    exit 1
fi
source $helpersPath

generate-source-code-variables-yml #helper function

deploymentSettings=./configure-mikrotik.yml
ifSkipSilently=$(grep -E '^skipSilently: yes' "$deploymentSettings")
ifInstallDependencies=$(grep -E '^installDependencies: yes' "$deploymentSettings")
ifConfigureMikrotik=$(grep -E '^configureMikrotik: yes' "$deploymentSettings")

# Install dependencies
if [[ ! -z $ifInstallDependencies ]]; then
    echo -e "${YELLOW}Installing dependencies...${NC}"
    if ! ansible-galaxy install -r requirements.yml; then
        echo -e "$FINAL_MESSAGE_ERROR"
        exit 1
    fi
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping installation of dependencies.${NC}"
fi

# Configure Mikrotik
if [[ ! -z $ifConfigureMikrotik ]]; then
    run-playbook 'configure-mikrotik'
elif [[ ! $ifSkipSilently ]]; then
    echo -e "${YELLOW}Skipping MikroTik configuration.${NC}"
fi
