# DeepSeek в VS Code — рабочий план

Цель: гонять **DeepSeek V4.1 Flash** в VS Code, в терминале и в агентах — и платить
за это меньше, чем за любую подписку фронтир-моделей.

Почему DeepSeek: это **кодовая** модель, а не «универсальная подписка».
Актуальная версия — `DeepSeek-V4.1-Flash-1017` (MoE 552B, 16B активных,
контекст 1 048 576, вывод до 384K, мультимодальность, tool calling, FIM, MIT, веса открыты).

| Бенчмарк | DeepSeek V4.1 Flash-1017 | MiniMax M3.1-Flash | Kimi K3 | GLM-5.3 | GPT-5.6 Sol | Opus 5 |
|---|---|---|---|---|---|---|
| Terminal-Bench 4.0 | **42.3** | 38.1 | 12.6 | 37.9 | 39.9 | **51.8** |
| DeepSWE v1.1 | **77.0** | 73.7 | 67.5 | 66.9 | 73.0 | 74.0 |
| NL2Repo-Bench | **68.2** | 61.2 | 58.0 | 58.0 | 56.8 | **75.3** |
| Automation-Bench v1.0.6 | 60.5 | **62.8** | 46.7 | 48.8 | 45.8 | 50.3 |
| HLE (без инструментов) | 42.6 | **43.4** | 43.5 | 42.3 | 49.5 | **55.6** |

---

## Главное: где самый дешёвый DeepSeek

У модели **51 провайдер** на OpenRouter с разбросом цен в 7 раз. Цены живые, поэтому
проверяются одной командой (ключ не нужен):

```bash
./scripts/or-price.sh
```

Цены провайдеров — живые, 21.11.2026 (`GET /api/v1/models/deepseek/deepseek-v4.1-flash-1017/endpoints`):

| Провайдер | Input | Output | Кэш |
|---|---|---|---|
| **Sail Research** | $0.040/M | **$0.100/M** | $0.0070/M |
| DeepInfra | $0.078/M | $0.235/M | **$0.0024/M** |
| Ambient | $0.045/M | $0.250/M | $0.0025/M |
| Particle AI | **$0.030/M** | $0.275/M | $0.0150/M |
| Pearl Research | $0.050/M | $0.300/M | $0.0030/M |
| StreamLake | $0.075/M | $0.300/M | $0.0015/M |
| **DeepSeek напрямую, off-peak** | $0.150/M | $0.600/M | $0.0030/M |
| DeepSeek напрямую, peak | $0.300/M | $1.200/M | $0.0060/M |

### ⚠️ Particle AI — крючок на дешёвый ввод, а вывод в 2.75 раза дороже

`Particle AI` выглядит как самый дешёвый ($0.030/M ввод — минимум на рынке), но вывод
у него **$0.275/M против $0.10/M у Sail Research**, и кэш **$0.015/M против $0.007/M**.
В агентном коде вывод (reasoning) доминирует, поэтому Particle проигрывает почти всегда:

| Кэш | Порог вывода, ниже которого Particle выгоден |
|---|---|
| 30% | 2 629 токенов/запрос |
| 50% | 571 токенов/запрос |
| 70% | всегда дороже |

**Замер (21.11.2026, один и тот же запрос, 200 output-токенов):**
| Маршрут | Провайдер | Стоимость |
|---|---|---|
| `@preset/deepseek-cheap` (был particle-ai) | Particle AI | $0.00011318 |
| `provider.order = ["sail-research"]` | Sail Research | **$0.00002212** — в 5.1 раза дешевле |
| `order` + `allow_fallbacks: false` | Sail Research | $0.00002040 |

### 🔴 Инцидент 21.11.2026: $2.99 за день на DeepSeek

Факт из дашборда OpenRouter: **DeepSeek V4.1 Flash 1017 — $2.99 за 21 ноября**,
~500 запросов (нормальный день по журналу — 30–33 запроса). Claude-модели в
статистике по $0.000065–$0.000195 — это тестовые запросы, не рабочая сессия.

Причина: пресет `deepseek-cheap` был переведён на `particle-ai` (версия 5, 20.11) —
потому что у particle-ai **минимальная цена ввода** ($0.030/M), и он первым
высвечивается в сортировке «по цене». Это ровно та ловушка, что описана выше.

Факт из `/api/v1/activity?date=2026-11-21` (данные появляются с лагом в сутки):

| Провайдер | Модель | Запросов | Ввод | Кэш | Вывод | Расход |
|---|---|---|---|---|---|---|
| **particle-ai/us** | deepseek-v4.1-flash-1017 | **520** | 90.5M | 88.2M (**97.4%**) | 387k (+180k reasoning) | **$2.9997** |
| sail-research/fp4/us | deepseek-v4.1-flash-1017 | 34 | 5.7k | 2.9k | 9.4k | $0.0011 |
| wafer/us | deepseek-v4.1-flash-1017 | 4 | 3.8k | 1.8k | 304 | $0.0002 |
| anthropic/* (мои тесты) | claude-opus-4.1, sonnet-4.5, opus-4.5/4.6/5.5 | 7 | 58 | 0 | 37 | $0.0030 |
| | | **565** | 90.5M | 88.2M (97.4%) | 397k | **$3.0038** |

**Реальный профиль:** 520 запросов/день, контекст **174k токенов** на запрос,
кэш **97.4%**, вывод 1090 токенов на запрос.

### 🐛 Почему particle-ai стоил $0.03/M за кэш, а списалось вдвое больше

У Particle AI **два эндпоинта с разными тарифами**:

| Эндпоинт | in | cache | out | Статус |
|---|---|---|---|---|
| дешёвый | $0.030/M | $0.015/M | $0.275/M | `status = -2` (выключен) |
| **дорогой** | **$0.060/M** | **$0.030/M** | **$0.550/M** | `status = 0`, uptime 100% |

21.11 работал **дорогой** — дешёвый был недоступен. Счёт: 88.2M кэша × $0.03 = $2.65,
свежий ввод 2.36M × $0.06 = $0.14, вывод 567k × $0.55 = $0.31 → **$3.10 ≈ факту $2.9997**.

То есть «дешёвый Particle AI» в списке OpenRouter — это **вдвое дороже** своей
рекламной цены, когда дешёвый эндпоинт лежит. И его кэш $0.03/M против $0.007/M у
Sail Research — **в 4.3 раза дороже**, а кэш здесь 97% всего объёма.

### Прогноз на его реальном профиле (520 запросов/день)

| Маршрут | $/день | $/мес |
|---|---|---|
| Particle AI (дорогой эндпоинт, было) | $3.00 | **$90** |
| Particle AI (дешёвый эндпоинт, если бы был доступен) | $1.55 | $46 |
| **Sail Research (сейчас)** | **$0.77** | **$23** |
| Sail + окно 128K (контекст режется до 128k) | $0.55 | **$16** |

Разрыв **3.9 раза** на одном и том же объёме. На маленьком тестовом запросе без
контекста разница выглядит как ×5.1 — но реальный выигрыш измеряется на его же
объёме: **$90 → $23 в месяц**.

**Пресет перевёрнут на `sail-research` — жёстким пином (версия 8):**
```json
{"model":"deepseek/deepseek-v4.1-flash-1017",
 "provider":{"order":["sail-research"],"allow_fallbacks":false}}
```
Жёсткий пин выбран намеренно: цена становится детерминированной, и фолбэк уже не
может тихо уехать на дорогого провайдера. Если Sail Research упадёт — запросы
получат ошибку (видно сразу), а не будут стоить в 2.75 раза дороже.

⚠️ **`max_price` через пресет НЕ сохраняется** — API пресета сбрасывает его в `{}`
(проверено 21.11.2026). Ограничить цену фолбэка через пресет нельзя, только
руками в каждом запросе. Поэтому внутри пресета остаётся только жёсткий пин.

Версии пресета: v5 = particle-ai (та самая) · v6 = мягкий пин sail-research ·
v7 = с max_price (сбросился) · **v8 = жёсткий пин sail-research, текущая**.

### 🛡 Правило: любая рекомендация провайдера проверяется одним запросом

Не «дешевле по таблице», а **живым запросом с твоим ключом** — потому что цена
в агентном коде определяется выводом и кэшем, а не вводом:
```cmd
powershell -ExecutionPolicy Bypass -File scripts\check-route.ps1
```
Скрипт покажет, кто ответил, сколько стоит, сравнит с эталоном и предупредит,
если провайдер не тот. Это надёжнее, чем доверие к любой модели — включая эту.

### Твой реальный профиль

Не 4000 ходов в месяц, а **15 000** (500 запросов/день) — в 3.75 раза больше, чем
закладывалось в расчёты. На DeepSeek это $16–64/мес. На той же нагрузке через
Anthropic это было бы **$600+ в месяц** — вот почему маршрут важен.

### ⚠️ Проверено на живых запросах: дефолт — НЕ самый дешёвый

Замеры сделаны твоим же ключом (18.11.2026), один и тот же запрос, 400 output-токенов:

| Режим | Кто ответил | Стоимость запроса |
|---|---|---|
| дефолт OpenRouter | Wafer | $0.0002018 |
| `:floor` | Wafer | $0.0002018 |
| `provider.sort = "price"` | Wafer | $0.0002018 |
| **пин `sail-research`** | Sail Research | **$0.0000284** — **в 7 раз дешевле** |

Причина: OpenRouter сортирует провайдеров **по цене ввода**, а в агентном коде
стоимость упирается в **вывод** (reasoning-токены). У Wafer ввод дешёвый
($0.036/M), но вывод $0.50/M против $0.10/M у Sail Research.

Вторая причина, ещё хуже: **кэш локален для провайдера**. Если провайдер меняется
между запросами, кэш промахивается и весь ввод оплачивается по полной цене.
В Cline это зафиксировано как баг (cline#10596: «inflates costs by 5–10x»).

> Значит: `:floor` — не «самый дешёвый», а «самый дешёвый по цене ввода».
> Для агентного кодинга это ловушка.

### Как зафиксировать самого дешёвого

| Способ | Что писать | Комментарий |
|---|---|---|
| **Пресет OpenRouter** | `model = "@preset/deepseek-cheap"` | **Универсально**: работает в Cline, Kilo, Codex, Claude Code, Aider — там, где клиент не умеет передавать `provider`. Создаётся один раз |
| **Мягкий пин** | `provider = { "order": ["sail-research"], "allow_fallbacks": true }` | Сначала Sail Research, при отказе — любой другой |
| **Жёсткий пин** | `provider = { "order": ["sail-research"], "allow_fallbacks": false }` | Гарантированно один провайдер, без фолбэка |
| ~~Дефолт / `:floor`~~ | ~~`model = deepseek/deepseek-v4.1-flash-1017`~~ | **Не использовать** — уводит на Wafer |

**Создание пресета** (нужен management-ключ, inference-ключ не подойдёт):

```bash
curl https://openrouter.ai/api/v1/presets/deepseek-cheap/chat/completions \
  -H "Authorization: Bearer $OPENROUTER_MANAGEMENT_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "deepseek/deepseek-v4.1-flash-1017",
    "provider": {"order": ["sail-research"], "allow_fallbacks": true}
  }'
```

Или руками: **https://openrouter.ai/settings/presets/new** → slug `deepseek-cheap`,
model `deepseek/deepseek-v4.1-flash-1017`, provider order `sail-research`.

Проверить: `GET https://openrouter.ai/api/v1/presets/deepseek-cheap` (инference-ключ годится).

> ✅ **Пресет `deepseek-cheap` уже создан** (18.11.2026, версия 1):
> `model = deepseek/deepseek-v4.1-flash-1017`,
> `provider = { order: ["sail-research"], allow_fallbacks: true }`.
> Проверено запросом: отвечает **Sail Research**, $0.0000284 за запрос
> против $0.0002018 у дефолта — **в 7 раз дешевле**.

⚠️ **Batch-модели имеют отдельный id** (`model:batch`) и работают асинхронно — для
интерактивного кодинга они не подходят, и в `:floor` они не попадают.

⚠️ Через OpenRouter код и промпты идут через сторонний роутер; политика данных
зависит от конкретного хоста. Для приватных репозиториев — прямой API DeepSeek.

---

## Ключ

**https://openrouter.ai/keys** → создай ключ. Подписка не нужна: пополняешь баланс,
платишь по факту. **Обязательно поставь лимит** (например $10/мес) — тогда даже
зацикленный агент не унесёт больше.

```cmd
setx OPENROUTER_API_KEY "sk-or-v1-..."
```

⚠️ **Баланс аккаунта должен быть > 0.** Минимум пополнения — **$5 за транзакцию**
(ToS OpenRouter), плюс 5.5% комиссии за оплату картой. При нулевом балансе
запросы начинают отклоняться с `402`, и даже бесплатные модели перестают работать.
Автопополнение (Auto Recharge) включается в разделе Credits.

Запасной путь — прямой API DeepSeek (**platform.deepseek.com/api_keys**):
```cmd
setx DEEPSEEK_API_KEY "sk-..."
```

---

## Маршрут 1 — Cline / Kilo Code (основной агент в редакторе)

В Cline есть **встроенный провайдер OpenRouter** — выбирай его, а не «OpenAI
Compatible» с ручным base URL. Так появляется селектор Reasoning Effort.

**Через UI (Cline → ⚙️ → Providers → OpenRouter):**

| Поле | Значение |
|---|---|
| OpenRouter API Key | твой ключ (`vscode-cline`) |
| Model | `@preset/deepseek-cheap` |
| Reasoning Effort | `medium` |
| Context Window | `262144` |

> Model `@preset/deepseek-cheap` есть в каталоге OpenRouter (`/api/v1/models`
> отдаёт его последним элементом), поэтому он выбирается прямо в пикере.

**Через JSON-профиль** (`configs/cline-provider.json`, `configs/kilo-code-settings.json`):

| Поле | Значение |
|---|---|
| apiProvider | `openai` |
| openAiBaseUrl | `https://openrouter.ai/api/v1` |
| openAiModelId | `@preset/deepseek-cheap` |
| contextWindow | `262144` |
| maxTokens | `32768` |
| supportsPromptCache | `true` |

Импорт в Roo/Kilo — `"roo-cline.autoImportSettingsPath"` в `settings.json`.

### ⚠️ Три настройки, которые экономят деньги

1. **Модель — только пресет.** Cline и Kilo **не передают** `provider` в запрос,
   поэтому дефолтная маршрутизация уводит на Wafer (ввод $0.036/M, вывод
   $0.50/M) — в 5 раз дороже Sail Research. Через пресет провайдер зафиксирован.
   У OpenCode `provider.order` передаётся напрямую — там пин ставится сам.
2. **Reasoning Effort = medium.** DeepSeek на `max` пишет ~12.5k reasoning-токенов
   на запрос, на `medium` — в разы меньше. `none` ещё дешевле, но на сложных
   задачах качество падает.
3. **Context Window = 262144, не 524288.** Свежий ввод стоит $0.04/M против
   $0.007/M за кэш, поэтому раздутый контекст напрямую бьёт по кошельку.
4. **Supports Images = false.** Иначе клиент просит у модели output-картинку, а
   DeepSeek V4.1 Flash не умеет отдавать изображения **ни у одного провайдера** —
   OpenRouter отвечает `No endpoints found ... Filter by Image Support removed
   sail-research/...` и запрос падает целиком. Входные картинки (скриншот) работают,
   но только через провайдеров с image-input (DeepInfra, не Sail) — дороже.

```cmd
code --install-extension saoudrizwan.claude-dev
```

---

## Маршрут 2 — OpenCode (агент в терминале)

У OpenCode **нативный провайдер OpenRouter**, и — в отличие от Cline — он умеет
передавать `provider` прямо в запросе. Поэтому здесь можно поставить **жёсткий
пин провайдера** без пресета:

```jsonc
// opencode.json — в корне проекта или %USERPROFILE%/.config/opencode/opencode.json
{
  "$schema": "https://opencode.ai/config.json",
  "model": "openrouter/deepseek-flash-sail",
  "provider": {
    "openrouter": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "OpenRouter",
      "options": {
        "baseURL": "https://openrouter.ai/api/v1",
        "apiKey": "{env:OPENROUTER_API_KEY}"
      },
      "models": {
        "deepseek-flash-sail": {
          "name": "DeepSeek V4.1 Flash — Sail Research",
          "options": { "provider": { "order": ["sail-research"], "allow_fallbacks": false } },
          "limit": { "context": 262144, "output": 32768 }
        }
      }
    }
  }
}
```

Готовые файлы: `configs/opencode.json` (новая схема `providers`/`package`) и
`configs/opencode-v1.json` (старая `provider`/`npm`). Использовать **один** из них.

Ключ — переменная `OPENROUTER_API_KEY`, в TUI: `/connect` → OpenRouter.

### Маршрутизация в OpenCode: список дешёвых, а не один жёсткий пин

```jsonc
"provider": {
  "order": ["sail-research", "deepinfra", "ambient"],  // все три дешёвые ПО ВЫВОДУ
  "allow_fallbacks": true,                              // не роняем запрос, если первый не подошёл
  "max_price": { "output": 0.25 }                       // отсекаем дорогих фолбэков
}
```

| Провайдер | Вывод за 1M | Роль |
|---|---|---|
| Sail Research | $0.10 | основной |
| DeepInfra | $0.235 | фолбэк |
| Ambient | $0.25 | фолбэк |
| ~~particle-ai~~ | $0.275 | отсечён max_price |
| ~~wafer~~ | $0.50 | отсечён max_price |

Проверено живыми запросами: текст → Sail Research ($0.0000052), запрос с
картинкой → автоматический фолбэк на DeepInfra ($0.000036), ошибок нет.

> ⚠️ **Жёсткий пин (`allow_fallbacks: false`) — хрупкий.** 21.11.2026 он дал
> `No endpoints found`: клиент запросил output-картинку → sail-research отсечён
> по Image Support → с отключённым фолбэком не осталось ни одного провайдера.
> Мягкий пин + `max_price` даёт и устойчивость, и защиту от дорогих маршрутов.
## Маршрут 3 — Codex CLI

`configs/codex-config.toml` → `%USERPROFILE%\.codex\config.toml`:

```toml
model = "deepseek/deepseek-v4.1-flash-1017"
model_provider = "openrouter"
model_context_window = 524288
preferred_auth_method = "apikey"
requires_openai_auth = false

[model_providers.openrouter]
name = "OpenRouter"
base_url = "https://openrouter.ai/api/v1"
env_key = "OPENROUTER_API_KEY"
wire_api = "chat"
```

Ключа в файле нет — он читается из `OPENROUTER_API_KEY`.
`wire_api = "chat"`: у DeepSeek есть и Responses API, но с ним Codex спотыкается
о несовпадение полей; Chat Completions надёжнее.

---

## Маршрут 4 — Continue и Aider

| Инструмент | Что сделать |
|---|---|
| **Continue** | `configs/continue-config.yaml` → `%USERPROFILE%\.continue\config.yaml`; ключ в `%USERPROFILE%\.continue\.env` как `OPENROUTER_API_KEY=...` |
| **Aider** | `configs/aider.conf.yml` → `%USERPROFILE%\.aider.conf.yml`; ключ через `setx OPENROUTER_API_KEY "..."` |

---

## Маршрут 5 — расширения VS Code

| Расширение | Что даёт |
|---|---|
| `anthropic.claude-code` | официальный Claude Code в VS Code; на DeepSeek — через переменные выше |
| `ddcode-gui.deepseek-chat-vscode` | три движка в одном чате (Claude Agent SDK + Codex SDK + **DeepSeek Harness**), MCP, встроенный терминал, sandbox |
| `maskzh.claude-code-integration` | быстрый запуск Claude Code с пресетом DeepSeek прямо из заголовка редактора |
| `saoudrizwan.claude-dev` | Cline — агент с правками в diff |

---

## Маршрут 6 — Claude Code (запасной вариант)

> Основные агенты теперь — **Cline / Kilo Code** (в редакторе) и **OpenCode**
> (в терминале). Этот маршрут оставлен, если захочешь вернуться.

DeepSeek отдаёт **Anthropic-совместимый API**, поэтому официальный Claude Code и его
VS Code-расширение работают на DeepSeek нативно. OpenRouter тоже даёт
Anthropic-эндпоинт (`https://openrouter.ai/api/v1/messages`).

Готовый файл с обоими вариантами: `configs/claude-code.env`.

⚠️ Здесь `ANTHROPIC_MODEL` обязателен: без него Claude Code шлёт свой дефолт
`claude-opus-4-1-20250805`, который OpenRouter мапит на настоящий Anthropic Opus 4.1
на Bedrock — проверено, $0.00237 даже за 50 токенов вывода.

**Вариант A — через OpenRouter (дешевле):**
```cmd
setx ANTHROPIC_BASE_URL "https://openrouter.ai/api"
setx ANTHROPIC_AUTH_TOKEN "sk-or-v1-..."
setx ANTHROPIC_MODEL "@preset/deepseek-cheap"
setx ANTHROPIC_DEFAULT_OPUS_MODEL "@preset/deepseek-cheap"
setx ANTHROPIC_DEFAULT_SONNET_MODEL "@preset/deepseek-cheap"
setx ANTHROPIC_DEFAULT_HAIKU_MODEL "@preset/deepseek-cheap"
setx CLAUDE_CODE_SUBAGENT_MODEL "@preset/deepseek-cheap"
setx CLAUDE_CODE_EFFORT_LEVEL "max"
setx CLAUDE_CODE_AUTO_COMPACT_WINDOW "786432"
```

> ⚠️ **Не убирай `ANTHROPIC_MODEL`.** Без него Claude Code шлёт свой дефолт
> `claude-opus-4-1-20250805`, а OpenRouter мапит это имя на **настоящий
> Anthropic Opus 4.1** по list-цене. Проверено живым запросом:
> `claude-opus-4-1-20250805` → `anthropic/claude-opus-4.1` (Amazon Bedrock).
>
> Цены Anthropic-моделей на OpenRouter **в 2–3 раза выше**, чем у Anthropic
> напрямую (у Bedrock-хоста Opus 4.1 остался на старой цене):
>
> | Модель | in | out | cache | ход 100k ctx (95% кэша, 2k вывода) |
> |---|---|---|---|---|
> | Opus 4.1 (Bedrock) | $15 | $75 | $1.5 | **$0.368** — ×367 к DeepSeek |
> | Opus 4.5 (AWS) | $5 | $25 | $0.5 | $0.123 — ×122 |
> | Opus 5.5 (Bedrock) | $4 | $20 | $0.2 | $0.079 — ×79 |
> | Sonnet 5.5 (Bedrock) | $2 | $10 | $0.1 | $0.040 — ×40 |
> | Sonnet 4.5 (Bedrock) | $3 | $15 | $0.3 | $0.074 — ×73 |
> | **DeepSeek @ Sail Research** | $0.04 | $0.10 | $0.007 | **$0.0012** |
>
> При 400 ходах в день: Opus 4.1 → **$147/день**, Sonnet 5.5 → $16/день,
> DeepSeek → **$0.40/день**. Факт: 21.11.2026 один день работы стоил $2.99
> вместо $0.12 нормы — то есть вся сессия ушла в Anthropic-модель.
> Проверка одной командой: `powershell -ExecutionPolicy Bypass -File scripts\check-claude-model.ps1`

**Вариант B — прямой API DeepSeek (off-peak вдвое дешевле пика, Web Search бесплатен):**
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
- `CLAUDE_CODE_AUTO_COMPACT_WINDOW=786432` — автосжатие на 768K, чтобы не упереться в лимит.
- `ANTHROPIC_MODEL` и все `ANTHROPIC_DEFAULT_*_MODEL` задаём **явно и одинаково** —
  иначе клиент возьмёт свою модель по умолчанию.
- В варианте A (OpenRouter) имя `claude-opus*` мапится на **настоящий Anthropic
  Opus по цене Anthropic-хоста на OpenRouter** (Opus 4.1 на Bedrock — $15/$75 за 1M,
  Opus 4.5 — $5/$25). Это и есть причина неожиданных списаний: 21.11.2026 один
  день работы обошёлся в **$2.99** вместо $0.12. Ловится скриптом
  `scripts/check-claude-model.ps1`.
- В варианте B эндпоинт мапит имена Claude: `claude-opus*` → `deepseek-v4-pro`,
  `claude-sonnet*`/`claude-haiku*` → `deepseek-flash`. Тоже задавай `ANTHROPIC_MODEL`
  явно — иначе всё уедет в pro (вдвое дороже).
- В варианте B модель с `[1m]` даёт полный контекст 1M; субагенты — без суффикса.

```cmd
npm install -g @anthropic-ai/claude-code
code --install-extension anthropic.claude-code
```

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

### Прямой API DeepSeek (если решишь не идти через OpenRouter)

| | Ввод (кэш-промах) | Ввод (кэш-хит) | Вывод |
|---|---|---|---|
| **off-peak** | $0.15 | **$0.003** | $0.60 |
| **peak** | $0.30 | $0.006 | $1.20 |

**Peak-окно: 01:00–04:00 и 06:00–10:00 UTC, Пн–Пт** (= 04:00–07:00 и 09:00–13:00 МСК).
Всё остальное, включая выходные, — off-peak. Off-peak ровно вдвое дешевле, так что
**кодить вечером и в выходные выгодно**.

Кэш префикса **автоматический**: повторил системный промпт — платишь $0.003 вместо
$0.15. Никаких заголовков и флагов. В `usage` приходят `prompt_cache_hit_tokens`
(DeepSeek) или `usage.prompt_tokens_details.cached_tokens` (OpenRouter).

Ориентир для месяца (100 сессий × 40 ходов × ~100k контекста, 95% кэша, 3M вывода):
OpenRouter $3.2–3.7, прямой DeepSeek off-peak $5.9, peak $11.9, M Plan Go $22.

**Реальный профиль (факт 21.11.2026):** 500 запросов/день ≈ **15 000 ходов/мес**,
~100k контекста, ~12.5k вывода на запрос (reasoning), кэш ~30%. На пресете
`sail-research` это **$64/мес** при кэше 30% и **$32/мес** при кэше 95%.
На `particle-ai` было **$90/мес**. Кэш — главный рычаг: каждый процент кэша
экономит больше, чем любой другой переключатель.

> На Anthropic эта же нагрузка стоила бы **$600+ в месяц** — маршрут важнее модели.

### Скрипты управления OpenRouter

| Скрипт | Что делает |
|---|---|
| `scripts/or-price.sh` | кто самый дешёвый прямо сейчас + $/мес + как зафиксировать (ключ не нужен) |
| `scripts/orcheck.ps1` | кредиты, расход по ключу, прогноз месяца, цены провайдеров |
| `scripts/or-keys.sh` | `list` / `create <name> [limit] [reset]` / `enable` / `disable` / `delete` |
| `scripts/check-route.ps1` | **кто отвечает прямо сейчас и сколько стоит** — сверка с эталоном, прогноз месяца, баланс и лимиты |

> ⚠️ **Все `.ps1` в этом репозитории сохранены с UTF-8 BOM — не убирай его.**
> Windows PowerShell 5.1 (`powershell.exe`, а не `pwsh`) читает `.ps1` без BOM как
> ANSI/Windows-1252. Кириллица превращается в мусор, и парсер падает с
> `Unexpected token` / `The string is missing the terminator` — на голых символах
> ничего не понятно. С BOM всё читается правильно. Если правишь скрипт в редакторе
> — сохраняй как **UTF-8 with BOM**.
>
> Вторая ловушка PowerShell: **`$5` и `$0.040` — это переменные**, а не доллары.
> В строках пиши `` `$5 `` (с обратным айчю) или `$` через форматирование.

Практическая схема: три ключа с потолками — `vscode-cline` $10/мес,
`experiments` $2/мес, `nightly` $5/нед. Агент, ушедший в цикл, упирается в потолок
ключа, а не в кошелёк.

---

## Ключи и лимиты (состояние на 18.11.2026)

Все ключи — в зашифрованном хранилище, здесь только назначения:

| Ключ | Назначение | Лимит | Сброс |
|---|---|---|---|
| `vscode-cline` | Cline, Codex, Claude Code — основная работа | $10/мес | 1-го числа |
| `nightly` | ночные батчи и фоновые задачи | $5/нед | понедельник |
| `experiments` | эксперименты, проверка гипотез | $2/мес | 1-го числа |
| `DeepSeek` (старый) | резерв | $10/мес | 1-го числа |
| `fcc` (старый, был $1000 без сброса) | не используется, лимит опущен | $10/мес | 1-го числа |

Проверено: все три новых ключа через `@preset/deepseek-cheap` отвечают **Sail Research**.

**Что можно только в браузере** (через API не доступно):
- **пополнить баланс** — минимум $5 за транзакцию (ToS), +5.5% за карту;
  https://openrouter.ai/settings/credits
- **Auto Recharge** (автопополнение при балансе ниже порога);
- **аккаунтные умолчания** (default model, provider sort) — API отдаёт 404;
- **перевыпуск management-ключа** — он лежит в transcript этой переписки.

Проверить состояние: `bash scripts/or-keys.sh list`.

---

## Если всё-таки понадобится Anthropic

Цены Anthropic (21.11.2026), за 1M токенов:

| Модель | Input | Output | Cache read | Cache write |
|---|---|---|---|---|
| Claude Fable 5.2 (топ) | $8 | $40 | $0.20 | — |
| Claude Opus 5.5 | $4 | $20 | $0.20 | $5 |
| Claude Sonnet 5.5 | $2 | $10 | $0.10 | $2.50 |
| Claude Haiku 5.5 (≤100K) | $0.10 | $0.50 | $0.01 | $0.125 |
| *Batch API* | *−50%* | *−50%* | | |

Подписки: **Pro $20** ($17 при annual) · **Max $100** (5× Pro + $100 API-кредитов) ·
**Ultra $200** (10× Pro в неделю, без 5-часового окна, + $200 кредитов).
Claude Code включён во все платные, **делит квоту с обычным чатом**.
Если в окружении задан `ANTHROPIC_API_KEY`/`ANTHROPIC_AUTH_TOKEN` — Claude Code
списывает **по API-цене**, а не по плану.

**Твой профиль (400M входа/мес, 95% кэша, 3M вывода) в деньгах:**

| Маршрут | $/мес | Terminal-Bench |
|---|---|---|
| **DeepSeek V4.1 Flash @ Sail Research** | **$3.67** | 42.3 |
| Claude Haiku 5.5 (через OpenRouter) | $7.30 | — |
| Claude Sonnet 5.5 | $108 | ~40 |
| Claude Opus 5.5 | $216 | 51.8 |
| Claude Fable 5.2 | $356 | — |

На OpenRouter модели Anthropic идут **по list-цене** (Opus $4/$20, Sonnet $2/$10,
Haiku $0.10/$0.50) — скидок нет, но один ключ на всё.

**Вывод:** подписку Anthropic на текущем объёме покупать невыгодно — Sonnet 5.5
стоит 30× дороже DeepSeek при близком коде-бенчмарке, а Max $100 — это 27× к
DeepSeek. Разумная схема: **основная работа на DeepSeek, а Opus докупать
точечно** — 5–10 сложных задач в месяц по $0.5–2 = **$10–20**, Batch API −50%
для не-интерактивных задач.

⚠️ Если поставишь `ANTHROPIC_BASE_URL`/`ANTHROPIC_AUTH_TOKEN` (у нас уже стоит
OpenRouter + DeepSeek) — Claude Code продолжит идти через OpenRouter, и подписка
Anthropic будет использоваться только в веб-интерфейсе. Чтобы переключиться на
подписку — сними эти переменные.

---

## Грабли

| Симптом | Причина | Что делать |
|---|---|---|
| `401` | ключ не тот или base URL с `/v1` для Anthropic-эндпоинта | для Claude Code: `https://openrouter.ai/api` (без `/v1`); для OpenAI-совместимых: `https://openrouter.ai/api/v1` |
| Модель не в каталоге | опечатка в id | `deepseek/deepseek-v4.1-flash-1017` |
| Ответ приходит «пакетом» | попал в batch-эндпоинт | batch имеет отдельный id `model:batch`, в обычном пуле его нет |
| Всё валится в `deepseek-v4-pro` | Anthropic-эндпоинт мапит `claude-opus*` | задай `ANTHROPIC_MODEL` явно |
| **Счёт в разы выше ожидаемого, а модель в логах — Opus** | **на OpenRouter `claude-opus*` → настоящий Anthropic Opus по list-цене** | задай `ANTHROPIC_MODEL=@preset/deepseek-cheap` (+ все `ANTHROPIC_DEFAULT_*_MODEL`); проверь `scripts\check-claude-model.ps1` |
| Счёт выше ожидаемого | работаешь в peak-окне | сдвинь тяжёлые сессии на вечер/выходные — вдвое дешевле |
| Кэш = 0% | префикс не повторяется | проверь `cached_tokens` в выводе `verify-model.ps1` |
| Контекст обрезается на 128K | не та модель | `deepseek-flash[1m]` для полного 1M |
| `400` на `reasoning_effort` | неверное значение | допустимы `none`, `low`, `high`, `max` |
| `No endpoints found ... Filter by Image Support removed sail-research` | клиент просит output-модальность `image`, а модель её не умеет | `Supports Images = false` в клиенте; в OpenCode — `capabilities.output = ["text"]` |
| `No endpoints found ... Filter by Fallback removed ...` | `allow_fallbacks: false` + несовместимый провайдер → не осталось ни одного | мягкий пин: `allow_fallbacks: true` + `max_price` по выводу |
| `ParserError` в `.ps1`, кракозябры вместо кириллицы | нет UTF-8 BOM → Windows PowerShell 5.1 читает файл как ANSI | все `.ps1` в репо с BOM; сохраняй правки как **UTF-8 with BOM** |
| В выводе скрипта пропало `$5` / `$0.04` | в PowerShell `$5` — это переменная | экранируй: `` `$5 `` |
| В Cline пустые ответы | не выставлен Context Window Size | 524288 и `supportsPromptCache: true` |
| OpenRouter отвечает долго | попал в flex-эндпоинт | убери `:floor` или зафиксируй провайдера через `provider.order` |

---

## Чеклист

```cmd
:: 1. ключ OpenRouter (с лимитом!)
setx OPENROUTER_API_KEY "sk-or-v1-..."

:: 2. расширения
code --install-extension anthropic.claude-code
code --install-extension ddcode-gui.deepseek-chat-vscode
code --install-extension saoudrizwan.claude-dev

:: 3. проверить, кто самый дешёвый прямо сейчас
bash scripts/or-price.sh

:: 4. проверка окружения
powershell -ExecutionPolicy Bypass -File scripts\check-env.ps1

:: 5. проверка модели, кэша и цены
powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1

:: 6. конфиги
copy configs\codex-config.toml %USERPROFILE%\.codex\config.toml
copy configs\continue-config.yaml %USERPROFILE%\.continue\config.yaml
copy configs\aider.conf.yml %USERPROFILE%\.aider.conf.yml
copy configs\vscode-mcp.json .vscode\mcp.json
```

Разбор с картинками и разбором ошибок — в [quickstart.md](quickstart.md).
