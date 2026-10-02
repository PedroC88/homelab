#!/bin/bash

umask 077
export PATH="/usr/local/bin:$PATH"
# set -x
source "$(dirname "${BASH_SOURCE[0]}")/email-finder-process-helpers.sh"

# Creating configuration and data directories
mkdir -p "$himalaya_configDir" -m 0770
mkdir -p "$emailFinder_dataDir" -m 0770
mkdir -p "$emailFinder_configDir" -m 0770

# echo "Himalaya configuration directory: $himalaya_configDir"
# echo "Email Finder data directory: $emailFinder_dataDir"
# echo "Email Finder configuration directory: $emailFinder_configDir"

# Checking if the Himalaya configuration file exists
if [ ! -f "$himalaya_configFile" ]; then
    echo "Himalaya configuration file does not exist: $himalaya_configFile"
    echo "Run the Himalaya setup to create the configuration file."
    exit 1
fi

# echo "Found Himalaya configuration file: $himalaya_configFile"
# echo "Identifying user accounts..."
emailAccounts=$(grep -Po "^email = \"(\K[^\"]+)" "$himalaya_configFile")

# for email in $emailAccounts; do
#     echo "  - $email"
# done

# Checking if the Email Finder configuration file exists
if [ ! -f "$emailFinder_configFile" ]; then
    echo "Email Finder configuration file does not exist: $emailFinder_configFile"
    exit 1
fi
emailfinder_config=$(cat "$emailFinder_configFile" | jq)
ai_agent_ip=$(jq -r '.ai_agent_ip' <<< "$emailfinder_config")

# Iterating through the cards
emailFinderCards=$(jq -r '.accounts | keys[]' <<< "$emailfinder_config")
#card='jetblue'
for card in $emailFinderCards; do
    # Validating Himalaya email accounts against Email Finder configuration
    echo -e "\n===========   Card $card   ==========="
    emailAccount=$(jq -r --arg card "$card" '.accounts[$card].email' <<< "$emailfinder_config")
    if ! grep -Fxq "$emailAccount" <<< "$emailAccounts"; then
        echo "No Himalaya account found for $emailAccount... continuing with next card (if any)."
        continue
    fi

    # Setting config variables
    config=$(jq --arg card "$card" '.accounts[$card]' <<< "$emailfinder_config")
    provider=$(jq -r '.provider' <<< "$config")
    expenses_filter=$(jq -r '.expenses_filter' <<< "$config")
    payments_filter=$(jq -r '.payments_filter' <<< "$config")
    ai_model=$(jq -er '.ai_model' <<< "$config")
    ai_api_key=$(jq -er '.ai_api_key' <<< "$config")
    ai_agent_port=$(jq -er '.ai_agent_port' <<< "$config")
    expenses_prompt_file="$emailFinder_configDir/email-finder-prompts-expenses-$card.txt"
    payments_prompt_file="$emailFinder_configDir/email-finder-prompts-payments-$card.txt"

    echo "> $provider expenses filter: $expenses_filter"
    echo "> $provider payments filter: $payments_filter"

    # Processing expenses based on expenses_filter
    if [ -n "$expenses_filter" ]; then
        process_email_filter "$card" "$provider" "$expenses_filter" "$expenses_prompt_file" expenses
    fi

    # Processing Payments based on payments_filter
    if [ -n "$payments_filter" ]; then
        process_email_filter "$card" "$provider" "$payments_filter" "$payments_prompt_file" payments
    fi
done
