#!/bin/bash

# Parse command-line arguments
# Usage: ./email-finder-process.sh [--debug|-d] [min_date]
# Example: ./email-finder-process.sh --debug 2024-06-01
debug_mode=false
min_date_arg=
for arg in "$@"; do
    case "$arg" in
        --debug|-d)
            debug_mode=true
            ;;
        *)
            if [ -z "$min_date_arg" ]; then
                min_date_arg=$arg
            fi
            ;;
    esac
done
if [ "$debug_mode" = true ]; then
    set -x
fi

if [[ $min_date_arg =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] \
    && parsed_min_date=$(date -d "$min_date_arg" +%F 2>/dev/null) \
    && [ "$parsed_min_date" = "$min_date_arg" ]; then
    # Himalaya's "after" filter is exclusive, so subtract a day to include the requested date
    email_finder_min_date=$(date -d "$parsed_min_date - 1 day" +%F)
else
    # For automatic processing we go back one day, to give some buffer for late-arriving emails,
    # and to allow retries the next day if the ones coming in EoD fail
    email_finder_min_date=$(date -d "2 days ago" +%F)
fi

umask 077
export PATH="/usr/local/bin:$PATH"
source "$(dirname "${BASH_SOURCE[0]}")/email-finder-process-helpers.sh"

# Refreshing Ortie tokens for all accounts
echo "Refreshing Ortie tokens for all accounts..."
refresh_tokens

# Creating configuration and data directories
mkdir -p "$himalaya_configDir" -m 0770
mkdir -p "$emailFinder_dataDir" -m 0770
mkdir -p "$emailFinder_configDir" -m 0770

# Checking if the Himalaya configuration file exists
if [ ! -f "$himalaya_configFile" ]; then
    echo "Himalaya configuration file does not exist: $himalaya_configFile"
    echo "Run the Himalaya setup to create the configuration file."
    exit 1
fi

#Identifying user accounts
emailAccounts=$(grep -Po "^email = \"(\K[^\"]+)" "$himalaya_configFile")

# Checking if the Email Finder configuration file exists
if [ ! -f "$emailFinder_configFile" ]; then
    echo "Email Finder configuration file does not exist: $emailFinder_configFile"
    exit 1
fi
emailfinder_config=$(cat "$emailFinder_configFile" | jq)
ai_agent_ip=$(jq -r '.ai_agent_ip' <<< "$emailfinder_config")

# Processing cards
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
    reversals_filter=$(jq -r '.reversals_filter' <<< "$config")
    ai_model=$(jq -er '.ai_model' <<< "$config")
    ai_api_key=$(jq -er '.ai_api_key' <<< "$config")
    ai_agent_port=$(jq -er '.ai_agent_port' <<< "$config")
    expenses_prompt_file="$emailFinder_configDir/prompts/email-finder-prompts-$card-expenses.txt"
    payments_prompt_file="$emailFinder_configDir/prompts/email-finder-prompts-$card-payments.txt"
    reversal_prompt_file="$emailFinder_configDir/prompts/email-finder-prompts-$card-reversals.txt"

    echo "> $provider expenses filter: $expenses_filter"
    echo "> $provider payments filter: ${payments_filter:-'-'}"
    echo "> $provider reversals filter: ${reversals_filter:-'-'}"
    echo "> messages from: $(date -d "$email_finder_min_date + 1 day" +%F)"

    # Processing expenses based on expenses_filter
    if [ -n "$expenses_filter" ]; then
        process_email_filter "$card" "$provider" "$expenses_filter" "$expenses_prompt_file" expenses "$email_finder_min_date" "$ai_api_key"
    else
        echo "> No expenses filter defined for $card"
    fi

    # Processing Payments based on payments_filter
    if [ -n "$payments_filter" ]; then
        process_email_filter "$card" "$provider" "$payments_filter" "$payments_prompt_file" payments "$email_finder_min_date" "$ai_api_key"
    else
        echo "> No payments filter defined for $card"
    fi

    # Processing Reversals based on reversals_filter
    if [ -n "$reversals_filter" ]; then
        process_email_filter "$card" "$provider" "$reversals_filter" "$reversal_prompt_file" reversals "$email_finder_min_date" "$ai_api_key"
    else
        echo "> No reversals filter defined for $card"
    fi
done
