# Быстрый старт: MiniMax в VS Code за 15 минут

Порядок действий. Каждый шаг проверяемый — если прошёл, идём дальше.

---

## Шаг 1. Ключ (2 минуты)

**Подписка для получения API-ключа не нужна.** Два рабочих варианта:

**Вариант A — PAYG (без подписки).**
Открой **platform.minimax.io → API-ключи Open Platform → Create new secret key**.
Ключ создаётся бесплатно, сразу после регистрации. Дальше пополняешь баланс
(`Billing → Balance`) — и платишь по факту: $0.15/M input, $0.60/M output,
$0.015/M за чтение из кэша.

**Вариант B — M Plan (если нужна квота и OAuth).**
**platform.minimax.io/console/plan → Plan Details** → **M Plan Subscription Key**.
Он тратит включённую квоту (5-часовая + недельная), потом пакеты кредитов.
Тот же ключ работает и для пакетов кредитов, купленных **без** подписки.

> Ключи не взаимозаменяемы: Subscription Key = квота M Plan, обычный API Key = баланс.
> Создание ключа бесплатно в обоих случаях — платить нужно только за токены.

Положи ключ в окружение (cmd, чтобы работал и в VS Code, и в терминале):
```cmd
setx MINIMAX_API_KEY "твой_ключ"
```
> `setx` действует до перезапуска терминала и VS Code.

---

## Шаг 2. Расширения (3 минуты)

```cmd
code --install-extension saoudrizwan.claude-dev
code --install-extension DenizhanDaklr.minimax-vscode
code --install-extension Hukilow.minimax-usage
```

- `saoudrizwan.claude-dev` — **Cline**: агент в редакторе, главный рабочий инструмент.
- `DenizhanDaklr.minimax-vscode` — **MiniMax (coding)**: модели MiniMax в пикере Copilot Chat.
- `Hukilow.minimax-usage` — **MiniMax Usage**: квота 5-часовая и недельная в статус-баре.

По желанию: `code --install-extension klarkxy.minimax-vscode-copilot` — расширенный
вариант (utility-модели для Copilot, Web Search MCP, роутинг Claude Code, cache-hit stats).

---

## Шаг 3. Проверка (1 минута)

```powershell
powershell -ExecutionPolicy Bypass -File scripts\check-env.ps1
```
Отчёт покажет, что установлено, найден ли ключ и отвечает ли модель.

---

## Шаг 4. Cline → MiniMax (3 минуты)

Открой Cline в панели слева → ⚙ Settings:

| Поле | Значение |
|---|---|
| API Provider | `OpenAI Compatible` |
| Base URL | `https://api.minimax.io/v1` |
| API Key | Subscription Key (квота) или PAYG-ключ (баланс) |
| Model ID | `MiniMax-M3.1-Flash` |
| Context Window Size | `524288` |
| Max Output Tokens | `65536` |
| Supports Images | `true` |
| Supports Prompt Cache | `true` |

Или одной командой:
```powershell
cline auth -p openai-compatible -k "твой_ключ" -m MiniMax-M3.1-Flash -b https://api.minimax.io/v1
```

Затем задай **маленькую** задачу («покажи структуру проекта») и убедись, что ответ
пришёл. Только после этого — длинные агентные задачи.

---

## Шаг 5. Проверка модели и кэша (1 минута)

```powershell
powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1
```
Покажет ответ модели, время и **процент попаданий в кэш**. Если кэш ниже ~30% —
значит в настройках расширения не включён `supportsPromptCache`, и длинные сессии
будут стоить в ~10 раз дороже.

---

## Шаг 6. Codex CLI (5 минут, опционально)

Для настоящих агентных циклов (1M контекста, MCP, хуки) — в интегрированном
терминале VS Code:

```powershell
npx -y mmx-cli@latest agent setup
```
Выбери `Codex` — визард сам создаст `%USERPROFILE%\.codex\config.toml`.
Закрой VS Code перед запуском визарда (иначе он перезапишет файл), и перезапусти
VS Code после.

Готовый конфиг, если хочешь руками: `configs/codex-config.toml` → `%USERPROFILE%\.codex\config.toml`.

---

## Шаг 7. Graphify — чтобы агент не перечитывал файлы (5 минут)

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

## Шаг 8. Continue и Aider (по желанию)

| Инструмент | Что сделать |
|---|---|
| **Continue** | `configs/continue-config.yaml` → `%USERPROFILE%\.continue\config.yaml`; ключ в `%USERPROFILE%\.continue\.env` как `MINIMAX_API_KEY=...` |
| **Aider** | `configs/aider.conf.yml` → `%USERPROFILE%\.aider.conf.yml`; ключ через `setx OPENAI_API_KEY "..."` |

---

## Что должно получиться

- **Cline** отвечает агентными правками по твоему репозиторию, в окне diff.
- **Copilot Chat** показывает модели MiniMax в пикере.
- **Статус-бар** показывает, сколько 5-часовой и недельной квоты осталось.
- **Все инструменты** тратят один и тот же ключ и одну и ту же квоту — платишь один раз.

---

## Если что-то пошло не так

| Симптом | Что делать |
|---|---|
| `401` в Cline | Неверный base URL (должен быть `https://api.minimax.io/v1`, не `minimaxi.com`) или пустой баланс при PAYG | проверь ключ через `verify-model.ps1` |
| Модели нет в пикере | `minimax.visibleModels: []` в settings.json → покажет все живые модели из каталога |
| Модель в каталоге, но не отвечает | Устаревшая модель: M2.5/M2.7 выведены из эксплуатации 18.11.2026 | бери `MiniMax-M3.1-Flash` или `MiniMax-M3`, проверь `verify-model.ps1` |
| `400` в Codex | В конфиге стоит `reasoning.effort = "none"` — так нельзя, модель всегда размышляет. Допустимо: low/medium/high/xhigh/max |
| Счёт выше ожидаемого | Не включён prompt cache. В Cline/Roo: `supportsPromptCache: true` + `Context Window Size: 524288` |
| Roo Code давно не обновляется | Так и есть — репозиторий архивирован в мае 2026. Переходи на Cline или Kilo Code |
| Агент «не помнит» репозиторий | Построй граф: `/graphify .` — и перезапусти сессию |
