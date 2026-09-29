#!/bin/bash

umask 077

# Defining variables
himalaya_configDir="$HOME/.config/himalaya"
himalaya_configFile="$himalaya_configDir/config.toml"

emailFinder_dataDir="$HOME/.local/share/email_finder"
emailFinder_configDir="$HOME/.config/email_finder"
emailFinder_configFile="$emailFinder_configDir/config.json"
emailFinder_aiApiKeyFile="$emailFinder_configDir/ai-agent.api-key"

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
ai_agent_ip=$(jq -r '.ai_agent_ip' <<< "$emailfinder_config")

# Validating Email Finder configuration against Himalaya email accounts
echo "Checking Email Finder configuration for each Himalaya email account..."
hasErrors=false
for email in $emailAccounts; do
    echo "Processing email account: $email"
    if jq -e --arg email "$email" '.accounts[$email]' <<< "$emailfinder_config" > /dev/null; then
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

    # Setting config variables
    config=$(jq --arg email "$emailAccount" '.accounts[$email]' <<< "$emailfinder_config")
    provider=$(jq -r '.provider' <<< "$config")
    filter=$(jq -r '.filter' <<< "$config")
    card=$(jq -er '.card' <<< "$config")
    ai_model=$(jq -er '.ai_model' <<< "$config")
    ai_api_key=$(jq -er '.ai_api_key' <<< "$config")
    ai_agent_port=$(jq -er '.ai_agent_port' <<< "$config")
    promptFile="$emailFinder_configDir/email-finder-prompts-$card.txt"
    systemPrompt=$(cat "$promptFile")
    if [ ! -r "$promptFile" ]; then
        echo "Prompt file does not exist or is not readable: $promptFile" >&2
        exit 1
    fi
    echo "$provider filter: $filter"

    # Retrieving emails from the provider based on the filter
    envelopes=$(/usr/local/bin/himalaya -a "$provider" envelope --json search "$filter" | jq '.envelopes | map({id, date})')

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

    # Processing each envelope
    for envelope in $(jq -c '.[]' <<< "$envelopes"); do
        envelopeId=$(jq -r '.id' <<< "$envelope")
        envelopeDate=$(jq -r '.date' <<< "$envelope")
        echo "===========   Processing envelope ID: $envelopeId   ==========="
        message=$(/usr/local/bin/himalaya -a "$provider" messages read "$envelopeId")

        authHeader="Authorization: Bearer $ai_api_key"
        request=$(jq -n \
            --arg model "$ai_model" \
            --arg system "$systemPrompt" \
            --arg user "$message" \
            '{
                model: $model,
                messages: [
                    {role: "system", content: $system},
                    {role: "user", content: $user}
                ],
                stream: false
            }')

        # Extracting expense from message response with AI agent and jq
        # echo "authHeader: $authHeader"
        # echo "request: $request"
        # echo "url: http://$ai_agent_ip:$ai_agent_port/v1/chat/completions"
        response=$(curl -sS "http://$ai_agent_ip:$ai_agent_port/v1/chat/completions" \
                        -H "$authHeader" \
                        -H "Content-Type: application/json" \
                        -X POST \
                        -d "$request")
        #echo "response: $response"
        jsonResponse=$(jq -r '.choices[0].message.content' <<< "$response")
        #echo "jsonResponse: $jsonResponse"
        #{"card":"4519","amount":875.00,"currency":"DOP","date":"2026-09-26","description":"DLO*TEMU.COM","status":"approved"}

        # Posting expense to Firefly III
        currencyValue=$(jq -r '.currency' <<< "$jsonResponse")
        fireFlyRequest=$(jq -n \
            --arg card "$(jq -r '.card' <<< "$jsonResponse")" \
            --arg amount "$(jq -r '.amount' <<< "$jsonResponse")" \
            --arg currency "$currencyValue" \
            --arg date "$(jq -r '.date' <<< "$jsonResponse")" \
            --arg description "$(jq -r '.description' <<< "$jsonResponse")" \
            --arg status "$(jq -r '.status' <<< "$jsonResponse")" \
            --arg destinationName "TC $card $currencyValue" \
            '{
                apply_rules: true,
                transactions: [
                  {
                    date: $date,
                    description: $description,
                    type: "withdrawal",
                    amount: $amount,
                    currency: $currency,
                    source_name: "Cuenta Corriente",
                    destination_name: $destinationName
                  }
                ]
             }')

        #echo "fireFlyRequest: $fireFlyRequest"
        fireflyResponse=$(curl -sSk 'https://192.168.4.117:11700/api/v1/transactions/' \
             -H 'Accept: application/json' \
             -H 'Content-Type: application/json' \
             -H 'Authorization: Bearer eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiJ9.eyJhdWQiOiIwMWEwNWYxOS05NTE4LTcyMGYtYjlkOS1jYzA5MWI4ZDBiYWIiLCJqdGkiOiI4ZGZiNDlmOGQ5YmMzYTI4MGM2NDY0NDc3ZmM2YjYxNmJmMDIyM2EyOGNiMTYyZWQ3M2VlYjY0OWVjNjA1YTY0MWI2OTZlNWM2OTY0YWEzYiIsImlhdCI6MTc5MDY0NzE5MC43MTk4MzgsIm5iZiI6MTc5MDY0NzE5MC43MTk4NCwiZXhwIjoxODIyMTgzMTkwLjY3ODU3NCwic3ViIjoiMSIsInNjb3BlcyI6W119.JTteszBcdWMDNwHA5S2Ms7Rt0a6niAZNsVCFL6DtgkWz9nTyqn2y_iAheMMMN6cOhyNpajhEHbWlpykNeeKWzdCHwaLtrYyZaYEVI0FXxn_f4FLgXCteOAWtD6lOSJuQQESQGTpC8wOID56CMF6hH2JTU7RupGM34ruCCe2VNjKDRSfFaRIDun-r-zPIYKRTxFpzNrHF6ElPbz5YNvLC1cksFO-a-R_wbjyAIMTrNJloNzUhkmH67WvSarmV67QAOA7xq5c5Lo2IQRT325qVSXnrUzUyMcEbi91Q8m2gqCCHmF7NjI-TAGqqY76UAywHkS5zs-1UolV0ILZyu5kp9UC9vvGqKLX_1n5G4tS_lClNeJZP8sXsweuwIU4tj-bfNd7YdBCECIQBVrpFriOp8fj6tcoxsdrZlMKcwbX9ZjDla7cX3YmBeVQ9E2EFaRgx97JyxiXiyexI82U3IAdRfJ49Jmz-CigHQydRJOjOUmMkmZKAe_yIxWN2UlpGlqbijj3G_KINwwL0PEjVhEVHpljU3UxceKZAjd2ttGtAGVeDQoxfylouy4NRQzCCb5rYkacqpfL2S9c0qYUGLwZvuzWMMm9hKW9mGzwL7YDglGMdhWmxOQhg300-hmAGIJYqE9VAV8QBRDM3rVrmvoyP2NS6gIT9yTjvwlaKj2DMjFY' \
             -X POST \
             -d "$fireFlyRequest")
        #echo "fireflyResponse: $fireflyResponse"

        # Save the updated data back to the file
        echo "$envelopeId, $envelopeDate" >> "$emailFinder_dataFile"
    done
done