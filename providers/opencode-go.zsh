# providers/opencode-go.zsh - OpenCode Go provider
# OpenAI-compatible subscription API at https://opencode.ai/zen/go
# API key: get one at opencode.ai/auth, or retrieve via: pass tokens/opencode
# Note: json_schema (structured outputs) is NOT supported, uses json_object instead

typeset -g ZSH_AI_CMD_OPENCODE_GO_MODEL=${ZSH_AI_CMD_OPENCODE_GO_MODEL:-'deepseek-v4-flash'}
typeset -g ZSH_AI_CMD_OPENCODE_GO_BASE_URL=${ZSH_AI_CMD_OPENCODE_GO_BASE_URL:-'https://opencode.ai/zen/go/v1/chat/completions'}

_zsh_ai_cmd_opencode_go_call() {
  local input=$1
  local prompt=$2

  # OpenCode Go uses json_object mode (no json_schema support), so embed
  # the format hint directly in the system prompt like the DeepSeek provider.
  local json_prompt="${prompt}
$_ZSH_AI_CMD_PROMPT_STRUCTURED

Respond with valid JSON only. Format: {\"command\": \"best command\", \"destructive\": false, \"alternatives\": [{\"command\": \"alternative\", \"destructive\": false}]}"

  # npv12: 4096 tokens — deepseek-v4-flash is a reasoning model
  # that burns ~500-1500 tokens on internal "thinking" before emitting content
  local payload
  payload=$(command jq -nc \
    --arg model "$ZSH_AI_CMD_OPENCODE_GO_MODEL" \
    --arg system "$json_prompt" \
    --arg content "$input" \
    '{
      model: $model,
      max_tokens: 4096,
      messages: [
        {role: "system", content: $system},
        {role: "user", content: $content}
      ],
      response_format: {type: "json_object"}
    }')

  local response
  # npv12: 60s timeout — reasoning model can take >30s for complex queries
  response=$(command curl -sS --max-time 60 "$ZSH_AI_CMD_OPENCODE_GO_BASE_URL" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer $OPENCODE_GO_API_KEY" \
    -d "$payload" 2>/dev/null)

  # Debug log
  if [[ $ZSH_AI_CMD_DEBUG == true ]]; then
    {
      print -- "=== $(date '+%Y-%m-%d %H:%M:%S') [opencode-go] ==="
      print -- "--- REQUEST ---"
      command jq . <<< "$payload"
      print -- "--- RESPONSE ---"
      command jq . <<< "$response" 2>/dev/null || print -r -- "$response"
      print ""
    } >>$ZSH_AI_CMD_LOG
  fi

  # Check for API error
  local error_msg
  error_msg=$(print -r -- "$response" | command jq -re '.error.message // empty' 2>/dev/null)
  if [[ -n $error_msg ]]; then
    print -u2 "zsh-ai-cmd [opencode-go]: $error_msg"
    return 1
  fi

  # Extract suggestions from response (wire format: D/S<TAB>command per line)
  _zsh_ai_cmd_extract "$response" '.choices[0].message.content'
}

# Chat variant: used by _zsh_ai_cmd_chat for programmatic callers (ai, generate_commit).
# Difference from _call:
# - Does NOT prepend $_ZSH_AI_CMD_PROMPT_STRUCTURED (caller's prompt controls output)
# - Does NOT use json_object response format (supports markdown/plain text/custom JSON)
# - Returns raw .choices[0].message.content (no wire format conversion)
_zsh_ai_cmd_opencode_go_chat() {
  local input=$1
  local prompt=$2

  local payload
  payload=$(command jq -nc \
    --arg model "$ZSH_AI_CMD_OPENCODE_GO_MODEL" \
    --arg system "$prompt" \
    --arg content "$input" \
    '{
      model: $model,
      max_tokens: 4096,
      messages: [
        {role: "system", content: $system},
        {role: "user", content: $content}
      ]
    }')

  local response
  response=$(command curl -sS --max-time 60 "$ZSH_AI_CMD_OPENCODE_GO_BASE_URL" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer $OPENCODE_GO_API_KEY" \
    -d "$payload" 2>/dev/null)

  # Check for API error
  local error_msg
  error_msg=$(print -r -- "$response" | command jq -re '.error.message // empty' 2>/dev/null)
  if [[ -n $error_msg ]]; then
    print -u2 "zsh-ai-cmd [opencode-go]: $error_msg"
    return 1
  fi

  # Extract raw content — no fromjson/JQ_EMIT, caller's prompt owns the format
  print -r -- "$response" | command jq -re '.choices[0].message.content // empty' 2>/dev/null
}

_zsh_ai_cmd_opencode_go_key_error() {
  print -u2 ""
  print -u2 "zsh-ai-cmd: OPENCODE_GO_API_KEY not found"
  print -u2 ""
  print -u2 "Set it via environment variable:"
  print -u2 "  export OPENCODE_GO_API_KEY='...'"
  print -u2 ""
  print -u2 "Or retrieve from pass:"
  print -u2 "  export OPENCODE_GO_API_KEY=\$(pass tokens/opencode)"
  print -u2 ""
  print -u2 "Or store in macOS Keychain:"
  print -u2 "  security add-generic-password -s 'opencode-go-api-key' -a '\$USER' -w '...'"
  print -u2 ""
  print -u2 "Get your API key at: https://opencode.ai/auth"
}
