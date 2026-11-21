#!/usr/bin/env pwsh
# Проверка маршрута: кто реально отвечает и сколько это стоит.
#
#   powershell -ExecutionPolicy Bypass -File scripts\check-route.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\check-route.ps1 -RequestsPerDay 500
#
# Зачем: 21.11.2026 пресет deepseek-cheap был переведён на particle-ai (самый
# дешёвый ВВОД $0.03/M, но вывод $0.275/M) — день обошёлся в $2.99 вместо $0.12.
# Любая рекомендация «провайдер X дешевле» проверяется ОДНИМ живым запросом.
#
# Ключ: OPENROUTER_API_KEY.

param(
    [string]$Key = $env:OPENROUTER_API_KEY,
    [string]$Preset = '@preset/deepseek-cheap',
    [string]$ExpectProvider = 'Sail Research',
    [int]$RequestsPerDay = 500,
    [int]$CtxTokens = 100000,
    [double]$CachePct = 0.5,
    [int]$OutputTokens = 4000,
    [int]$DaysPerMonth = 30
)

$ErrorActionPreference = 'Continue'

function Section($t) { Write-Host "`n$t" -ForegroundColor Cyan }
function Ok($t)      { Write-Host "  [ok] $t" -ForegroundColor Green }
function Warn($t)    { Write-Host "  [!]  $t" -ForegroundColor Yellow }
function Fail($t)    { Write-Host "  [FAIL] $t" -ForegroundColor Red }

if (-not $Key) {
    Fail "Ключ не найден: setx OPENROUTER_API_KEY ..."
    exit 1
}

$headers = @{
    Authorization      = "Bearer $Key"
    'Content-Type'     = 'application/json'
    'HTTP-Referer'     = 'https://github.com/Fall1ar/vscode-deepseek'
    'X-Title'          = 'vscode-deepseek'
}

# --- 1. Живой запрос через пресет -------------------------------------------
Section "1. Кто отвечает и сколько стоит"

$body = @{
    model      = $Preset
    max_tokens = 200
    messages   = @(@{ role = 'user'; content = 'Объясни за 2 абзаца, как работает prompt caching в LLM-агентах.' })
} | ConvertTo-Json -Depth 6

$resp = $null
try {
    $resp = Invoke-RestMethod -Method Post -Uri 'https://openrouter.ai/api/v1/chat/completions' -Headers $headers -Body $body -TimeoutSec 90
} catch {
    Fail ("Запрос не прошёл: " + $_.Exception.Message)
    if ($_.ErrorDetails.Message) { Write-Host "  " + $_.ErrorDetails.Message -ForegroundColor DarkYellow }
    Write-Host "  Если это 404/503 «no endpoints» — провайдер из пресета упал.`n  При жёстком пине (allow_fallbacks=false) запросы падают, а не уезжают на дорогого провайдера.`n  Разблокировать: scripts\or-keys.sh preset deepseek-cheap deepseek/deepseek-v4.1-flash-1017 sail-research" -ForegroundColor DarkYellow
    exit 3
}

$prov = ''
if ($resp.PSObject.Properties.Name -contains 'provider') { $prov = [string]$resp.provider }
$cost = 0.0
if (($resp.PSObject.Properties.Name -contains 'usage') -and $resp.usage -and ($resp.usage.PSObject.Properties.Name -contains 'cost')) {
    $cost = [double]$resp.usage.cost
}
$outTok = 0
if (($resp.PSObject.Properties.Name -contains 'usage') -and $resp.usage -and ($resp.usage.PSObject.Properties.Name -contains 'completion_tokens')) {
    $outTok = [int]$resp.usage.completion_tokens
}

Ok ("модель:   " + $resp.model)
Ok ("провайдер: " + $prov)
Ok ("вывод:    " + $outTok + " токенов, стоимость $" + [math]::Round($cost, 8))

# --- 2. Сверка с ожиданием ---------------------------------------------------
Section "2. Сверка"

if ($prov -eq $ExpectProvider) {
    Ok ("провайдер ожидаемый (" + $ExpectProvider + ")")
} else {
    Fail ("провайдер не тот: ожидался '" + $ExpectProvider + "', ответил '" + $prov + "'")
    Warn "Это и есть источник перерасхода. Провайдера выбирай по цене ВЫВОДА, не ввода."
    Warn "Исправить: scripts\or-keys.sh preset deepseek-cheap deepseek/deepseek-v4.1-flash-1017 sail-research"
}

# Ориентир: Sail Research, 200 output-токенов, ~10 токенов ввода -> ~$0.0000204
$ref = 0.0000204
if ($cost -gt 0) {
    $x = $cost / $ref
    if ($x -le 1.5) { Ok ("цена в норме (x" + [math]::Round($x, 1) + " к эталону $" + $ref + ")") }
    else { Warn ("цена в " + [math]::Round($x, 1) + " раз выше эталона $" + $ref) }
}

# --- 3. Прогноз месяца ------------------------------------------------------
Section ("3. Прогноз месяца (" + $RequestsPerDay + " запросов/день, " + $CtxTokens + " ток контекста)")

# Тарифы Sail Research (в пресете стоит жёсткий пин на него)
$inRate = 0.040; $cacheRate = 0.007; $outRate = 0.100

$fresh  = $CtxTokens * (1 - $CachePct)
$cached = $CtxTokens * $CachePct
$perReq = ($fresh * $inRate + $cached * $cacheRate + $OutputTokens * $outRate) / 1e6
$day    = $perReq * $RequestsPerDay

Ok ("запрос: " + $CtxTokens + " ток контекста, кэш " + [int]($CachePct * 100) + "%, вывод " + $OutputTokens + " -> $" + [math]::Round($perReq, 5))
Ok ("≈ $" + [math]::Round($day, 2) + "/день   ≈ $" + [math]::Round($day * $DaysPerMonth, 0) + "/мес")
if ($cost -gt 0) {
    Ok ("факт только что: $" + [math]::Round($cost, 8) + " за " + $outTok + " output-токенов БЕЗ контекста")
}
Ok ("тарифы Sail: in `$0.040/M, cache `$0.007/M, out `$0.100/M")

# --- 4. Баланс ---------------------------------------------------------------
Section "4. Баланс и лимиты"
try {
    $k = Invoke-RestMethod -Uri 'https://openrouter.ai/api/v1/key' -Headers @{ Authorization = "Bearer $Key" } -TimeoutSec 25
    $d = $k.data
    $rem = 0.0
    if ($d.PSObject.Properties.Name -contains 'limit_remaining' -and $null -ne $d.limit_remaining) { $rem = [double]$d.limit_remaining }
    Ok ("ключ: израсходовано $" + [math]::Round([double]$d.usage, 4) + "  лимит $" + $d.limit + "  осталось $" + [math]::Round($rem, 4))
    if ($d.budgets -and $d.budgets.Count -gt 0) {
        Ok ("сброс лимита: " + $d.budgets[0].resets_at)
    }
    if ($rem -gt 0 -and $rem -lt $day * 3) {
        Warn ("остаток ключа меньше 3 дней работы по этому прогнозу — пополни или смени ключ")
    }
} catch {
    Warn ("не удалось прочитать лимиты ключа: " + $_.Exception.Message)
}
try {
    $c = Invoke-RestMethod -Uri 'https://openrouter.ai/api/v1/credits' -Headers @{ Authorization = "Bearer $Key" } -TimeoutSec 25
    $bal = [double]$c.data.total_credits - [double]$c.data.total_usage
    Ok ("баланс аккаунта: $" + [math]::Round($bal, 4))
    if ($bal -lt $day * 3) {
        Warn ("баланс меньше 3 дней работы — пополни (минимум `$5 за транзакцию, +5.5% за карту). Иначе 402.")
    }
} catch {
    Warn ("не удалось прочитать баланс: " + $_.Exception.Message)
}

Write-Host "`nГотово.`n" -ForegroundColor Cyan
