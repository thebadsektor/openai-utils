#!/bin/bash

# OpenAI API Key Inference Test Script
# Usage: ./test_openai_inference.sh [API_KEY]
# If no API_KEY is provided, it will use OPENAI_API_KEY environment variable

set -e

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Get API key from argument or environment variable
if [ $# -eq 1 ]; then
    API_KEY="$1"
elif [ -n "$OPENAI_API_KEY" ]; then
    API_KEY="$OPENAI_API_KEY"
else
    echo -e "${RED}Error: No API key provided.${NC}"
    echo "Usage: $0 [API_KEY]"
    echo "Or set OPENAI_API_KEY environment variable"
    exit 1
fi

# Validate API key format (should start with sk- or sk-proj-)
if [[ ! "$API_KEY" =~ ^sk-(proj-)?[a-zA-Z0-9_-]{20,} ]]; then
    echo -e "${YELLOW}Warning: API key doesn't match expected format (should start with 'sk-' or 'sk-proj-')${NC}"
fi

echo "API Key is doing some crowd work..."
echo "API Key: ${API_KEY:0:7}...${API_KEY: -4}"
echo

# First, check available models
echo -e "${BLUE}Step 1: Checking available comedians...${NC}"
models_response=$(curl -s -w "\n%{http_code}" \
    -H "Authorization: Bearer $API_KEY" \
    -H "Content-Type: application/json" \
    "https://api.openai.com/v1/models")

models_http_code=$(echo "$models_response" | tail -n1)
models_body=$(echo "$models_response" | sed '$d')

if [ "$models_http_code" != "200" ]; then
    echo -e "${RED}✗ Failed to fetch models (HTTP $models_http_code)${NC}"
    echo "Response: $models_body"
    exit 1
fi

# Check for GPT models
gpt_models=$(echo "$models_body" | grep -o '"gpt-[^"]*"' | head -5 | tr -d '"' || echo "")
if [ -z "$gpt_models" ]; then
    echo -e "${YELLOW}Warning: No GPT models found, trying with gpt-3.5-turbo${NC}"
    MODEL="gpt-3.5-turbo"
else
    MODEL=$(echo "$gpt_models" | head -n1)
fi

echo -e "${GREEN}✓ Found a funny one${NC}"
echo "Using model: $MODEL"
echo

# Now perform a test inference
echo -e "${BLUE}Step 2: Browsing the joke book..${NC}"

# Create the JSON payload
# Check if model is a search model (doesn't support temperature/top_p)
if [[ "$MODEL" == *"search"* ]]; then
    json_payload=$(cat << EOF
{
  "model": "$MODEL",
  "messages": [
    {
      "role": "user",
      "content": "Tell me a short, unique programming joke. Pick something different every time. [Session ID: $(date +%s)]"
    }
  ],
  "max_tokens": 50
}
EOF
)
else
    json_payload=$(cat << EOF
{
  "model": "$MODEL",
  "messages": [
    {
      "role": "user",
      "content": "Tell me a short, unique programming joke. Pick something different every time. [Session ID: $(date +%s)]"
    }
  ],
  "max_tokens": 50,
  "temperature": 1.0,
  "top_p": 1
}
EOF
)
fi

# Make the inference request
inference_response=$(curl -s -w "\n%{http_code}" \
    -X POST \
    -H "Authorization: Bearer $API_KEY" \
    -H "Content-Type: application/json" \
    -d "$json_payload" \
    "https://api.openai.com/v1/chat/completions")

inference_http_code=$(echo "$inference_response" | tail -n1)
inference_body=$(echo "$inference_response" | sed '$d')

echo "HTTP Status Code: $inference_http_code"

case $inference_http_code in
    200)
        echo -e "${GREEN}✓ Found a hit!${NC}"
        
        # Extract the response content
        if command -v jq >/dev/null 2>&1; then
            # Use jq if available for clean JSON parsing
            response_content=$(echo "$inference_body" | jq -r '.choices[0].message.content' 2>/dev/null || echo "Failed to parse response")
            usage_info=$(echo "$inference_body" | jq -r '.usage | "Tokens used - Prompt: \(.prompt_tokens), Completion: \(.completion_tokens), Total: \(.total_tokens)"' 2>/dev/null || echo "")
        else
            # Fallback to grep/sed for basic extraction
            response_content=$(echo "$inference_body" | grep -o '"content":"[^"]*"' | sed 's/"content":"//' | sed 's/"$//' || echo "Failed to parse response")
            usage_info=$(echo "$inference_body" | grep -o '"total_tokens":[0-9]*' | sed 's/"total_tokens":/Total tokens used: /' || echo "")
        fi
        
        echo
        echo -e "${GREEN}Opening act:${NC} $response_content"
        if [ -n "$usage_info" ]; then
            echo -e "${BLUE}Backstage stats:${NC} $usage_info"
        fi
        echo
        echo -e "${GREEN}🎉 API key passed the vibe check!${NC}"
        ;;
    401)
        echo -e "${RED}✗ API key is an L${NC}"
        echo "Response: $inference_body"
        exit 1
        ;;
    429)
        echo -e "${YELLOW}⚠ Rate limit exceeded${NC}"
        echo "Response: $inference_body"
        echo -e "${YELLOW}⚠ Too many jokes in a row — the comedian needs a breather.${NC}"
        exit 1
        ;;
    403)
        echo -e "${RED}✗ Bouncer says: you’re not on the guest list.${NC}"
        echo "Response: $inference_body"
        exit 1
        ;;
    400)
        echo -e "${RED}✗ Bad setup — the comedian forgot their punchline.${NC}"
        echo "Response: $inference_body"
        exit 1
        ;;
    *)
        echo -e "${RED}✗ The mic cut out mid-joke. Unexpected response from backstage.${NC}"
        echo "Response: $inference_body"
        exit 1
        ;;
esac
