#!/bin/bash

umask 077
export PATH="/usr/local/bin:$PATH"
# set -x

# Defining variables
himalaya_configDir="$HOME/.config/himalaya"
himalaya_configFile="$himalaya_configDir/config.toml"
email_finder_min_date=${EMAIL_FINDER_MIN_DATE:-"2026-07-15"}

emailFinder_dataDir="$HOME/.local/share/email_finder"
emailFinder_configDir="$HOME/.config/email_finder"
emailFinder_configFile="$emailFinder_configDir/config.json"
emailFinder_aiApiKeyFile="$emailFinder_configDir/ai-agent.api-key"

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
        # Reading prompt file for expenses
        expenses_system_prompt=$(cat "$expenses_prompt_file") || { echo "  - Failed to read expenses prompt file"; continue; }

        # Retrieving emails from the provider based on the filter
        envelopes=$(himalaya -a "$provider" envelope --json search "$expenses_filter" | jq '.envelopes | map({id, date})')

        # Filtering envelopes that are newer than the max processed date
        emailFinder_dataFile="$emailFinder_dataDir/$card-expenses.csv"
        if [ ! -f "$emailFinder_dataFile" ]; then
            touch "$emailFinder_dataFile"
        fi
        maxProcessedDate=$(awk -F', ' '{print $2}' "$emailFinder_dataFile" | sort -r | head -n 1) || { echo "    - Failed to determine max processed date"; continue; }
        envelopes=$(jq --arg maxDate "$maxProcessedDate" '[.[] | select(.date > $maxDate)]' <<< "$envelopes") || { echo "    - Failed to filter envelopes by max processed date"; continue; }

        if [ -z "$envelopes" ] || [ "$envelopes" = "[]" ]; then
            echo -e "===========   No new envelopes to process for $card   ===========\n"
            continue
        fi

        # Processing each envelope
        for envelope in $(jq -c '.[]' <<< "$envelopes"); do
            envelopeId=$(jq -r '.id' <<< "$envelope")
            envelopeDate=$(jq -r '.date' <<< "$envelope")
            if [ "$envelopeDate" \< "$email_finder_min_date" ]; then
                echo "- Skipping envelope ID: $envelopeId as it is older than the minimum date"
                continue
            fi
            echo "- Processing envelope ID: $envelopeId"
            raw_message=$(himalaya -a "$provider" messages read "$envelopeId")
            if echo "$raw_message" | grep -q 'Content-Type: text/plain'; then
                message=$(echo "$raw_message" | col -b)
            else
                message=$(html2text -from_encoding UTF-8 | col -b <<< "$raw_message")
            fi
            # echo -e "  - Message content:\n--\n$message\n--\n"

            authHeader="Authorization: Bearer $ai_api_key"
            request=$(jq -n \
                --arg model "$ai_model" \
                --arg system "$expenses_system_prompt" \
                --arg user "$message" \
                '{
                    model: $model,
                    messages: [
                        {role: "system", content: $system},
                        {role: "user", content: $user}
                    ],
                    stream: false
                }') || { echo "  - Failed to construct AI agent request"; continue; }

            # Extracting expense from message response with AI agent and jq
            echo "  - Extracting expense from message response with AI agent"
            # echo "url: http://$ai_agent_ip:$ai_agent_port/v1/chat/completions"
            # echo "authHeader: $authHeader"
            # echo "request: $request"
            response=$(curl -sS "http://$ai_agent_ip:$ai_agent_port/v1/chat/completions" \
                            -H "$authHeader" \
                            -H "Content-Type: application/json" \
                            -X POST \
                            -d "$request") || { echo "  - Failed to get response from AI agent"; continue; }
            # echo "response: $response"
            jsonResponse=$(jq -r '.choices[0].message.content' <<< "$response") || { echo "  - Failed to parse JSON response from AI agent"; continue; }
            # echo "jsonResponse: $jsonResponse"

            # Posting expense to Firefly III
            echo "  - Posting expense to Firefly III"
            currency=$(jq -r '.currency' <<< "$jsonResponse") || { echo "  - Failed to extract currency from JSON response"; continue; }
            fireFlyRequest=$(jq -n \
                --arg cardNumber "$(jq -r '.card' <<< "$jsonResponse")" \
                --arg amount "$(jq -r '.amount' <<< "$jsonResponse")" \
                --arg currency "$currency" \
                --arg date "$(jq -r '.date' <<< "$jsonResponse")" \
                --arg description "$(jq -r '.description' <<< "$jsonResponse")" \
                --arg status "$(jq -r '.status' <<< "$jsonResponse")" \
                --arg sourceAccount "TC $card $currency" \
                '{
                    apply_rules: true,
                    transactions: [
                      {
                          date: $date,
                          description: $description,
                          type: "withdrawal",
                          amount: $amount,
                          currency: $currency,
                          source_name: $sourceAccount,
                          destination_name: $description
                      }
                    ]
                }') || { echo "  - Failed to construct Firefly III request"; continue; }

            # echo "fireFlyRequest: $fireFlyRequest"
            fireflyResponse=$(curl -sSk 'https://192.168.4.117:11700/api/v1/transactions/' \
                -H 'Accept: application/json' \
                -H 'Content-Type: application/json' \
                -H 'Authorization: Bearer eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiJ9.eyJhdWQiOiIwMWEwNWYxOS05NTE4LTcyMGYtYjlkOS1jYzA5MWI4ZDBiYWIiLCJqdGkiOiI4ZGZiNDlmOGQ5YmMzYTI4MGM2NDY0NDc3ZmM2YjYxNmJmMDIyM2EyOGNiMTYyZWQ3M2VlYjY0OWVjNjA1YTY0MWI2OTZlNWM2OTY0YWEzYiIsImlhdCI6MTc5MDY0NzE5MC43MTk4MzgsIm5iZiI6MTc5MDY0NzE5MC43MTk4NCwiZXhwIjoxODIyMTgzMTkwLjY3ODU3NCwic3ViIjoiMSIsInNjb3BlcyI6W119.JTteszBcdWMDNwHA5S2Ms7Rt0a6niAZNsVCFL6DtgkWz9nTyqn2y_iAheMMMN6cOhyNpajhEHbWlpykNeeKWzdCHwaLtrYyZaYEVI0FXxn_f4FLgXCteOAWtD6lOSJuQQESQGTpC8wOID56CMF6hH2JTU7RupGM34ruCCe2VNjKDRSfFaRIDun-r-zPIYKRTxFpzNrHF6ElPbz5YNvLC1cksFO-a-R_wbjyAIMTrNJloNzUhkmH67WvSarmV67QAOA7xq5c5Lo2IQRT325qVSXnrUzUyMcEbi91Q8m2gqCCHmF7NjI-TAGqqY76UAywHkS5zs-1UolV0ILZyu5kp9UC9vvGqKLX_1n5G4tS_lClNeJZP8sXsweuwIU4tj-bfNd7YdBCECIQBVrpFriOp8fj6tcoxsdrZlMKcwbX9ZjDla7cX3YmBeVQ9E2EFaRgx97JyxiXiyexI82U3IAdRfJ49Jmz-CigHQydRJOjOUmMkmZKAe_yIxWN2UlpGlqbijj3G_KINwwL0PEjVhEVHpljU3UxceKZAjd2ttGtAGVeDQoxfylouy4NRQzCCb5rYkacqpfL2S9c0qYUGLwZvuzWMMm9hKW9mGzwL7YDglGMdhWmxOQhg300-hmAGIJYqE9VAV8QBRDM3rVrmvoyP2NS6gIT9yTjvwlaKj2DMjFY' \
                -X POST \
                -d "$fireFlyRequest") || { echo "  - Failed to post expense to Firefly III"; continue; }
            # echo "fireflyResponse: $fireflyResponse"

            # Save the updated data back to the file
            echo "$envelopeId, $envelopeDate" >> "$emailFinder_dataFile" || { echo "  - Failed to save updated data to file"; continue; }
        done
    fi

    # Processing Payments based on payments_filter
    if [ -n "$payments_filter" ]; then
        # Reading prompt file for payments
        payments_system_prompt=$(cat "$payments_prompt_file") || { echo "  - Failed to read payments prompt file"; continue; }

        # Retrieving emails from the provider based on the filter
        envelopes=$(himalaya -a "$provider" envelope --json search "$payments_filter" | jq '.envelopes | map({id, date})')

        # Filtering envelopes that are newer than the max processed date
        emailFinder_dataFile="$emailFinder_dataDir/$card-payments.csv"
        if [ ! -f "$emailFinder_dataFile" ]; then
            touch "$emailFinder_dataFile"
        fi
        maxProcessedDate=$(awk -F', ' '{print $2}' "$emailFinder_dataFile" | sort -r | head -n 1) || { echo "    - Failed to determine max processed date"; continue; }
        envelopes=$(jq --arg maxDate "$maxProcessedDate" '[.[] | select(.date > $maxDate)]' <<< "$envelopes") || { echo "    - Failed to filter envelopes by max processed date"; continue; }

        if [ -z "$envelopes" ] || [ "$envelopes" = "[]" ]; then
            echo -e "===========   No new envelopes to process for $card   ===========\n"
            continue
        fi

        # Processing each envelope
        for envelope in $(jq -c '.[]' <<< "$envelopes"); do
            envelopeId=$(jq -r '.id' <<< "$envelope")
            envelopeDate=$(jq -r '.date' <<< "$envelope")
            if [ "$envelopeDate" \< "$email_finder_min_date" ]; then
                echo "- Skipping envelope ID: $envelopeId as it is older than the minimum date"
                continue
            fi
            echo "- Processing envelope ID: $envelopeId"
            raw_message=$(himalaya -a "$provider" messages read "$envelopeId" | html2text -from_encoding UTF-8 | col -b) || { echo "  - Failed to retrieve or convert message to UTF-8 for envelope ID: $envelopeId"; continue; }
            if echo "$raw_message" | grep -q 'Content-Type: text/plain'; then
                message=$(echo "$raw_message" | col -b)
            else
                message=$(html2text -from_encoding UTF-8 | col -b <<< "$raw_message")
            fi
            message=$(echo "$message" | col -b)
            # echo -e "  - Message content:\n--\n$message\n--\n"

            authHeader="Authorization: Bearer $ai_api_key"
            request=$(jq -n \
                --arg model "$ai_model" \
                --arg system "$payments_system_prompt" \
                --arg user "$message" \
                '{
                    model: $model,
                    messages: [
                        {role: "system", content: $system},
                        {role: "user", content: $user}
                    ],
                    stream: false
                }') || { echo "  - Failed to construct AI agent request"; continue; }

            # Extracting payment from message response with AI agent and jq
            echo "  - Extracting payment from message response with AI agent"
            # echo "url: http://$ai_agent_ip:$ai_agent_port/v1/chat/completions"
            # echo "authHeader: $authHeader"
            # echo "request: $request"
            response=$(curl -sS "http://$ai_agent_ip:$ai_agent_port/v1/chat/completions" \
                            -H "$authHeader" \
                            -H "Content-Type: application/json" \
                            -X POST \
                            -d "$request") || { echo "  - Failed to get response from AI agent"; continue; }
            # echo "response: $response"
            jsonResponse=$(jq -r '.choices[0].message.content' <<< "$response") || { echo "  - Failed to parse JSON response from AI agent"; continue; }
            # echo "jsonResponse: $jsonResponse"

            # Posting expense to Firefly III
            echo "  - Posting expense to Firefly III"
            currency=$(jq -r '.currency' <<< "$jsonResponse") || { echo "  - Failed to extract currency from JSON response"; continue; }
            fireFlyRequest=$(jq -n \
                --arg card "$(jq -r '.card' <<< "$jsonResponse")" \
                --arg amount "$(jq -r '.amount' <<< "$jsonResponse")" \
                --arg currency "$currency" \
                --arg date "$(jq -r '.date' <<< "$jsonResponse")" \
                --arg description "$(jq -r '.description' <<< "$jsonResponse")" \
                --arg status "$(jq -r '.status' <<< "$jsonResponse")" \
                --arg destinationAccount "TC $card $currency" \
                '{
                    apply_rules: true,
                    transactions: [
                      {
                          date: $date,
                          description: $description,
                          type: "transfer",
                          amount: $amount,
                          currency: $currency,
                          source_name: "Cuenta Corriente",
                          destination_name: $destinationAccount
                      }
                    ]
                }') || { echo "  - Failed to construct Firefly III request"; continue; }

            # echo "fireFlyRequest: $fireFlyRequest"
            fireflyResponse=$(curl -sSk 'https://192.168.4.117:11700/api/v1/transactions/' \
                -H 'Accept: application/json' \
                -H 'Content-Type: application/json' \
                -H 'Authorization: Bearer eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiJ9.eyJhdWQiOiIwMWEwNWYxOS05NTE4LTcyMGYtYjlkOS1jYzA5MWI4ZDBiYWIiLCJqdGkiOiI4ZGZiNDlmOGQ5YmMzYTI4MGM2NDY0NDc3ZmM2YjYxNmJmMDIyM2EyOGNiMTYyZWQ3M2VlYjY0OWVjNjA1YTY0MWI2OTZlNWM2OTY0YWEzYiIsImlhdCI6MTc5MDY0NzE5MC43MTk4MzgsIm5iZiI6MTc5MDY0NzE5MC43MTk4NCwiZXhwIjoxODIyMTgzMTkwLjY3ODU3NCwic3ViIjoiMSIsInNjb3BlcyI6W119.JTteszBcdWMDNwHA5S2Ms7Rt0a6niAZNsVCFL6DtgkWz9nTyqn2y_iAheMMMN6cOhyNpajhEHbWlpykNeeKWzdCHwaLtrYyZaYEVI0FXxn_f4FLgXCteOAWtD6lOSJuQQESQGTpC8wOID56CMF6hH2JTU7RupGM34ruCCe2VNjKDRSfFaRIDun-r-zPIYKRTxFpzNrHF6ElPbz5YNvLC1cksFO-a-R_wbjyAIMTrNJloNzUhkmH67WvSarmV67QAOA7xq5c5Lo2IQRT325qVSXnrUzUyMcEbi91Q8m2gqCCHmF7NjI-TAGqqY76UAywHkS5zs-1UolV0ILZyu5kp9UC9vvGqKLX_1n5G4tS_lClNeJZP8sXsweuwIU4tj-bfNd7YdBCECIQBVrpFriOp8fj6tcoxsdrZlMKcwbX9ZjDla7cX3YmBeVQ9E2EFaRgx97JyxiXiyexI82U3IAdRfJ49Jmz-CigHQydRJOjOUmMkmZKAe_yIxWN2UlpGlqbijj3G_KINwwL0PEjVhEVHpljU3UxceKZAjd2ttGtAGVeDQoxfylouy4NRQzCCb5rYkacqpfL2S9c0qYUGLwZvuzWMMm9hKW9mGzwL7YDglGMdhWmxOQhg300-hmAGIJYqE9VAV8QBRDM3rVrmvoyP2NS6gIT9yTjvwlaKj2DMjFY' \
                -X POST \
                -d "$fireFlyRequest") || { echo "  - Failed to post expense to Firefly III"; continue; }
            # echo "fireflyResponse: $fireflyResponse"

            # Save the updated data back to the file
            echo "$envelopeId, $envelopeDate" >> "$emailFinder_dataFile" || { echo "  - Failed to save updated data to file"; continue; }
        done
    fi
done