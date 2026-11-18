# Быстрый старт: DeepSeek в VS Code за 15 минут

Порядок действий. Каждый шаг проверяемый — если прошёл, идём дальше.

---

## Шаг 1. Ключ (2 минуты)

**https://platform.deepseek.com/api_keys** → создай ключ. Подписка не нужна: баланс
пополняешь сам, списывается по факту.

```cmd
setx DEEPSEEK_API_KEY "sk-..."
```
> `setx` действует до перезапуска терминала и VS Code.

---

## Шаг 2. Расширения (3 минуты)

```cmd
code --install-extension anthropic.claude-code
code --install-extension ddcode-gui.deepseek-chat-vscode
code --install-extension saoudrizwan.claude-dev
```

- `anthropic.claude-code` — **Claude Code**, основной агент. На DeepSeek работает
  через Anthropic-совместимый эндпоинт.
- `ddcode-gui.deepseek-chat-vscode` — три движка в одном чате (Claude Agent SDK,
  Codex SDK, DeepSeek Harness) + MCP + встроенный терминал.
- `saoudrizwan.claude-dev` — **Cline**, агент с правками прямо в редакторе.

---

## Шаг 3. Переменные для Claude Code (2 минуты)

Из `configs/claude-code.env`:

```cmd
setx ANTHROPIC_BASE_URL "https://api.deepseek.com/anthropic"
setx ANTHROPIC_AUTH_TOKEN "sk-твой-ключ"
setx ANTHROPIC_MODEL "deepseek-flash[1m]"
setx ANTHROPIC_DEFAULT_OPUS_MODEL "deepseek-flash[1m]"
setx ANTHROPIC_DEFAULT_SONNET_MODEL "deepseek-flash[1m]"
setx ANTHROPIC_DEFAULT_HAIKU_MODEL "deepseek-flash"
setx CLAUDE_CODE_SUBAGENT_MODEL "deepseek-flash"
setx CLAUDE_CODE_EFFORT_LEVEL "max"
setx CLAUDE_CODE_AUTO_COMPACT_WINDOW "786432"
```

**Перезапусти VS Code** — расширение читает переменные при старте.

---

## Шаг 4. Проверка (1 минута)

```powershell
powershell -ExecutionPolicy Bypass -File scripts\check-env.ps1
```
Покажет, что установлено, найден ли ключ, какие модели доступны и в каком ты сейчас
ценовом окне (peak или off-peak).

---

## Шаг 5. Cline → DeepSeek (3 минуты)

Открой Cline в панели слева → ⚙ Settings:

| Поле | Значение |
|---|---|
| API Provider | `OpenAI Compatible` |
| Base URL | `https://api.deepseek.com/v1` |
| API Key | твой DeepSeek-ключ |
| Model ID | `deepseek-flash` |
| Context Window Size | `524288` |
| Max Output Tokens | `65536` |
| Supports Images | `true` |
| Supports Prompt Cache | `true` |

Или одной командой:
```powershell
cline auth -p openai-compatible -k "sk-твой-ключ" -m deepseek-flash -b https://api.deepseek.com/v1
```

Сначала дай маленькую задачу («покажи структуру проекта»), убедись, что ответ пришёл.
Потом — длинные агентные задачи.

---

## Шаг 6. Проверка модели и кэша (1 минута)

```powershell
powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1
```
Скрипт делает два одинаковых запроса: первый — холодный, второй — прогретый.
Покажет `prompt_cache_hit_tokens` и посчитает цену в текущем окне. Если кэш = 0%,
значит повторяющийся префикс не совпадает и ты платишь полную ставку за ввод.

---

## Шаг 7. Codex CLI (5 минут, опционально)

```powershell
copy configs\codex-config.toml %USERPROFILE%\.codex\config.toml
```
Ключ берётся из `DEEPSEEK_API_KEY` — в файле его нет.

---

## Шаг 8. Graphify — чтобы агент не перечитывал файлы (5 минут)

```bash
uv tool install graphifyy
```
Скопируй `configs/vscode-mcp.json` в `<проект>/.vscode/mcp.json`.

В ассистенте:
```
/graphify .
```
Потом спрашивай:
```
graphify query "что связывает авторизацию с базой?"
```
Вместо сотен килобайт исходников агент получит путь из узлов с `file:line`.

---

## Шаг 9. Continue и Aider (по желанию)

| Инструмент | Что сделать |
|---|---|
| **Continue** | `configs/continue-config.yaml` → `%USERPROFILE%\.continue\config.yaml`; ключ в `%USERPROFILE%\.continue\.env` как `DEEPSEEK_API_KEY=...` |
| **Aider** | `configs/aider.conf.yml` → `%USERPROFILE%\.aider.conf.yml`; ключ через `setx DEEPSEEK_API_KEY "..."` |

---

## Что должно получиться

- **Claude Code** в VS Code и в терминале отвечает на DeepSeek, поиск работает.
- **Cline** вносит правки в diff по твоему репозиторию.
- **DD Code GUI** даёт три движка и MCP в одном окне.
- **Счёт** ниже $10/мес при твоём объёме — если работаешь в off-peak и кэш ловится.

---

## Если что-то пошло не так

| Симптом | Что делать |
|---|---|
| `401` | проверь, что ключ от DeepSeek и base URL `https://api.deepseek.com` |
| Модель не в каталоге | используй `deepseek-flash`; `deepseek-chat`/`deepseek-reasoner` устарели |
| Claude Code не видит модель | не заданы `ANTHROPIC_*`; перезапусти VS Code после `setx` |
| Всё идёт через `deepseek-v4-pro` | Anthropic-эндпоинт маппит `claude-opus*` на pro — задай `ANTHROPIC_MODEL` явно |
| Счёт вдвое выше | ты в peak-окне (09:00–13:00 МСК в будни) — сдвинь сессию на вечер |
| Кэш = 0% | префикс не повторяется; проверь `prompt_cache_hit_tokens` в выводе скрипта |
| Контекст режется на 128K | нужен `deepseek-flash[1m]` |
| `400` на `reasoning_effort` | допустимы только `none`, `low`, `high`, `max` |
