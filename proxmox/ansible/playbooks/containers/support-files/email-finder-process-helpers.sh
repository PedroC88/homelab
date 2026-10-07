# Defining variables
export PATH="/usr/local/bin:$PATH"

himalaya_configDir="$HOME/.config/himalaya"
himalaya_configFile="$himalaya_configDir/config.toml"

emailFinder_dataDir="$HOME/.local/share/email_finder"
emailFinder_configDir="$HOME/.config/email_finder"
emailFinder_configFile="$emailFinder_configDir/config.json"
emailFinder_aiApiKeyFile="$emailFinder_configDir/ai-agent.api-key"

emailFinder_fireflyApiTokenFile="$emailFinder_configDir/firefly.api-token"
firefly_api_token=$(< "$emailFinder_fireflyApiTokenFile") || { echo "Unable to read the Firefly III API token from $emailFinder_fireflyApiTokenFile"; exit 1; }

refresh_tokens() {
    grep -oP '(?<=^\[accounts\.).*(?=\])' ~/.config/ortie/config.toml | while read -r account; do
        echo "  - $account"
        ortie --account "$account" token show --auto-refresh > /dev/null
    done
}

create_withdrawal_transaction_request() {
    local jsonResponse=$1
    local card=$2
    local envelopeId=$3
    local postingDate
    postingDate=$(date '+%Y-%m-%d %H:%M:%S %z')

    jq -n \
        --argjson transaction "$jsonResponse" \
        --arg card "$card" \
        --arg notes "Email ID: $envelopeId"$'\n'"Posting date: $postingDate" \
        '{
            apply_rules: true,
            transactions: [
              {
                  date: $transaction.date,
                  description: $transaction.description,
                  type: "withdrawal",
                  amount: ($transaction.amount | tostring),
                  currency: $transaction.currency,
                  notes: $notes,
                  source_name: ("TC " + $card + " " + $transaction.currency),
                  destination_name: $transaction.description
              }
            ]
        }'
}

create_transfer_transaction_request() {
    local jsonResponse=$1
    local card=$2
    local envelopeId=$3
    local postingDate
    postingDate=$(date '+%Y-%m-%d %H:%M:%S %z')

    jq -n \
        --argjson transaction "$jsonResponse" \
        --arg card "$card" \
        --arg notes "Email ID: $envelopeId"$'\n'"Posting date: $postingDate" \
        '{
            apply_rules: true,
            transactions: [
              {
                  date: $transaction.date,
                  description: $transaction.description,
                  type: "transfer",
                  amount: ($transaction.amount | tostring),
                  currency: $transaction.currency,
                  notes: $notes,
                  source_name: "Cuenta Corriente",
                  destination_name: ("TC " + $card + " " + $transaction.currency)
              }
            ]
        }'
}

create_reversal_transaction_request() {
    local jsonResponse=$1
    local card=$2
    local envelopeId=$3
    local postingDate
    postingDate=$(date '+%Y-%m-%d %H:%M:%S %z')

    jq -n \
        --argjson transaction "$jsonResponse" \
        --arg card "$card" \
        --arg notes "Email ID: $envelopeId"$'\n'"Posting date: $postingDate" \
        '{
            apply_rules: true,
            transactions: [
              {
                  date: $transaction.date,
                  description: $transaction.description,
                  type: "deposit",
                  amount: ($transaction.amount | tostring),
                  currency: $transaction.currency,
                  notes: $notes,
                  source_name: "$transaction.description",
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
    local email_finder_min_date=$6
    local ai_api_key=$7
    local system_prompt envelopes emailFinder_dataFile processedEnvelopeIds
    local envelope envelopeId envelopeDate raw_message message authHeader request response jsonResponse
    local response_with_status http_status
    local fireFlyRequest fireflyResponse currency
    local request_action
    local message_read_status
    local -a message_read_command

    if ! system_prompt=$(cat "$prompt_file"); then
        echo "  - Failed to read $transaction_type prompt file"
        return 1
    fi

    # Retrieving emails from the provider based on the filter
    if ! envelopes=$(himalaya -a "$provider" envelope --json search "($filter) and after \"$email_finder_min_date\"" | jq '.envelopes | map({id, date})'); then
        echo "    - Failed to retrieve envelopes"
        return 1
    fi

    # Identifying already processed envelopes for the date range
    emailFinder_dataFile="$emailFinder_dataDir/$card-$transaction_type.csv"
    if [ ! -f "$emailFinder_dataFile" ] && ! touch "$emailFinder_dataFile"; then
        echo "    - Failed to create data file"
        return 1
    fi
    if ! processedEnvelopeIds=$(awk -F', ' -v minDate="$email_finder_min_date" '$2 > minDate {print $1}' "$emailFinder_dataFile"); then
        echo "    - Failed to read processed envelope IDs"
        return 1
    fi

    if [ -z "$envelopes" ] || [ "$envelopes" = "[]" ]; then
        echo "> No new $transaction_type envelopes for $card"
        return 0
    fi

    # Processing each envelope
    for envelope in $(jq -c '.[]' <<< "$envelopes"); do
        envelopeId=$(jq -r '.id' <<< "$envelope")
        envelopeDate=$(jq -r '.date' <<< "$envelope")

        # Filtering out envelopes that have already been processed
        if grep -Fxq "$envelopeId" <<< "$processedEnvelopeIds"; then
            echo "- Skipping envelope ID: $envelopeId from $envelopeDate: already processed"
            continue
        fi

        echo "- Processing envelope ID: $envelopeId from $envelopeDate"
        message_read_command=(himalaya -a "$provider" message read "$envelopeId")
        if [ "${debug_mode:-false}" = true ]; then
            message_read_command+=(--log-level debug)
        fi
        raw_message=$(timeout --foreground 120s "${message_read_command[@]}")
        message_read_status=$?
        if [ "$message_read_status" -ne 0 ]; then
            if [ "$message_read_status" -eq 124 ]; then
                echo "  - Timed out retrieving message for envelope ID: $envelopeId"
            else
                echo "  - Failed to retrieve message for envelope ID: $envelopeId (exit code $message_read_status)"
            fi
            continue
        fi
        if echo "$raw_message" | grep -q 'Content-Type: text/plain'; then
            message=$(echo "$raw_message" | col -b)
        else
            message=$(html2text -from_encoding UTF-8 <<< "$raw_message" | col -b)
        fi
        # echo -e "  - Message content:\n--\n$message\n--\n"

        # Extracting transaction from message response with AI agent and jq
        case "$transaction_type" in
            "expenses")
                request_action="expense"
                ;;
            "payments")
                request_action="payment"
                ;;
            "reversals")
                request_action="reversal"
                ;;
            *)
                echo "  - Unknown transaction type: $transaction_type"
                continue
                ;;
        esac
        echo "  - Extracting $request_action from message response with AI agent"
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

        # echo "url: http://$ai_agent_ip:$ai_agent_port/v1/chat/completions"
        # echo "authHeader: $authHeader"
        # echo "request: $request"
        response_with_status=$(curl -sS --write-out $'\n%{http_code}' "http://$ai_agent_ip:$ai_agent_port/v1/chat/completions" \
                        -H "Authorization: Bearer $ai_api_key" \
                        -H "Content-Type: application/json" \
                        -X POST \
                        -d "$request") || { echo "  - Failed to get response from AI agent"; continue; }
        http_status=${response_with_status##*$'\n'}
        response=${response_with_status%$'\n'*}
        if [[ ! "$http_status" =~ ^2[0-9]{2}$ ]]; then
            echo "  - Failed to get response from AI agent"
            continue
        fi
        # echo "response: $response"
        jsonResponse=$(jq -r '.choices[0].message.content' <<< "$response") || { echo "  - Failed to parse JSON response from AI agent"; continue; }
        # echo "jsonResponse: $jsonResponse"

        # Posting expense to Firefly III
        echo "  - Posting expense to Firefly III"
        currency=$(jq -r '.currency' <<< "$jsonResponse") || { echo "  - Failed to extract currency from JSON response"; continue; }
        if [ "$transaction_type" = "expenses" ]; then
            fireFlyRequest=$(create_withdrawal_transaction_request "$jsonResponse" "$card" "$envelopeId") || { echo "  - Failed to construct Firefly III request"; continue; }
        elif [ "$transaction_type" = "payments" ]; then
            fireFlyRequest=$(create_transfer_transaction_request "$jsonResponse" "$card" "$envelopeId") || { echo "  - Failed to construct Firefly III request"; continue; }
        elif [ "$transaction_type" = "reversals" ]; then
            fireFlyRequest=$(create_reversal_transaction_request "$jsonResponse" "$card" "$envelopeId") || { echo "  - Failed to construct Firefly III request"; continue; }
        else
            echo "  - Unknown transaction type: $transaction_type"
            continue
        fi

        # echo "fireFlyRequest: $fireFlyRequest"
        response_with_status=$(curl -sSk --write-out $'\n%{http_code}' 'https://192.168.4.117:11700/api/v1/transactions/' \
            -H 'Accept: application/json' \
            -H 'Content-Type: application/json' \
            -H "Authorization: Bearer $firefly_api_token" \
            -X POST \
            -d "$fireFlyRequest") || { echo "  - Failed to post expense to Firefly III"; continue; }
        http_status=${response_with_status##*$'\n'}
        fireflyResponse=${response_with_status%$'\n'*}
        if [[ ! "$http_status" =~ ^2[0-9]{2}$ ]]; then
            echo "  - Failed to post expense to Firefly III"
            continue
        fi
        # echo "fireflyResponse: $fireflyResponse"

        # Save the updated data back to the file
        echo "$envelopeId, $envelopeDate" >> "$emailFinder_dataFile" || { echo "  - Failed to save updated data to file"; continue; }
    done
}
