# Defining variables
himalaya_configDir="$HOME/.config/himalaya"
himalaya_configFile="$himalaya_configDir/config.toml"
email_finder_min_date=${EMAIL_FINDER_MIN_DATE:-"2026-07-15"}

emailFinder_dataDir="$HOME/.local/share/email_finder"
emailFinder_configDir="$HOME/.config/email_finder"
emailFinder_configFile="$emailFinder_configDir/config.json"
emailFinder_aiApiKeyFile="$emailFinder_configDir/ai-agent.api-key"

create_withdrawal_transaction_request() {
    local jsonResponse=$1
    local card=$2

    jq -n \
        --argjson transaction "$jsonResponse" \
        --arg card "$card" \
        '{
            apply_rules: true,
            transactions: [
              {
                  date: $transaction.date,
                  description: $transaction.description,
                  type: "withdrawal",
                  amount: ($transaction.amount | tostring),
                  currency: $transaction.currency,
                  source_name: ("TC " + $card + " " + $transaction.currency),
                  destination_name: $transaction.description
              }
            ]
        }'
}

create_transfer_transaction_request() {
    local jsonResponse=$1
    local card=$2

    jq -n \
        --argjson transaction "$jsonResponse" \
        --arg card "$card" \
        '{
            apply_rules: true,
            transactions: [
              {
                  date: $transaction.date,
                  description: $transaction.description,
                  type: "transfer",
                  amount: ($transaction.amount | tostring),
                  currency: $transaction.currency,
                  source_name: "Cuenta Corriente",
                  destination_name: ("TC " + $card + " " + $transaction.currency)
              }
            ]
        }'
}

process_email_filter() {
    local card=$1
    local provider=$2
    local filter=$3
    local prompt_file=$4
    local transaction_type=$5
    local system_prompt envelopes emailFinder_dataFile maxProcessedDate
    local envelope envelopeId envelopeDate raw_message message authHeader request response jsonResponse
    local fireFlyRequest fireflyResponse currency
    local request_action

    if ! system_prompt=$(cat "$prompt_file"); then
        echo "  - Failed to read $transaction_type prompt file"
        return 1
    fi

    # Retrieving emails from the provider based on the filter
    if ! envelopes=$(himalaya -a "$provider" envelope --json search "$filter" | jq '.envelopes | map({id, date})'); then
        echo "    - Failed to retrieve envelopes"
        return 1
    fi

    # Filtering envelopes that are newer than the max processed date
    emailFinder_dataFile="$emailFinder_dataDir/$card-$transaction_type.csv"
    if [ ! -f "$emailFinder_dataFile" ] && ! touch "$emailFinder_dataFile"; then
        echo "    - Failed to create data file"
        return 1
    fi
    if ! maxProcessedDate=$(awk -F', ' '{print $2}' "$emailFinder_dataFile" | sort -r | head -n 1); then
        echo "    - Failed to determine max processed date"
        return 1
    fi
    if ! envelopes=$(jq --arg maxDate "$maxProcessedDate" '[.[] | select(.date > $maxDate)]' <<< "$envelopes"); then
        echo "    - Failed to filter envelopes by max processed date"
        return 1
    fi

    if [ -z "$envelopes" ] || [ "$envelopes" = "[]" ]; then
        echo -e "===========   No new envelopes to process for $card   ===========\n"
        return 0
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

        if ! raw_message=$(himalaya -a "$provider" messages read "$envelopeId"); then
            echo "  - Failed to retrieve message for envelope ID: $envelopeId"
            continue
        fi
        if echo "$raw_message" | grep -q 'Content-Type: text/plain'; then
            message=$(echo "$raw_message" | col -b)
        else
            message=$(html2text -from_encoding UTF-8 | col -b <<< "$raw_message")
        fi
        # echo -e "  - Message content:\n--\n$message\n--\n"

        authHeader="Authorization: ******"
        request=$(jq -n \
            --arg model "$ai_model" \
            --arg system "$system_prompt" \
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
        # Extracting payment from message response with AI agent and jq
        if [ "$transaction_type" = "expenses" ]; then
            request_action="expense"
        else
            request_action="payment"
        fi
        echo "  - Extracting $request_action from message response with AI agent"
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
        if [ "$transaction_type" = "expenses" ]; then
            fireFlyRequest=$(create_withdrawal_transaction_request "$jsonResponse" "$card") || { echo "  - Failed to construct Firefly III request"; continue; }
        else
            fireFlyRequest=$(create_transfer_transaction_request "$jsonResponse" "$card") || { echo "  - Failed to construct Firefly III request"; continue; }
        fi

        # echo "fireFlyRequest: $fireFlyRequest"
        fireflyResponse=$(curl -sSk 'https://192.168.4.117:11700/api/v1/transactions/' \
            -H 'Accept: application/json' \
            -H 'Content-Type: application/json' \
            -H 'Authorization: ******' \
            -X POST \
            -d "$fireFlyRequest") || { echo "  - Failed to post expense to Firefly III"; continue; }
        # echo "fireflyResponse: $fireflyResponse"

        # Save the updated data back to the file
        echo "$envelopeId, $envelopeDate" >> "$emailFinder_dataFile" || { echo "  - Failed to save updated data to file"; continue; }
    done
}
