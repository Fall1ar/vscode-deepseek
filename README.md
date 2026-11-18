# DeepSeek в VS Code — рабочий план

Цель: гонять **DeepSeek V4.1 Flash** в VS Code, в терминале и в агентах — и платить
за это меньше, чем за любую подписку фронтир-моделей.

Почему именно DeepSeek: это **кодовая** модель, а не «универсальная подписка».
На 18.11.2026 актуальная версия — `DeepSeek-V4.1-Flash-1017` (MoE 552B, 16B активных,
контекст 1 048 576, вывод до 384K, мультимодальность, tool calling, FIM, MIT, веса открыты).

| Бенчмарк | DeepSeek V4.1 Flash-1017 | MiniMax M3.1-Flash | Kimi K3 | GLM-5.3 | GPT-5.6 Sol | Opus 5 |
|---|---|---|---|---|---|---|
| Terminal-Bench 4.0 | **42.3** | 38.1 | 12.6 | 37.9 | 39.9 | **51.8** |
| DeepSWE v1.1 | **77.0** | 73.7 | 67.5 | 66.9 | 73.0 | 74.0 |
| NL2Repo-Bench | **68.2** | 61.2 | 58.0 | 58.0 | 56.8 | **75.3** |
| Automation-Bench v1.0.6 | 60.5 | **62.8** | 46.7 | 48.8 | 45.8 | 50.3 |
| HLE (без инструментов) | 42.6 | **43.4** | 43.5 | 42.3 | 49.5 | **55.6** |

И при этом он **в разы дешевле** и умеет работать через Anthropic-совместимый API —
то есть подключается к Claude Code без единой строчки кода.

---

## Ключ

**https://platform.deepseek.com/api_keys** → создай ключ. Подписка не нужна: аккаунт
пополняется балансом, списывается по факту.

```cmd
setx DEEPSEEK_API_KEY "sk-..."
```

Ключ один на все маршруты ниже. Храни в secret store, не в репозитории.

---

## Маршрут 1 — Claude Code на DeepSeek (основной)

Это главная фишка: у DeepSeek есть **Anthropic-совместимый эндпоинт**, поэтому
официальный Claude Code (и его расширение для VS Code) работает на DeepSeek как на
родной модели. Web Search внутри Claude Code идёт через DeepSeek и сейчас бесплатен.

Готовый файл с переменными: `configs/claude-code.env`. Суть:

```cmd
setx ANTHROPIC_BASE_URL "https://api.deepseek.com/anthropic"
setx ANTHROPIC_AUTH_TOKEN "sk-..."
setx ANTHROPIC_MODEL "deepseek-flash[1m]"
setx ANTHROPIC_DEFAULT_OPUS_MODEL "deepseek-flash[1m]"
setx ANTHROPIC_DEFAULT_SONNET_MODEL "deepseek-flash[1m]"
setx ANTHROPIC_DEFAULT_HAIKU_MODEL "deepseek-flash"
setx CLAUDE_CODE_SUBAGENT_MODEL "deepseek-flash"
setx CLAUDE_CODE_EFFORT_LEVEL "max"
setx CLAUDE_CODE_AUTO_COMPACT_WINDOW "786432"
```

Детали, которые экономят деньги:
- `deepseek-flash[1m]` — вариант с полным контекстом 1M. Без суффикса — дешевле по умолчанию.
- `CLAUDE_CODE_AUTO_COMPACT_WINDOW=786432` — автосжатие на 768K, чтобы не упереться в лимит.
- `CLAUDE_CODE_SUBAGENT_MODEL=deepseek-flash` — субагенты без суффикса `[1m]`: им хватает.
- Эндпоинт сам мапит имена моделей Claude: `claude-opus*` → `deepseek-v4-pro`,
  `claude-sonnet*`/`claude-haiku*` → `deepseek-flash`.

Установка:
```cmd
npm install -g @anthropic-ai/claude-code
code --install-extension anthropic.claude-code
```

---

## Маршрут 2 — агент в редакторе (Cline / Kilo Code)

| Поле | Значение |
|---|---|
| API Provider | `OpenAI Compatible` |
| Base URL | `https://api.deepseek.com/v1` |
| API Key | твой DeepSeek-ключ |
| Model ID | `deepseek-flash` |
| Context Window Size | `524288` (или 1048576 для `deepseek-flash[1m]`) |
| Max Output Tokens | `65536` |
| Supports Images | `true` |
| Supports Prompt Cache | `true` |

Готовые файлы: `configs/cline-provider.json`, `configs/kilo-code-settings.json`.
Импорт в Roo/Kilo — через `"roo-cline.autoImportSettingsPath"` в `settings.json`.

```cmd
code --install-extension saoudrizwan.claude-dev
```

---

## Маршрут 3 — Codex CLI

`configs/codex-config.toml` → `%USERPROFILE%\.codex\config.toml`:

```toml
model = "deepseek-flash"
model_provider = "deepseek"
model_context_window = 524288
preferred_auth_method = "apikey"
requires_openai_auth = false

[model_providers.deepseek]
name = "DeepSeek"
base_url = "https://api.deepseek.com/v1"
env_key = "DEEPSEEK_API_KEY"
wire_api = "chat"
```

Ключа в файле нет — он читается из `DEEPSEEK_API_KEY`.
`wire_api = "chat"`: у DeepSeek есть и Responses API, но с ним Codex спотыкается
о несовпадение полей; Chat Completions надёжнее.

---

## Маршрут 4 — Continue и Aider

| Инструмент | Что сделать |
|---|---|
| **Continue** | `configs/continue-config.yaml` → `%USERPROFILE%\.continue\config.yaml`; ключ в `%USERPROFILE%\.continue\.env` как `DEEPSEEK_API_KEY=...` |
| **Aider** | `configs/aider.conf.yml` → `%USERPROFILE%\.aider.conf.yml`; ключ через `setx DEEPSEEK_API_KEY "..."` |

---

## Маршрут 5 — расширения VS Code

| Расширение | Что даёт |
|---|---|
| `anthropic.claude-code` | официальный Claude Code в VS Code; на DeepSeek — через переменные выше |
| `ddcode-gui.deepseek-chat-vscode` | три движка в одном чате (Claude Agent SDK + Codex SDK + **DeepSeek Harness**), MCP, встроенный терминал, sandbox |
| `maskzh.claude-code-integration` | быстрый запуск Claude Code с пресетом DeepSeek прямо из заголовка редактора |
| `saoudrizwan.claude-dev` | Cline — агент с правками в diff |

---

## Graphify — чтобы агент не перечитывал файлы

```bash
uv tool install graphifyy
```

`configs/vscode-mcp.json` → `<проект>/.vscode/mcp.json`. В ассистенте:

```
/graphify .
graphify query "что связывает авторизацию с базой?"
```

Вместо сотен килобайт исходников агент получает путь из узлов с `file:line`.

---

## Бюджет: сколько это стоит

### Цены официального API (за 1M токенов)

| | Ввод (кэш-промах) | Ввод (кэш-хит) | Вывод |
|---|---|---|---|
| **off-peak** | $0.15 | **$0.003** | $0.60 |
| **peak** | $0.30 | $0.006 | $1.20 |

**Peak-окно: 01:00–04:00 и 06:00–10:00 UTC, Пн–Пт** (= 04:00–07:00 и 09:00–13:00 МСК).
Всё остальное, включая выходные и китайские праздники, — off-peak. Off-peak ровно вдвое
дешевле, так что **кодить вечером и в выходные выгодно**.

Кэш префикса **автоматический**: повторил системный промпт — платишь $0.003 вместо
$0.15. Никаких заголовков и флагов. В `usage` приходят `prompt_cache_hit_tokens`
и `prompt_cache_miss_tokens`.

Ориентир для месяца (100 сессий × 40 ходов × ~100k контекста, 95% кэша, 2–3M вывода):

| Схема | В месяц |
|---|---|
| DeepSeek напрямую, off-peak | **~$5–6** |
| DeepSeek напрямую, peak | ~$11 |
| Через OpenRouter (Sail Research) | ~$3.6 |

Сравни: M Plan Go — $22/мес, MiniMax API — ~$9–18/мес на том же объёме.

### Запасной маршрут: OpenRouter

Если нужен ещё дешевле или официальный API недоступен — у модели **51 провайдер**
с разбросом цен в 7 раз:

| Провайдер | Input | Output | Кэш |
|---|---|---|---|
| **Sail Research** (fp4) | $0.04/M | **$0.07/M** | $0.007/M |
| Particle AI (flex) | $0.04/M | $0.30/M | $0.015/M |
| DeepInfra (flex) | $0.078/M | $0.235/M | $0.0024/M |
| batch `:batch` | $0.036/M | $0.15/M | $0.003/M |

Фиксация провайдера — в теле запроса:
```json
{"provider": {"order": ["sail-research"], "allow_fallbacks": false}}
```

Скрипты управления OpenRouter:
- `scripts/orcheck.ps1` — кредиты, расход по ключу, прогноз месяца, цены провайдеров;
- `scripts/or-keys.sh` — создание ключей с лимитом расхода, enable/disable/delete.

⚠️ Через OpenRouter код и промпты идут через сторонний роутер, политика данных
зависит от хоста. Для приватных репозиториев прямой API DeepSeek спокойнее.

---

## Грабли

| Симптом | Причина | Что делать |
|---|---|---|
| `401` | ключ не тот или другой регион | `https://api.deepseek.com`, не `api.deepseek.com/v1` в поле base URL без `/v1`? — наоборот: с `/v1` работает, без — тоже; проверь, что ключ не обрезан |
| `model not found` | имя модели | `deepseek-flash` (актуальный) или `deepseek-v4-pro`; старые `deepseek-chat`/`deepseek-reasoner` больше не актуальны |
| Claude Code не видит модель | не заданы переменные | `ANTHROPIC_BASE_URL` + `ANTHROPIC_AUTH_TOKEN` + `ANTHROPIC_MODEL`; перезапусти терминал |
| В Claude Code всё валится в `deepseek-v4-pro` | маппинг имён Claude | используй `ANTHROPIC_MODEL` явно, а не полагайся на opus-имена |
| Счёт выше ожидаемого | работаешь в peak-окне | сдвинь тяжёлые сессии на вечер/выходные — вдвое дешевле |
| Счёт выше ожидаемого, но и в off-peak | кэш не попадает | проверь `prompt_cache_hit_tokens`; у DeepSeek кэш автоматический, но префикс должен совпадать |
| Контекст обрезается на 128K | не та модель | `deepseek-flash[1m]` для полного 1M |
| `400` на `reasoning_effort` | неверное значение | у DeepSeek допустимы `none`, `low`, `high`, `max` |
| В Cline пустые ответы | не выставлен Context Window Size | 524288 и `supportsPromptCache: true` |

---

## Чеклист

```cmd
:: 1. ключ
setx DEEPSEEK_API_KEY "sk-..."

:: 2. расширения
code --install-extension anthropic.claude-code
code --install-extension ddcode-gui.deepseek-chat-vscode
code --install-extension saoudrizwan.claude-dev

:: 3. проверка окружения
powershell -ExecutionPolicy Bypass -File scripts\check-env.ps1

:: 4. проверка модели и кэша
powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1

:: 5. конфиги
copy configs\codex-config.toml %USERPROFILE%\.codex\config.toml
copy configs\continue-config.yaml %USERPROFILE%\.continue\config.yaml
copy configs\aider.conf.yml %USERPROFILE%\.aider.conf.yml
copy configs\vscode-mcp.json .vscode\mcp.json
```

Разбор с картинками и разбором ошибок — в [quickstart.md](quickstart.md).
