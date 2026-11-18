# MiniMax в VS Code — рабочий план

Цель: гонять **MiniMax M3.1-Flash** прямо в VS Code и не переплачивать.
Официального расширения MiniMax для VS Code **нет** — есть community-расширения
для Copilot Chat и официальные open-source-агенты, которые работают в терминале.

Все пути используют **один и тот же ключ** и **одну и ту же квоту** —
доплачивать за каждый инструмент не нужно.

---

## Сначала: какой ключ у тебя есть

Это важнее всей настройки. Есть **два разных** ключа, и путаница между ними —
причина половины проблем.

| Ключ | Где взять | Что списывает | Что даёт |
|---|---|---|---|
| **M Plan Subscription Key** | platform.minimax.io/console/plan → Plan Details | сначала включённую квоту M Plan, потом пакеты кредитов | M3.1-Flash, M3, квота 5-час + неделя, OAuth-фичи |
| **Pay-as-you-go API key** | platform.minimax.io → API-ключи Open Platform | баланс аккаунта по факту | те же модели, но каждая операция — деньги |

**Подписка для получения API-ключа НЕ нужна.** Регистрация + «Create new secret key»
дают рабочий PAYG-ключ бесплатно; деньги нужны только на пополнение баланса
(`Billing → Balance`). Официальная документация прямо пишет: *«Pay-as-you-go
supports all modality models, including language, Video, Image, and Speech»*,
а прайс-лист PAYG содержит `MiniMax-M3.1-Flash` — `$0.15 / $0.60 / $0.015`
за M токенов (input / output / чтение из кэша).

> 📌 Subscription Key можно создать заранее, до оплаты: *«It can exist before paid
> resources are available, and becomes usable when you have an M Plan seat or
> Credits access»*. То есть создание ключа — бесплатно в обоих случаях.

**Ключи не взаимозаменяемы.** Subscription Key тратит квоту M Plan, стандартный
API Key — баланс. В расширениях Subscription Key называется «Token Plan API key».

| Что выбрать | Когда |
|---|---|
| **PAYG-ключ** | хочешь без подписки; трафик предсказуем и небольшой; нужен доступ из Codex/Cursor/сторонних сервисов |
| **Subscription Key** | нужна квота 5 ч + неделя и OAuth (OpenClaw, Hermes); перерасход идёт в кредиты, а не в минус-баланс |
| **Subscription Key + пакет кредитов** | база: сначала квота, потом кредиты — **тем же ключом**, без второго баланса |

> ⚠️ **M2.5 и M2.7 выведены из эксплуатации 18.11.2026.** В конфигах ниже указаны
> `MiniMax-M3.1-Flash` и `MiniMax-M3` — они актуальны. У M Plan/Token Plan запросы к
> M2.5/M2.7 с 19.10.2026 автоматически перемаршрутизированы на M3.1-Flash.

---

## Бюджет: как на самом деле считает MiniMax

### Подписка ≠ «N токенов в день»

Квота измеряется **не в токенах**, а как «вес» использования **относительно тарифа Go**
(Go 1×, Explore 3×, Build 7.5×). Абсолютных чисел MiniMax не публикует — в консоли
это просто полоска usage.

Что реально съедает квоту:
- модель и модальность (видео H3 — много, текст — меньше);
- **длина контекста** — главный пожиратель;
- сложность задачи: многошаговые агентные прогоны;
- **уровень reasoning** (чем глубже, тем дороже).

Два окна работают одновременно:

| | 5-часовое | Недельное |
|---|---|---|
| Кто попадает | текст, речь, картинки | все модели |
| Старт | с первого запроса | с первого запроса |
| Длина | 5 часов | 7 дней |
| Сброс | вся квота возвращается | так же |
| Перенос остатка | нет | нет |

Окна **привязаны к первому использованию**, а не к календарю: первый запрос в 10:00 →
5-часовое окно до 15:00, даже если лимит пробит в 12:00. Сброс 5-часового окна **не**
сбрасывает недельное.

Упёрся в лимит → четыре выхода: ждать сброса окна / купить кредиты / сменить тариф /
переключить инструмент на PAYG-ключ (тогда спишется с баланса).

Все инструменты (MiniMax Code, Codex, Claude Code, Cursor, Cline) жгут **одну и ту же**
квоту. Проверить из CLI: `mmx quota`.

### Тарифы

| | Go $22 | Explore $55 | Build $132 |
|---|---|---|---|
| Квота | 1× | 3× | 7.5× |
| Видео H3 | — | ✓ | ✓ |
| Приоритет в пиковые часы | — | — | ✓ |
| Годом | $220 ($18.33/мес) | $550 | $1320 |

Скидка 50% на первый месяц закончилась 14.10.2026 — это финальные цены.

### Пакеты кредитов (Credits)

Предоплаченный баланс **для Subscription Key**:

- размеры: $5 → 5 000, $25 → 25 000, $100 → 100 000 кредитов
  (цены пакетов MiniMax в доках не публикует — сверь в консоли);
- **1 000 кредитов = $1** — то есть это просто деньги под PAYG-ценами;
- списываются **по PAYG-прайсу ресурса**: сначала включённая квота подписки, потом
  пакеты — **начиная с того, у которого раньше истекает**;
- действуют **1 год** с покупки; сбросы окон их не трогают;
- покрывают текст, видео, картинки, речь, web search и мультимодальность;
- купить можно **и без подписки** — но тогда льгот M Plan (облачные проекты,
  scheduled tasks, публикация сайтов, снятие водяного знака) не будет.

> ⚠️ Пакеты кредитов и баланс PAYG-кошелька — **разные балансы**: пакет работает
> с Subscription Key, баланс — только со standard API Key.

### Цены PAYG

| Модель | Input | Output | Кэш (чтение) |
|---|---|---|---|
| **MiniMax-M3.1-Flash** | $0.15/M | $0.60/M | $0.015/M |
| MiniMax-M3 | $0.30/M | $1.20/M | $0.06/M |

- **Priority-тариф API = 1.5× к цене** — не используй.
- **Запросы с input > 512k токенов тарифицируются вдвое.** Вот почему во всех
  конфигах стоит `524288`, а не 1M.
- Кэш в 10 раз дешевле свежего ввода — включай `supportsPromptCache` всегда.

### Где M3.1-Flash дешевле, чем напрямую

Официальный API MiniMax — **не самый дешёвый путь**. Проверено 18.11.2026:

| Путь | Input | Output | Кэш | Комментарий |
|---|---|---|---|---|
| **MiniMax API напрямую** | $0.15/M | $0.60/M | $0.015/M | базовый прайс |
| **OpenRouter** (маршрут «Minimax») | **$0.075/M** | **$0.30/M** | **$0.0075/M** | **вдвое дешевле** |
| OpenRouter (StreamLake / Wafer) | $0.135/M | $0.54/M | $0.0135/M | −10% |
| OpenRouter (ещё 12 хостов) | $0.15/M | $0.60/M | $0.015/M | как напрямую |
| Cloudflare Workers AI | $0.15/M | $0.60/M | $0.015/M | + 10k нейронов/день бесплатно |
| Alibaba Model Studio (Китай) | ¥1/M | ¥4/M | ¥0.1/M | ≈$0.14/$0.56 + 1M токенов бесплатно на 90 дней |

Почему так: модель уже хостится **у 15 провайдеров**, и цена зависит от того, куда
роутер тебя отправит. Список и цены в консоли OpenRouter меняются — проверяй.

Наценки OpenRouter: **5.5% при пополнении кредитов** (минимум $0.80; крипта — 5%),
но **на сам инференс наценки нет**. BYOK: до $25 000/мес по листовой цене — без
сбора OpenRouter.

⚠️ Через OpenRouter твой код и промпты идут через сторонний роутер, и политика
данных зависит от провайдера, к которому он маршрутизирует. Для приватных
репозиториев взвесь это отдельно.

**Профиль `minimax-openrouter` уже в `configs/cline-provider.json`:**
- Base URL: `https://openrouter.ai/api/v1`
- Model ID: `minimax/minimax-m3.1-flash`
- заголовки: `HTTP-Referer: https://github.com/Fall1ar/vscode-minimax`, `X-Title: vscode-minimax`

### Второй дешёвый движок: DeepSeek V4.1 Flash 1017

Не замена M3.1-Flash, а **второй профиль** — в кодовой агентке он сильнее и
дешевле на выводе. Обновление от 17.10.2026: MoE 552B (16B активных), контекст
1 048 576, вывод до 384K, мультимодальность, tool calling, MIT, веса открыты.

**Живые цены на OpenRouter (51 провайдер, разброс в 7 раз):**

| Провайдер | Input | Output | Кэш |
|---|---|---|---|
| **Sail Research** (fp4) | $0.04/M | **$0.07/M** | $0.007/M |
| Particle AI (flex) | $0.04/M | $0.30/M | $0.015/M |
| DeepInfra (flex) | $0.078/M | $0.235/M | **$0.0024/M** |
| Wafer | $0.036/M | $0.50/M | $0.01/M |
| batch-вариант `:batch` | $0.036/M | $0.15/M | $0.003/M |

Фиксация конкретного провайдера — в теле запроса:
```json
{"provider": {"order": ["sail-research"], "allow_fallbacks": false}}
```

**Прямой API DeepSeek** (`https://api.deepseek.com`, модель `deepseek-flash`):
off-peak **$0.15 / $0.003 / $0.60**, в peak — вдвое дороже.
**Peak: 01:00–04:00 и 06:00–10:00 UTC Пн–Пт** (= 04:00–07:00 и 09:00–13:00 МСК).
Всё остальное, включая выходные, — off-peak. Кэш префикса **автоматический**,
без заголовков и флагов. С 04:00 UTC 18.11.2026 server-side search и web fetch
не тарифицируются. Есть и **Anthropic-совместимый endpoint**
`https://api.deepseek.com/anthropic` — это подключает DeepSeek к Claude Code.

**Кто сильнее (карточка моделей MiniMax):**

| Бенчмарк | M3.1-Flash | DeepSeek V4.1 Flash-1017 |
|---|---|---|
| Terminal-Bench 4.0 | 38.1 | **42.3** |
| DeepSWE v1.1 | 73.7 | **77.0** |
| NL2Repo-Bench | 61.2 | **68.2** |
| Automation-Bench v1.0.6 | **62.8** | 60.5 |
| HLE (без инструментов) | **43.4** | 42.6 |
| SWE Refactor Bench | **23.0** | — |

Вывод: **DeepSeek — код**, **MiniMax — агентная автоматизация**. Разводи их по задачам.

Профили `deepseek-openrouter` и `deepseek-direct` уже в `configs/cline-provider.json`.

### Управление OpenRouter

У OpenRouter есть Management API — значит расходом и ключами можно управлять
программно, а не глазами в браузере.

**Уровень 1 — inference-ключ** (`sk-or-v1-...`). Только чтение:
- `GET /api/v1/credits` — остаток кредитов и общий расход;
- `GET /api/v1/key` — расход по ключу (`usage_daily/weekly/monthly`),
  `limit_remaining`, `budgets`, `effective_budget`, `resets_at`;
- `GET /api/v1/models/{model}/endpoints` — живые цены по всем провайдерам;
- `GET /api/v1/generation?id=…` — детали конкретного запроса.

**Уровень 2 — Management-ключ** (Settings → Management API Keys). Управление:
- `GET|POST /api/v1/keys`, `GET|PATCH|DELETE /api/v1/keys/{hash}`;
- у каждого ключа задаются **лимит расхода в USD** и период сброса
  (`limit_reset`: daily / weekly / monthly, сброс в 00:00 UTC), срок жизни
  `expires_at`, флаг `include_byok_in_limit`.

Готовые скрипты:

| Скрипт | Что делает |
|---|---|
| `scripts/orcheck.ps1` | кредиты, расход по ключу, прогноз месяца по текущему темпу, таблица провайдеров и цен, 10 самых дешёвых моделей |
| `scripts/or-keys.sh` | `list` / `create <name> [limit] [reset]` / `enable` / `disable` / `delete` |

Практическая схема: три ключа с потолками —
`vscode-cline` $10/мес, `experiments` $2/мес, `nightly` $5/нед.
Агент, ушедший в цикл, упирается в потолок ключа, а не в кошелёк.

---

## Маршрут 1 — агент прямо в редакторе (основной)

**Cline** (или **Kilo Code**, если хочешь более свежий форк).

> ⚠️ **Roo Code архивирован в мае 2026** (последний релиз 3.54.0) — расширение
> работает, но багов в провайдерах не будет чинить никто. Cline жив, Kilo Code —
> его активный форк. Ставь Cline или Kilo.

**Настройки (Cline / Kilo Code, в UI расширения):**

| Поле | Значение |
|---|---|
| API Provider | `OpenAI Compatible` |
| Base URL | `https://api.minimax.io/v1` |
| API Key | Subscription Key (квота M Plan) **или** PAYG-ключ (баланс) — оба работают |
| Model ID | `MiniMax-M3.1-Flash` |
| Context Window Size | `524288` (512K — рекомендация MiniMax для повседневного кода) |
| Max Output Tokens | `65536` (подставь актуальное из документации модели) |
| Supports Images | `true` |
| Supports Prompt Cache | `true` ← **важно**, это экономит до 10× на длинных сессиях |

**Тот же провайдер одной командой (CLI Cline):**
```powershell
cline auth -p openai-compatible -k "ТВОЙ_КЛЮЧ" -m MiniMax-M3.1-Flash -b https://api.minimax.io/v1
```

**Готовые файлы:** `configs/cline-provider.json`, `configs/kilo-code-settings.json`
(формат импорта в Roo/Kilo — `"roo-cline.autoImportSettingsPath"` в `settings.json`).

**Почему 512K, а не 1M:** модель поддерживает 1M, но в доков MiniMax для Codex
прямо сказано — при 512K качество сопоставимо, а оценка расходов **~20% ниже**.
Платишь ты по окну, а не по факту.

---

## Маршрут 2 — чат в VS Code (Copilot Chat)

Три community-расширения, все с 1–3к установок, все живые (проверил сегодня):

| Расширение | Установок | Что умеет | Ссылка |
|---|---|---|---|
| **MiniMax (coding)** | 20 824 | самый популярный: MiniMax-модели в пикере Copilot Chat, живой каталог моделей, переключение региона | `ext install DenizhanDaklr.minimax-vscode` |
| **Minimax VScode Copilot** | 3 952 | самый богатый: utility-модели для Copilot (заголовки коммитов, суммаризации, кнопка ✨ в Source Control), **MiniMax Web Search MCP** в Agent Mode, роутинг Claude Code на MiniMax через локальный прокси, дашборд расхода с **cache-hit stats** | `ext install klarkxy.minimax-vscode-copilot` |
| **MiniMax Provider** | 225 | работает и с обычным **VS Code Chat** (не только Copilot), Anthropic- и OpenAI-совместимые API, per-region ключи, **prompt caching**, видимое мышление | `ext install devparanjay.minimax-provider` |
| **MiniMax Usage** | 113 | квота M Plan (5-часовая и недельная) прямо в статус-баре + график истории | `ext install Hukilow.minimax-usage` |

**Рекомендация:** `DenizhanDaklr.minimax-vscode` как основной (просто и надёжно) +
`Hukilow.minimax-usage` рядом (видишь квоту, не считаешь в уме) +
`klarkxy.minimax-vscode-copilot`, если захочешь MiniMax в utility-задачах Copilot.

**Настройки расширения** (`.vscode/settings.json`, ключи разные у разных расширений —
лишние VS Code просто игнорирует):
```json
{
  "minimax.apiBaseUrl": "https://api.minimax.io/v1",
  "minimax.visibleModels": ["MiniMax-M3.1-Flash", "MiniMax-M3"],
  "minimax.contextVariants": { "MiniMax-M3": { "tokens": 524288 } },
  "minimax.promptCaching": true,
  "minimax.showThinking": true
}
```

**Требования `klarkxy.minimax-vscode-copilot`:** VS Code **1.111.0+**, установленный
и залогиненный **GitHub Copilot Chat**, активная M Plan-подписка. На VS Code 1.128+
перед Agent Mode выполни команду `MiniMax: Set Copilot's Utility Models`.

---

## Маршрут 3 — терминал VS Code (главная рабочая лошадка)

Всё вышеперечисленное — обёртка над моделями. Настоящий агентный цикл
(1M контекста, MCP, хуки, фоновые задачи) живёт в CLI. Открывай
**интегрированный терминал VS Code** и работай там.

### 3a. MiniMax Code CLI — официальный, открытый (MIT)
[github.com/minimax-ai/minimax-code](https://github.com/minimax-ai/minimax-code) — TypeScript, MIT.
Плюс официальный ACP-интеграционный слой: CLI подключается к редакторам,
поддерживающим Agent Client Protocol (Zed и другие ACP-клиенты).

### 3b. Codex CLI — если привык к нему
```powershell
npx -y mmx-cli@latest agent setup     # выбрать Codex → сам пишет config.toml
```
Готовый конфиг: `configs/codex-config.toml`.

### 3c. Локальные модели через официальный OpenAI Agents API
[github.com/minimax-ai/cli](https://github.com/minimax-ai/cli) — Go, MIT:
*«The OpenAI Agents API, open source and self-hosted. Run Codex, Claude Code or
MiniMax Code on your own machines with your own models.»*
То есть агентный слой MiniMax можно запустить **на своей машине с локальным Qwen** —
это и есть тот «дешёвый слой» из нашей стратегии.

### 3d. Workflows и скиллы команды MiniMax
[github.com/minimax-ai/mcode-stack](https://github.com/minimax-ai/mcode-stack) — Python:
*«The workflows and skills the MiniMax Code team uses to build MiniMax Code.»*
Готовые пайплайны, которые можно тащить к себе.
Реестр плагинов: [minimax-ai/MiniMax-Code-Plugins](https://github.com/minimax-ai/MiniMax-Code-Plugins).

---

## Маршрут 4 — граф знаний по коду (Graphify)

Чтобы агент **не перечитывал файлы**, а спрашивал граф — это прямая экономия
токенов. Конфиг MCP: `configs/vscode-mcp.json` → `.vscode/mcp.json`.

```bash
uv tool install graphifyy
graphify install --platform codex
graphify .                                  # построить граф
graphify query "что связывает auth с базой?"
```

Graphify отдаёт агенту **путь из нескольких узлов с `file:line`** вместо
сотен килобайт исходников. Для программиста это самый дешёвый способ
поднять качество ответов по большому репозиторию.

---

## Что ещё можно подключить тем же ключом

| Инструмент | Как | Нюанс |
|---|---|---|
| **Continue** | `configs/continue-config.yaml` | OpenAI-модель с `apiBase`; ключ в `~/.continue/.env` |
| **Aider** | `configs/aider.conf.yml` | минималистичный, git-aware; отличные правки по diff |
| **OpenCode** | [anomalyco/opencode](https://github.com/anomalyco/opencode) | MCP, умеет локальные модели |
| **Goose** | [aaif-goose/goose](https://github.com/aaif-goose/goose) | локальный агент, MCP-first |
| **Qwen Code** | [QwenLM/qwen-code](https://github.com/QwenLM/qwen-code) | если хочешь локальный Qwen в терминале |
| **Claude Code** | официальный OAuth MiniMax | тот же ключ, та же квота |

---

## Порядок действий

```powershell
# 1. проверить, что есть в системе и живой ли ключ
powershell -ExecutionPolicy Bypass -File scripts/check-env.ps1

# 2. поставить расширения (Cline + MiniMax для Copilot + счётчик квоты)
code --install-extension saoudrizwan.claude-dev
code --install-extension DenizhanDaklr.minimax-vscode
code --install-extension Hukilow.minimax-usage

# 3. залить конфиги
copy configs\codex-config.toml $env:USERPROFILE\.codex\config.toml
copy configs\vscode-mcp.json .vscode\mcp.json

# 4. проверить, что модель отвечает
powershell -ExecutionPolicy Bypass -File scripts/verify-model.ps1
```

Полный разбор с картинками и разбором ошибок — в [quickstart.md](quickstart.md).

---

## Грабли, на которые уже наступили

| Симптом | Причина | Что делать |
|---|---|---|
| `401` | ключ от другого региона (`minimaxi.com` вместо `api.minimax.io`) или ключ не тот | base URL = `https://api.minimax.io/v1`; PAYG-ключ тоже валиден — проверь, что баланс не пуст |
| Модели нет в списке | расширение фильтрует по каталогу | `minimax.visibleModels: []` — показать все живые модели |
| `400` на запрос | `reasoning.effort = "none"` — модель всегда размышляет | уровни: low / medium / high / xhigh / max |
| Модель отвечает, но чат молчит | в Cline/Roo не выставлен Context Window Size и Prompt Cache | выставь 524288 и `supportsPromptCache: true` |
| Счёт в 10× выше ожидаемого | кэш промпта не работает | `supportsPromptCache: true` в Model Configuration; в Codex — `supports_reasoning_summaries = true` |
| Расход выше, чем в дашборде | считаются обе квоты — 5-часовая и недельная | в MiniMax Usage видно обе; они сбрасываются независимо |
| Roo Code не обновляется | репозиторий архивирован в мае 2026 | переходи на Cline или Kilo Code |
| Модель в списке, но API её не отдаёт | устаревшая модель (M2.5/M2.7 выведены из эксплуатации 18.11.2026) | бери `MiniMax-M3.1-Flash` или `MiniMax-M3`, проверь `scripts/verify-model.ps1` |
