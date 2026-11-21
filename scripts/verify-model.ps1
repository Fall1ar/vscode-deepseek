#!/usr/bin/env pwsh
# Проверка модели: каталог, реальный запрос, попадание в кэш, провайдер и цена.
#
#   powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1 -Provider openrouter
#   powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1 -Provider direct
#
# Ключ берётся из OPENROUTER_API_KEY (для OpenRouter) или DEEPSEEK_API_KEY (для прямого API).

param(
    [ValidateSet('openrouter', 'direct')]
    [string]$Provider = 'openrouter',
    [string]$Key = $env:OPENROUTER_API_KEY,
    [string]$Model = '@preset/deepseek-cheap'
)

$ErrorActionPreference = 'Continue'

function Section($t) { Write-Host "`n$t" -ForegroundColor Cyan }
function Ok($t)      { Write-Host "  [ok] $t" -ForegroundColor Green }
function Warn($t)    { Write-Host "  [!]  $t" -ForegroundColor Yellow }
function Fail($t)    { Write-Host "  [FAIL] $t" -ForegroundColor Red }

if ($Provider -eq 'openrouter') {
    $Base = 'https://openrouter.ai/api/v1'
    if (-not $Key) { $Key = $env:DEEPSEEK_API_KEY }
} else {
    $Base = 'https://api.deepseek.com/v1'
    $Model = 'deepseek-flash'
    if (-not $Key) { $Key = $env:DEEPSEEK_API_KEY }
}

if (-not $Key) {
    Fail "Ключ не найден. Для OpenRouter: setx OPENROUTER_API_KEY ... Для прямого API: setx DEEPSEEK_API_KEY ..."
    exit 1
}

$headers = @{ Authorization = "Bearer $Key"; 'Content-Type' = 'application/json' }
if ($Provider -eq 'openrouter') {
    $headers['HTTP-Referer'] = 'https://github.com/Fall1ar/vscode-deepseek'
    $headers['X-Title'] = 'vscode-deepseek'
}

# --- 1. Каталог -------------------------------------------------------------
Section "1. Каталог моделей ($Provider)"
try {
    $m = Invoke-RestMethod -Uri "$Base/models" -Headers $headers -TimeoutSec 25
    $ids = @($m.data | ForEach-Object { $_.id })
    Ok ("доступно: " + ($ids -join ', '))
    $hit = @($ids | Where-Object { $_ -like "$Model*" })
    if ($hit.Count -gt 0) { Ok ("нужная модель найдена: " + ($hit -join ', ')) }
    elseif ($Model -like '@preset/*') { Ok ("используется пресет " + $Model + " (в каталоге его нет — это нормально)") }
    else { Warn ("$Model в каталоге не найден") }
} catch {
    Warn ("Каталог не открылся: " + $_.Exception.Message)
}

# --- 2. Тестовый запрос + кэш ----------------------------------------------
Section "2. Реальный запрос и кэш"

$pad = 'Повтори этот технический текст про кэширование промптов: '
$system = $pad + ($pad * 120)
$payload = @{
    model       = $Model
    messages    = @(
        @{ role = 'system'; content = $system },
        @{ role = 'user';   content = 'Ответь одним словом: ок' }
    )
    max_tokens  = 32
    stream      = $false
} | ConvertTo-Json -Depth 6

$bytes = [Text.Encoding]::UTF8.GetBytes($payload)

$r1 = $null
$r2 = $null
try {
    $r1 = Invoke-RestMethod -Method Post -Uri "$Base/chat/completions" -Headers $headers -Body $bytes -TimeoutSec 120
    Ok ("запрос 1 (холодный): prompt=" + $r1.usage.prompt_tokens + "  completion=" + $r1.usage.completion_tokens)
    if ($r1.choices.Count -gt 0) {
        $txt = $r1.choices[0].message.content
        if ($null -eq $txt) { $txt = '' }
        if ($txt.Length -gt 60) { $txt = $txt.Substring(0, 60) }
        Ok ("ответ: " + $txt)
    }
    if ($r1.PSObject.Properties.Name -contains 'provider') { Ok ("провайдер: " + $r1.provider) }
} catch {
    Fail ("Запрос не прошёл: " + $_.Exception.Message)
    if ($_.ErrorDetails.Message) { Write-Host "  " + $_.ErrorDetails.Message -ForegroundColor DarkYellow }
    exit 3
}

try {
    $r2 = Invoke-RestMethod -Method Post -Uri "$Base/chat/completions" -Headers $headers -Body $bytes -TimeoutSec 120
    $u2 = $r2.usage
    $hitTokens = 0
    if ($u2.PSObject.Properties.Name -contains 'prompt_cache_hit_tokens') {
        $hitTokens = $u2.prompt_cache_hit_tokens
    } elseif (($u2.PSObject.Properties.Name -contains 'prompt_tokens_details') -and $u2.prompt_tokens_details) {
        if ($u2.prompt_tokens_details.PSObject.Properties.Name -contains 'cached_tokens') { $hitTokens = $u2.prompt_tokens_details.cached_tokens }
    }
    $ratio = 0
    if ($u2.prompt_tokens -gt 0) { $ratio = [math]::Round(100 * $hitTokens / $u2.prompt_tokens, 1) }
    Ok ("запрос 2 (прогретый): prompt=" + $u2.prompt_tokens + "  cache_hit=" + $hitTokens + "  (" + $ratio + "%)")
    if ($r2.PSObject.Properties.Name -contains 'provider') { Ok ("провайдер: " + $r2.provider) }
    if ($hitTokens -gt 0) {
        Ok "Кэш работает — повторяющиеся префиксы почти бесплатны"
    } else {
        Warn "Кэш не сработал. Для OpenRouter посмотри usage.prompt_tokens_details.cached_tokens, для DeepSeek — prompt_cache_hit_tokens"
    }
} catch {
    Warn ("Второй запрос не прошёл: " + $_.Exception.Message)
}

# --- 3. Цена ----------------------------------------------------------------
Section "3. Сколько стоил запрос"

$provName = ''
if ($r2 -and ($r2.PSObject.Properties.Name -contains 'provider')) { $provName = $r2.provider }

$inTokens = 0; $outTokens = 0; $hitTokens = 0
if ($r2) {
    $inTokens = $r2.usage.prompt_tokens
    $outTokens = $r2.usage.completion_tokens
    if ($r2.usage.PSObject.Properties.Name -contains 'prompt_cache_hit_tokens') { $hitTokens = $r2.usage.prompt_cache_hit_tokens }
    elseif (($r2.usage.PSObject.Properties.Name -contains 'prompt_tokens_details') -and $r2.usage.prompt_tokens_details) {
        if ($r2.usage.prompt_tokens_details.PSObject.Properties.Name -contains 'cached_tokens') { $hitTokens = $r2.usage.prompt_tokens_details.cached_tokens }
    }
}
$missTokens = $inTokens - $hitTokens
if ($missTokens -lt 0) { $missTokens = 0 }

if ($Provider -eq 'openrouter') {
    $slug = $provName
    try {
        $realModel = $Model
        if ($r2 -and ($r2.PSObject.Properties.Name -contains 'model') -and $r2.model) { $realModel = $r2.model }
        $ep = Invoke-RestMethod -Uri "https://openrouter.ai/api/v1/models/$realModel/endpoints" -TimeoutSec 25
        $cand = $ep.data.endpoints | Where-Object { $_.provider_name -eq $provName } | Select-Object -First 1
        if ($cand) {
            $p = $cand.pricing
            $inRate = [double]$p.prompt * 1e6
            $outRate = [double]$p.completion * 1e6
            $cacheRate = [double]($p.input_cache_read) * 1e6
            $cost = ($missTokens * $inRate + $hitTokens * $cacheRate + $outTokens * $outRate) / 1e12
            Ok ("тарифы провайдера " + $provName + ": in $" + [math]::Round($inRate,4) + "/M, out $" + [math]::Round($outRate,4) + "/M, cache $" + [math]::Round($cacheRate,5) + "/M")
            Ok ("стоимость запроса: " + [math]::Round($cost, 10) + " USD")
        } else {
            Warn ("Провайдер '" + $provName + "' не найден в списке цен — посмотри scripts/or-price.sh")
        }
    } catch {
        Warn ("Не удалось взять цены провайдера: " + $_.Exception.Message)
    }
} else {
    $now = (Get-Date).ToUniversalTime()
    $h = [int]$now.Hour
    $dow = [int]$now.DayOfWeek
    $isPeak = ($dow -ge 1 -and $dow -le 5) -and ((($h -ge 1) -and ($h -lt 4)) -or (($h -ge 6) -and ($h -lt 10)))
    $mult = 1.0
    $window = 'OFF-PEAK'
    if ($isPeak) { $mult = 2.0; $window = 'PEAK' }
    $cost = (($missTokens * 0.15 + $hitTokens * 0.003 + $outTokens * 0.60) * $mult) / 1e6
    Ok ("окно: " + $window + " (UTC " + $now.ToString('HH:mm') + ", " + $now.DayOfWeek + ")")
    Ok ("стоимость запроса: " + [math]::Round($cost, 10) + " USD")
}

Ok ("из них: свежий ввод " + $missTokens + " ток, кэш " + $hitTokens + " ток, вывод " + $outTokens + " ток")

Write-Host "`nГотово.`n" -ForegroundColor Cyan
