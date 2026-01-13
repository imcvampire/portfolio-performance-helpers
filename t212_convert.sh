#!/usr/bin/env bash
#
# T212 CSV Converter - Converts Trading 212 CSV exports to a different format
#
# Usage: ./t212_convert.sh <input_csv_file>
#

set -euo pipefail

# Check for input file argument
if [[ $# -lt 1 ]]; then
    echo "Usage: $0 <input_csv_file>"
    echo "Example: $0 from_2024-01-01_to_2025-12-31_xy.csv"
    exit 1
fi

input_file="$1"

# Check if file exists
if [[ ! -f "$input_file" ]]; then
    echo "Error: File '$input_file' not found."
    exit 1
fi

# Generate output filename
basename="${input_file%.csv}"
output_file="${basename}_out.csv"

awk -F',' '
BEGIN {
    OFS=","
    # Print header
    print "\"ID\"", "\"Type\"", "\"DateTime\"", "\"ISIN\"", "\"Ticker symbol\"", "\"Name\"", "\"Note\"", "\"Shares\"", "\"Gross Amount\"", "\"Currency Gross Amount\"", "\"Exchange rate\"", "\"Result\"", "\"Currency (Result)\"", "\"Value\"", "\"Transaction Currency\"", "\"Currency conversion fee\"", "\"Currency (Currency conversion fee)\"", "\"Date\"", "\"Time\"", "\"Cash Account\"", "\"Securities Account\"", "\"Offset Account\""
}

NR == 1 {
    # Parse header to find column indices
    for (i = 1; i <= NF; i++) {
        gsub(/"/, "", $i)
        header[tolower($i)] = i
    }
    next
}

{
    # Parse CSV fields (handle quoted fields with commas)
    n = parse_csv($0, fields)
    
    id = get_field("id")
    type = get_field("action")
    datetime = get_field("time")
    isin = get_field("isin")
    ticker = get_field("ticker")
    name = get_field("name")
    note = get_field("notes")
    
    # Shares: try "quantity" first, then "no. of shares"
    shares = get_field("quantity")
    if (shares == "") shares = get_field("no. of shares")
    if (shares != "") shares = shares + 0
    
    gross_amount = get_field("price / share")
    if (gross_amount != "") gross_amount = gross_amount + 0
    
    currency_gross = get_field("currency (price / share)")
    
    exchange_rate = get_field("exchange rate")
    
    result = get_field("result")
    currency_result = get_field("currency (result)")
    
    value = get_field("total")
    if (value != "") value = value + 0
    
    transaction_currency = get_field("currency (total)")
    
    conv_fee = get_field("currency conversion fee")
    if (conv_fee != "") conv_fee = conv_fee + 0
    
    currency_conv_fee = get_field("currency (currency conversion fee)")
    
    # Extract date and time from datetime
    split(datetime, dt_parts, " ")
    date_val = dt_parts[1]
    split(dt_parts[2], time_parts, ".")
    time_val = time_parts[1]
    
    # Fix exchange rate
    if (exchange_rate == "Not available" || exchange_rate == "") {
        exchange_rate = 1
    } else {
        exchange_rate = exchange_rate + 0
    }
    
    # Invert exchange rate if Currency (Result) is not empty
    if (currency_result != "") {
        exchange_rate = 1 / exchange_rate
    }
    exchange_rate = sprintf("%.4f", exchange_rate)
    
    # Fix dividend gross value
    if (type == "Dividend (Dividend)") {
        if (shares != "" && gross_amount != "") {
            gross_amount = shares * gross_amount
            gross_amount = sprintf("%.2f", gross_amount)
            value = sprintf("%.2f", gross_amount * exchange_rate)
        }
    }
    
    # Cash Account
    cash_account = "T212 " transaction_currency
    
    # Securities Account
    if (currency_gross == "") {
        securities_account = ""
    } else {
        securities_account = "T212 " currency_gross
    }
    
    offset_account = ""
    
    # Output row
    print quote(id), quote(type), quote(datetime), quote(isin), quote(ticker), quote(name), quote(note), quote(shares), quote(gross_amount), quote(currency_gross), quote(exchange_rate), quote(result), quote(currency_result), quote(value), quote(transaction_currency), quote(conv_fee), quote(currency_conv_fee), quote(date_val), quote(time_val), quote(cash_account), quote(securities_account), quote(offset_account)
}

function quote(s) {
    gsub(/"/, "\"\"", s)
    return "\"" s "\""
}

function get_field(name,    idx) {
    idx = header[name]
    if (idx && idx in fields) {
        return fields[idx]
    }
    return ""
}

function parse_csv(line, arr,    i, j, c, len, field, in_quotes) {
    len = length(line)
    i = 1
    j = 1
    field = ""
    in_quotes = 0
    delete arr
    
    while (i <= len) {
        c = substr(line, i, 1)
        
        if (in_quotes) {
            if (c == "\"") {
                if (substr(line, i+1, 1) == "\"") {
                    field = field "\""
                    i++
                } else {
                    in_quotes = 0
                }
            } else {
                field = field c
            }
        } else {
            if (c == "\"") {
                in_quotes = 1
            } else if (c == ",") {
                arr[j] = field
                j++
                field = ""
            } else {
                field = field c
            }
        }
        i++
    }
    arr[j] = field
    return j
}
' "$input_file" > "$output_file"

echo "Converted: $input_file -> $output_file"
