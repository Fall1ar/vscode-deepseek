#!/usr/bin/env pwsh
# Ловушка на дорогую ошибку: проверяет, во что реально разворачивается модель
# Claude Code на Anthropic-совместимом эндпоинте.
#
#   powershell -ExecutionPolicy Bypass -File scripts\check-claude-model.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\check-claude-model.ps1 -Base "https://openrouter.ai/api"
#
# Почему это важно: если ANTHROPIC_MODEL не задан, Claude Code шлёт дефолт
# claude-opus-4-1-20250805. OpenRouter мапит его на НАСТОЯЩИЙ Anthropic Opus
# по list-цене ($4–$5 ввод / $20–$25 вывод за 1M) — это в 30–300 раз дороже
# DeepSeek и в день съедает десятки долларов вместо копеек.
#
# Ключ: ANTHROPIC_AUTH_TOKEN (или ANTHROPIC_API_KEY).

param(
    [string]$Base  = $env:ANTHROPIC_BASE_URL,
    [string]$Token = $env:ANTHROPIC_AUTH_TOKEN,
    [string]$Model = '',
    [int]$CtxTokens = 100000,
    [int]$TurnsPerDay = 400,
    [int]$DaysPerMonth = 22
)

$ErrorActionPreference = 'Continue'

function Section($t) { Write-Host "`n$t" -ForegroundColor Cyan }
function Ok($t)      { Write-Host "  [ok] $t" -ForegroundColor Green }
function Warn($t)    { Write-Host "  [!]  $t" -ForegroundColor Yellow }
function Fail($t)    { Write-Host "  [FAIL] $t" -ForegroundColor Red }

# ── 1. Что вообще настроено ─────────────────────────────────────────────────
Section "1. Окружение"

if (-not $Base) {
    $Base = 'https://openrouter.ai/api'
    Warn "ANTHROPIC_BASE_URL не задан — проверяю дефолт OpenRouter"
} else {
    Ok ("ANTHROPIC_BASE_URL = " + $Base)
}

if (-not $Token) { $Token = $env:ANTHROPIC_API_KEY }
if (-not $Token) {
    Fail "Ключ не найден. Задай ANTHROPIC_AUTH_TOKEN (OpenRouter) или ANTHROPIC_API_KEY (прямой DeepSeek)"
    exit 1
}
Ok "Ключ найден"

$source = 'аргумент -Model'
if (-not $Model) {
    $source = 'дефолт Claude Code'
    if ($env:ANTHROPIC_MODEL) {
        $Model = $env:ANTHROPIC_MODEL
        $source = 'ANTHROPIC_MODEL'
    } elseif ($env:ANTHROPIC_DEFAULT_OPUS_MODEL) {
        $Model = $env:ANTHROPIC_DEFAULT_OPUS_MODEL
        $source = 'ANTHROPIC_DEFAULT_OPUS_MODEL'
    } else {
        $Model = 'claude-opus-4-1-20250805'
    }
}
Ok ("Модель, которую пошлёт Claude Code: " + $Model + "   (источник: " + $source + ")")

# ── 2. Живой запрос на 1 токен ─────────────────────────────────────────────
Section "2. Живой запрос (1 токен) — во что это развернулось"

$url = $Base.TrimEnd('/')
if ($url -notmatch '/v1/messages$') { $url = $url + '/v1/messages' }
Ok ("эндпоинт: " + $url)

$headers = @{ 'Content-Type' = 'application/json' }
if ($Base -match 'openrouter\.ai') {
    $headers['Authorization'] = "Bearer $Token"
    $headers['HTTP-Referer']  = 'https://github.com/Fall1ar/vscode-deepseek'
    $headers['X-Title']       = 'vscode-deepseek'
} else {
    $headers['x-api-key'] = $Token
    $headers['anthropic-version'] = '2023-06-01'
}

$body = @{
    model      = $Model
    max_tokens = 1
    messages   = @(@{ role = 'user'; content = 'hi' })
} | ConvertTo-Json -Depth 6

$resp = $null
try {
    $resp = Invoke-RestMethod -Method Post -Uri $url -Headers $headers -Body $body -TimeoutSec 90
} catch {
    Fail ("Запрос не прошёл: " + $_.Exception.Message)
    if ($_.ErrorDetails.Message) { Write-Host "  " + $_.ErrorDetails.Message -ForegroundColor DarkYellow }
    exit 3
}

$realModel = ''
if ($resp.PSObject.Properties.Name -contains 'model') { $realModel = [string]$resp.model }
$provName  = ''
if ($resp.PSObject.Properties.Name -contains 'provider') { $provName = [string]$resp.provider }
$reqCost   = 0.0
if (($resp.PSObject.Properties.Name -contains 'usage') -and $resp.usage -and ($resp.usage.PSObject.Properties.Name -contains 'cost')) {
    $reqCost = [double]$resp.usage.cost
}

Ok ("ответил провайдер: " + $provName)
Ok ("реальная модель:   " + $realModel)
Ok ("стоимость теста:   $" + [math]::Round($reqCost, 8))

# ── 3. Вердикт ──────────────────────────────────────────────────────────────
Section "3. Вердикт"

$isDeepSeek = ($realModel -match 'deepseek') -or ($realModel -match '^@preset/') -or ($realModel -match 'deepseek')

if ($realModel -and -not $isDeepSeek) {
    Fail "Это НЕ DeepSeek. Claude Code сейчас работает на настоящей Anthropic-модели по list-цене."
    Warn "Это и есть причина неожиданных списаний. Один ход с 100k контекста тут стоит в десятки раз больше."
} elseif ($realModel -eq '') {
    Warn "Провайдер не вернул имя модели — проверь логи клиента"
} else {
    Ok "Модель DeepSeek — маршрут дешёвый, всё правильно."
}

# ── 4. Сколько стоит один ход и месяц ──────────────────────────────────────
Section "4. Сколько это стоит на твоём профиле"

$inRate = $null; $outRate = $null; $cacheRate = $null
if ($Base -match 'openrouter\.ai' -and $realModel -and ($realModel -notmatch '^@preset/')) {
    try {
        $ep = Invoke-RestMethod -Uri "https://openrouter.ai/api/v1/models/$realModel/endpoints" -TimeoutSec 25
        $cands = @($ep.data.endpoints)
        if ($cands.Count -gt 0) {
            $pick = $null
            foreach ($c in $cands) { if ($c.provider_name -eq $provName) { $pick = $c; break } }
            if (-not $pick) { $pick = $cands | Sort-Object { [double]$_.pricing.completion } | Select-Object -First 1 }
            $inRate    = [double]$pick.pricing.prompt * 1e6
            $outRate   = [double]$pick.pricing.completion * 1e6
            $cacheRate = [double]($pick.pricing.input_cache_read) * 1e6
            Ok ("тарифы (" + $pick.provider_name + "): in $" + [math]::Round($inRate,4) + "/M, out $" + [math]::Round($outRate,4) + "/M, cache $" + [math]::Round($cacheRate,5) + "/M")
        }
    } catch {
        Warn ("Не удалось взять тарифы: " + $_.Exception.Message)
    }
} elseif ($Base -match 'deepseek\.com') {
    $now = (Get-Date).ToUniversalTime()
    $h = [int]$now.Hour; $dow = [int]$now.DayOfWeek
    $isPeak = ($dow -ge 1 -and $dow -le 5) -and ((($h -ge 1) -and ($h -lt 4)) -or (($h -ge 6) -and ($h -lt 10)))
    $mult = 1.0; $win = 'OFF-PEAK'
    if ($isPeak) { $mult = 2.0; $win = 'PEAK' }
    $inRate = 0.15 * $mult; $outRate = 0.60 * $mult; $cacheRate = 0.003 * $mult
    Ok ("окно: " + $win + " (UTC " + $now.ToString('HH:mm') + "), in $" + $inRate + "/M, out $" + $outRate + "/M")
}

if ($null -ne $inRate) {
    $fresh = [math]::Round($CtxTokens * 0.05)
    $cached = $CtxTokens - $fresh
    $perTurn = ($fresh * $inRate + $cached * $cacheRate + 2000 * $outRate) / 1e6
    Ok ("1 ход (" + $CtxTokens + " ток контекста, 95% кэша, 2k вывода): $" + [math]::Round($perTurn, 4))
    Ok ("при " + $TurnsPerDay + " ходах/день: $" + [math]::Round($perTurn * $TurnsPerDay, 2) + "/день")
    Ok ("за " + $DaysPerMonth + " дней: $" + [math]::Round($perTurn * $TurnsPerDay * $DaysPerMonth, 2) + "/мес")
}

# ── 5. Что делать, если модель не та ───────────────────────────────────────
if ($isDeepSeek -eq $false -and $realModel) {
    Section "5. Как починить"
    Write-Host "  OpenRouter + DeepSeek (вариант A):" -ForegroundColor Cyan
    Write-Host "    `$env:ANTHROPIC_BASE_URL = `"https://openrouter.ai/api`""
    Write-Host "    `$env:ANTHROPIC_AUTH_TOKEN = `"sk-or-v1-...`""
    Write-Host "    `$env:ANTHROPIC_MODEL = `"@preset/deepseek-cheap`""
    Write-Host "    `$env:ANTHROPIC_DEFAULT_OPUS_MODEL   = `"@preset/deepseek-cheap`""
    Write-Host "    `$env:ANTHROPIC_DEFAULT_SONNET_MODEL = `"@preset/deepseek-cheap`""
    Write-Host "    `$env:ANTHROPIC_DEFAULT_HAIKU_MODEL  = `"@preset/deepseek-cheap`""
    Write-Host "    `$env:CLAUDE_CODE_SUBAGENT_MODEL     = `"@preset/deepseek-cheap`""
    Write-Host ""
    Write-Host "  Прямой DeepSeek (вариант B):" -ForegroundColor Cyan
    Write-Host "    `$env:ANTHROPIC_BASE_URL = `"https://api.deepseek.com/anthropic`""
    Write-Host "    `$env:ANTHROPIC_MODEL = `"deepseek-flash[1m]`""
    Write-Host ""
    Write-Host "  Постоянно (cmd): те же строки через setx" -ForegroundColor DarkYellow
}

Write-Host "`nГотово.`n" -ForegroundColor Cyan
