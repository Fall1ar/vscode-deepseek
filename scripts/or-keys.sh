#!/usr/bin/env bash
# Управление API-ключами OpenRouter через Management API.
# Требуется MANAGEMENT-ключ (OpenRouter -> Settings -> Management API Keys), не inference-ключ.
#
#   export OPENROUTER_MANAGEMENT_KEY="sk-or-v1-..."
#   ./or-keys.sh list
#   ./or-keys.sh create "vscode-cline" 10 monthly     # лимит $10, сброс 1-го числа
#   ./or-keys.sh create "experiments" 2 weekly
#   ./or-keys.sh enable  <hash>
#   ./or-keys.sh disable <hash>
#   ./or-keys.sh delete  <hash>
set -euo pipefail

API="https://openrouter.ai/api/v1"

if [ -z "${OPENROUTER_MANAGEMENT_KEY:-}" ]; then
  echo "Ошибка: не задан OPENROUTER_MANAGEMENT_KEY" >&2
  echo "Создай Management-ключ: https://openrouter.ai/settings/keys -> Management API Keys" >&2
  exit 1
fi

auth() {
  curl -sS --max-time 30 \
    -H "Authorization: Bearer ${OPENROUTER_MANAGEMENT_KEY}" \
    -H "Content-Type: application/json" \
    "$@"
}

have_jq() { command -v jq >/dev/null 2>&1; }

cmd_list() {
  auth "${API}/keys" > /tmp/or_keys.json
  if have_jq; then
    jq -r '.data[] | "  \(.hash[0:12])  \(.name)  |  limit: \(.limit // "∞") USD  reset: \(.limit_reset // "never")  |  used: \(.usage)  remaining: \(.limit_remaining // "-")  |  disabled: \(.disabled)  last_used: \(.last_used_at // "never")"' /tmp/or_keys.json
  else
    cat /tmp/or_keys.json
  fi
}

cmd_create() {
  name="${1:?имя ключа}"
  limit="${2:-}"
  reset="${3:-monthly}"

  body=$(printf '{"name":"%s"' "$name")
  if [ -n "$limit" ]; then
    body=$(printf '%s,"limit":%s' "$body" "$limit")
  fi
  if [ "$reset" != "none" ]; then
    body=$(printf '%s,"limit_reset":"%s"' "$body" "$reset")
  fi
  body=$(printf '%s}' "$body")

  resp=$(auth -X POST "${API}/keys" -d "$body")

  if have_jq; then
    key=$(printf '%s' "$resp" | jq -r '.key // empty')
    hash=$(printf '%s' "$resp" | jq -r '.data.hash // empty')
    echo "Создан ключ: ${name}"
    if [ -n "$hash" ]; then echo "  hash: ${hash}"; fi
    if [ -n "$key" ]; then
      echo "  КЛЮЧ (виден один раз): ${key}"
      echo "  Сохрани его в secret store и сразу удали из переписки."
    fi
  else
    printf '%s\n' "$resp"
  fi
}

cmd_disable() {
  hash="${1:?hash ключа}"
  auth -X PATCH "${API}/keys/${hash}" -d '{"disabled":true}' >/dev/null
  echo "Ключ ${hash} отключён (не удалён)."
}

cmd_enable() {
  hash="${1:?hash ключа}"
  auth -X PATCH "${API}/keys/${hash}" -d '{"disabled":false}' >/dev/null
  echo "Ключ ${hash} включён."
}

cmd_delete() {
  hash="${1:?hash ключа}"
  auth -X DELETE "${API}/keys/${hash}" >/dev/null
  echo "Ключ ${hash} удалён безвозвратно."
}

cmd_preset() {
  slug="${1:-deepseek-cheap}"
  model="${2:-deepseek/deepseek-v4.1-flash-1017}"
  provider="${3:-sail-research}"
  auth -X POST "${API}/presets/${slug}/chat/completions" \
    -d "{\"model\":\"${model}\",\"provider\":{\"order\":[\"${provider}\"],\"allow_fallbacks\":true}}" >/dev/null
  echo "Пресет ${slug}: модель ${model}, провайдер ${provider} (с фолбэком)"
  echo "Использовать: model = \"@preset/${slug}\""
}

cmd_preset_show() {
  slug="${1:-deepseek-cheap}"
  auth "${API}/presets/${slug}" | head -c 600
  echo
}

case "${1:-}" in
  list)    shift; cmd_list "$@" ;;
  create)  shift; cmd_create "$@" ;;
  disable) shift; cmd_disable "$@" ;;
  enable)  shift; cmd_enable "$@" ;;
  delete)  shift; cmd_delete "$@" ;;
  preset)  shift; cmd_preset "$@" ;;
  show-preset) shift; cmd_preset_show "$@" ;;
  *)
    echo "Использование: $0 {list|create <name> [limit] [daily|weekly|monthly|none]|enable <hash>|disable <hash>|delete <hash>|preset [slug] [model] [provider]|show-preset [slug]}" >&2
    exit 2
    ;;
esac
