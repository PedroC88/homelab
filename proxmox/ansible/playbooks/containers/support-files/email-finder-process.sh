#!/bin/bash

# Defining variables
himalaya_configDir="$HOME/.config/himalaya"
himalaya_configFile="$himalaya_configDir/config.toml"

emailFinder_dataDir="$HOME/.local/share/email_finder"
emailFinder_configDir="$HOME/.config/email_finder"
emailFinder_configFile="$emailFinder_configDir/config.json"

# Creating configuration and data directories
mkdir -p "$himalaya_configDir" -m 0770
mkdir -p "$emailFinder_dataDir" -m 0770
mkdir -p "$emailFinder_configDir" -m 0770

echo "Himalaya configuration directory: $himalaya_configDir"
echo "Email Finder data directory: $emailFinder_dataDir"
echo "Email Finder configuration directory: $emailFinder_configDir"

# Checking if the Himalaya configuration file exists
if [ ! -f "$himalaya_configFile" ]; then
    echo "Himalaya configuration file does not exist: $himalaya_configFile"
    echo "Run the Himalaya setup to create the configuration file."
    exit 1
fi

echo "Found Himalaya configuration file: $himalaya_configFile"
echo "Identifying user accounts..."
emailAccounts=$(grep -Po "^email = \"(\K[^\"]+)" "$himalaya_configFile")

for email in $emailAccounts; do
    echo "  - $email"
done

# Checking if the Email Finder configuration file exists
if [ ! -f "$emailFinder_configFile" ]; then
    echo "Email Finder configuration file does not exist: $emailFinder_configFile"
    exit 1
fi
emailfinder_config=$(cat "$emailFinder_configFile" | jq)

# Validating Email Finder configuration against Himalaya email accounts
echo "Checking Email Finder configuration for each Himalaya email account..."
hasErrors=false
for email in $emailAccounts; do
    echo "Processing email account: $email"
    if jq -e --arg email "$email" '.[$email]' <<< "$emailfinder_config" > /dev/null; then
        echo "  - Found corresponding entry in Email Finder configuration."
    else
        echo "  - No corresponding entry found in Email Finder configuration."
        hasErrors=true
    fi
done

if [ "$hasErrors" = true ]; then
    echo "One or more Himalaya email accounts do not have corresponding entries in the Email Finder configuration."
    exit 1
else
    echo "All Himalaya email accounts have corresponding entries in the Email Finder configuration."
fi

# Iterating through email account
for emailAccount in $emailAccounts; do

    # Retrieving emails from provider
    config=$(jq --arg email "$emailAccount" '.[$email]' <<< "$emailfinder_config")
    provider=$(jq -r '.provider' <<< "$config")
    filter=$(jq -r '.filter' <<< "$config")
    echo "$provider filter: $filter"

    envelopes=$(himalaya -a "$provider" envelope --json search "$filter" | jq '.envelopes | map({id, date})')

    # Filtering envelopes that are newer than the max processed date
    emailFinder_dataFile="$emailFinder_dataDir/$provider.csv"
    if [ ! -f "$emailFinder_dataFile" ]; then
        touch "$emailFinder_dataFile"
    fi
    maxProcessedDate=$(awk -F', ' '{print $2}' "$emailFinder_dataFile" | sort -r | head -n 1)
    envelopes=$(jq --arg maxDate "$maxProcessedDate" '[.[] | select(.date > $maxDate)]' <<< "$envelopes")

    if [ -z "$envelopes" ] || [ "$envelopes" = "[]" ]; then
        echo "===========   No new envelopes to process for $emailAccount   ==========="
        continue
    fi

    for envelope in $(jq -c '.[]' <<< "$envelopes"); do
        envelopeId=$(jq -r '.id' <<< "$envelope")
        envelopeDate=$(jq -r '.date' <<< "$envelope")
        echo "===========   Processing envelope ID: $envelopeId   ==========="
        message=$(himalaya -a "$provider" messages read "$envelopeId")

        #TODO: Process message with AI instead of saving the emails
        echo "$message" >> "$emailFinder_dataFile.messages"

        # Save the updated data back to the file
        echo "$envelopeId, $envelopeDate" >> "$emailFinder_dataFile"
    done
done