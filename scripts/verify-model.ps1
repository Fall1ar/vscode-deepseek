#!/usr/bin/env pwsh
# Проверка модели DeepSeek: каталог, реальный запрос, попадание в кэш и цена.
#   powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\verify-model.ps1 -Model "deepseek-flash[1m]"

param(
    [string]$Key = $env:DEEPSEEK_API_KEY,
    [string]$Model = "deepseek-flash",
    [string]$Base = "https://api.deepseek.com/v1"
)

$ErrorActionPreference = 'Continue'

function Section($t) { Write-Host "`n$t" -ForegroundColor Cyan }
function Ok($t)      { Write-Host "  [ok] $t" -ForegroundColor Green }
function Warn($t)    { Write-Host "  [!]  $t" -ForegroundColor Yellow }
function Fail($t)    { Write-Host "  [FAIL] $t" -ForegroundColor Red }

if (-not $Key) { $Key = $env:ANTHROPIC_AUTH_TOKEN }
if (-not $Key) {
    Fail "Ключ не найден. Задай DEEPSEEK_API_KEY (или ANTHROPIC_AUTH_TOKEN)."
    exit 1
}

$headers = @{ Authorization = "Bearer $Key"; 'Content-Type' = 'application/json' }

# --- 1. Каталог -------------------------------------------------------------
Section "1. Каталог моделей"
try {
    $m = Invoke-RestMethod -Uri "$Base/models" -Headers $headers -TimeoutSec 25
    $ids = @($m.data | ForEach-Object { $_.id })
    Ok ("доступно: " + ($ids -join ', '))
    if ($ids -notcontains $Model) {
        Warn ("$Model в каталоге нет — проверь имя модели")
    }
} catch {
    Fail ("Каталог не открылся: " + $_.Exception.Message)
    exit 2
}

# --- 2. Тестовый запрос + кэш ----------------------------------------------
Section "2. Реальный запрос и кэш"

# Длинный префикс, чтобы вторая отправка гарантированно попала в кэш.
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

try {
    $r1 = Invoke-RestMethod -Method Post -Uri "$Base/chat/completions" -Headers $headers -Body $bytes -TimeoutSec 120
    $u1 = $r1.usage
    Ok ("запрос 1 (холодный): prompt=" + $u1.prompt_tokens + "  completion=" + $u1.completion_tokens)
    if ($r1.choices.Count -gt 0) {
        $txt = $r1.choices[0].message.content
        if ($txt.Length -gt 60) { $txt = $txt.Substring(0, 60) }
        Ok ("ответ: " + $txt)
    }
} catch {
    Fail ("Запрос не прошёл: " + $_.Exception.Message)
    if ($_.ErrorDetails.Message) { Write-Host "  " + $_.ErrorDetails.Message -ForegroundColor DarkYellow }
    exit 3
}

try {
    $r2 = Invoke-RestMethod -Method Post -Uri "$Base/chat/completions" -Headers $headers -Body $bytes -TimeoutSec 120
    $u2 = $r2.usage
    $hit = 0
    if ($u2.PSObject.Properties.Name -contains 'prompt_cache_hit_tokens') { $hit = $u2.prompt_cache_hit_tokens }
    $miss = $u2.prompt_tokens
    $ratio = 0
    if ($u2.prompt_tokens -gt 0) { $ratio = [math]::Round(100 * $hit / $u2.prompt_tokens, 1) }
    Ok ("запрос 2 (прогретый): prompt=" + $u2.prompt_tokens + "  cache_hit=" + $hit + "  (" + $ratio + "%)")
    if ($hit -gt 0) {
        Ok "Кэш работает — повторяющиеся префиксы почти бесплатны"
    } else {
        Warn "Кэш не сработал. Проверь, что используешь один и тот же префикс и base_url api.deepseek.com"
    }
} catch {
    Warn ("Второй запрос не прошёл: " + $_.Exception.Message)
}

# --- 3. Цена ----------------------------------------------------------------
Section "3. Сколько стоил запрос"
$now = (Get-Date).ToUniversalTime()
$h = [int]$now.Hour
$dow = [int]$now.DayOfWeek
$isPeak = ($dow -ge 1 -and $dow -le 5) -and ((($h -ge 1) -and ($h -lt 4)) -or (($h -ge 6) -and ($h -lt 10)))

$inRate = 0.15
$outRate = 0.60
$cacheRate = 0.003
$window = 'OFF-PEAK'
if ($isPeak) {
    $inRate = 0.30
    $outRate = 1.20
    $cacheRate = 0.006
    $window = 'PEAK'
}

$inTokens = 0
$outTokens = 0
$hitTokens = 0
if ($r2) { $inTokens = $r2.usage.prompt_tokens; $outTokens = $r2.usage.completion_tokens }
if ($r2 -and ($r2.usage.PSObject.Properties.Name -contains 'prompt_cache_hit_tokens')) { $hitTokens = $r2.usage.prompt_cache_hit_tokens }

$missTokens = $inTokens - $hitTokens
if ($missTokens -lt 0) { $missTokens = 0 }
$cost = ($missTokens * $inRate + $hitTokens * $cacheRate + $outTokens * $outRate) / 1000000

Ok ("окно: " + $window + " (UTC " + $now.ToString('HH:mm') + ", " + $now.DayOfWeek + ")")
Ok ("стоимость запроса: " + [math]::Round($cost, 6) + " USD")
Ok ("из них: свежий ввод " + $missTokens + " ток, кэш " + $hitTokens + " ток, вывод " + $outTokens + " ток")

Write-Host "`nГотово.`n" -ForegroundColor Cyan
