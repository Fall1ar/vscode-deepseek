# Быстрый старт: DeepSeek в VS Code за 15 минут

Порядок действий. Каждый шаг проверяемый — если прошёл, идём дальше.

---

## Шаг 1. Ключ (2 минуты)

**https://openrouter.ai/keys** → создай ключ. Подписка не нужна: пополняешь баланс,
платишь по факту.

⚠️ **Поставь лимит** на ключе (например $10/мес) — тогда зациклившийся агент не
унесёт больше.

Готовые ключи в аккаунте (все с лимитами, всё через пресет):

| Ключ | Назначение | Лимит |
|---|---|---|
| `vscode-cline` | Cline / Codex / Claude Code | $10/мес |
| `nightly` | ночные батчи | $5/нед |
| `experiments` | эксперименты | $2/мес |

```cmd
setx OPENROUTER_API_KEY "sk-or-v1-..."
```
> `setx` действует до перезапуска терминала и VS Code.

⚠️ **Баланс должен быть > 0**, иначе `402`. Минимум пополнения — $5 за транзакцию:
https://openrouter.ai/settings/credits

---

## Шаг 2. Кто самый дешёвый (1 минута)

```bash
bash scripts/or-price.sh
```

Скрипт покажет всех провайдеров модели, их цены и итог за месяц по твоему профилю,
плюс готовую строку для фиксации. Ключ не нужен — данные публичные.

⚠️ **Важно, проверено на живых запросах:** дефолтная маршрутизация OpenRouter и
суффикс `:floor` сортируют провайдеров **по цене ввода**, а не по итоговой
стоимости. Для agentic-кодинга вывод (reasoning-токены) стоит дороже ввода,
поэтому дефолт уводит на провайдера Wafer — **в 7 раз дороже** на реальном
запросе. Плюс кэш локален для провайдера: смена провайдера между запросами
обнуляет кэш.

**Поэтому фиксируем провайдера через OpenRouter-пресет** (работает в любом
OpenAI-совместимом клиенте — Cline, Kilo, Codex, Claude Code, Aider).

✅ **Пресет `deepseek-cheap` уже создан** — model `deepseek/deepseek-v4.1-flash-1017`,
провайдер `sail-research`, с фолбэком. Проверь, что он на месте:

```bash
bash scripts/or-keys.sh show-preset deepseek-cheap
```

Везде, где раньше писалось `deepseek/deepseek-v4.1-flash-1017`, пиши
**`@preset/deepseek-cheap`**.

Если пресета нет (другой аккаунт), создай:
- в UI: **https://openrouter.ai/settings/presets/new** → slug `deepseek-cheap`,
  model `deepseek/deepseek-v4.1-flash-1017`, provider order `sail-research`;
- или management-ключом: `bash scripts/or-keys.sh preset deepseek-cheap deepseek/deepseek-v4.1-flash-1017 sail-research`.

---

## Шаг 3. Расширения (3 минуты)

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

## Шаг 4. Переменные для Claude Code (2 минуты)

Из `configs/claude-code.env` (вариант A — через OpenRouter):

```cmd
setx ANTHROPIC_BASE_URL "https://openrouter.ai/api"
setx ANTHROPIC_AUTH_TOKEN "sk-or-v1-твой-ключ"
setx ANTHROPIC_MODEL "@preset/deepseek-cheap"
setx ANTHROPIC_DEFAULT_OPUS_MODEL "@preset/deepseek-cheap"
setx ANTHROPIC_DEFAULT_SONNET_MODEL "@preset/deepseek-cheap"
setx ANTHROPIC_DEFAULT_HAIKU_MODEL "@preset/deepseek-cheap"
setx CLAUDE_CODE_SUBAGENT_MODEL "@preset/deepseek-cheap"
setx CLAUDE_CODE_EFFORT_LEVEL "max"
setx CLAUDE_CODE_AUTO_COMPACT_WINDOW "786432"
```

**Перезапусти VS Code** — расширение читает переменные при старте.

---

## Шаг 5. Проверка (1 минута)

```powershell
powershell -ExecutionPolicy Bypass -File scripts\check-env.ps1
```
Покажет, что установлено, найден ли ключ и какие модели доступны.

---

## Шаг 6. Cline → DeepSeek (3 минуты)

Открой Cline в панели слева → ⚙ Settings:

| Поле | Значение |
|---|---|
| API Provider | `OpenAI Compatible` |
| Base URL | `https://openrouter.ai/api/v1` |
| API Key | твой OpenRouter-ключ |
| Model ID | `@preset/deepseek-cheap` |
| Context Window Size | `524288` |
| Max Output Tokens | `65536` |
| Supports Images | `true` |
| Supports Prompt Cache | `true` |

Сначала маленькая задача («покажи структуру проекта»), потом длинные.

---

## Шаг 7. Проверка модели, кэша и цены (1 минута)

```powershell
powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1
```
Скрипт делает два одинаковых запроса: первый — холодный, второй — прогретый.
Покажет `cached_tokens`, **какой провайдер реально ответил** и сколько запрос стоил.
Если кэш = 0%, ты платишь полную ставку за ввод.

---

## Шаг 8. Codex CLI (5 минут, опционально)

```powershell
copy configs\codex-config.toml %USERPROFILE%\.codex\config.toml
```
Ключ берётся из `OPENROUTER_API_KEY` — в файле его нет.

---

## Шаг 9. Graphify — чтобы агент не перечитывал файлы (5 минут)

```bash
uv tool install graphifyy
```
Скопируй `configs/vscode-mcp.json` в `<проект>/.vscode/mcp.json`.

В ассистенте:
```
/graphify .
```
Потом:
```
graphify query "что связывает авторизацию с базой?"
```
Вместо сотен килобайт исходников агент получит путь из узлов с `file:line`.

---

## Шаг 10. Continue и Aider (по желанию)

| Инструмент | Что сделать |
|---|---|
| **Continue** | `configs/continue-config.yaml` → `%USERPROFILE%\.continue\config.yaml`; ключ в `%USERPROFILE%\.continue\.env` как `OPENROUTER_API_KEY=...` |
| **Aider** | `configs/aider.conf.yml` → `%USERPROFILE%\.aider.conf.yml`; ключ через `setx OPENROUTER_API_KEY "..."` |

---

## Что должно получиться

- **Claude Code** отвечает на DeepSeek в VS Code и в терминале.
- **Cline** вносит правки в diff по твоему репозиторию.
- **Счёт** $3–4/мес при твоём объёме через OpenRouter — против $22 за подписку MiniMax.

---

## Если что-то пошло не так

| Симптом | Что делать |
|---|---|
| `401` | для Claude Code base URL = `https://openrouter.ai/api` (без `/v1`), для Cline = `https://openrouter.ai/api/v1` |
| Модель не в каталоге | id должен быть `deepseek/deepseek-v4.1-flash-1017` |
| Ответ приходит «пакетом» | попал в batch-эндпоинт — у него отдельный id `model:batch` |
| Всё валится в `deepseek-v4-pro` | Anthropic-эндпоинт мапит `claude-opus*` — задай `ANTHROPIC_MODEL` явно |
| Счёт вдвое выше | ты в peak-окне (09:00–13:00 МСК в будни) у прямого API DeepSeek |
| Кэш = 0% | префикс не повторяется; проверь `cached_tokens` в выводе `verify-model.ps1` |
| OpenRouter отвечает долго | попал в flex-эндпоинт — убери `:floor` или зафиксируй провайдера |
| Контекст режется | используй `deepseek-flash[1m]` для полного 1M (прямой API) |
| `400` на `reasoning_effort` | допустимы только `none`, `low`, `high`, `max` |
