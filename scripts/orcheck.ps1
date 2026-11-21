#!/usr/bin/env pwsh
# Состояние OpenRouter: кредиты, расход по ключу, лимиты, бюджеты
# и живые цены по провайдерам для выбранной модели.
#
#   powershell -ExecutionPolicy Bypass -File scripts\orcheck.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\orcheck.ps1 -Model "deepseek/deepseek-v4.1-flash-1017"
#
# Ключ берётся из OPENROUTER_API_KEY (или -Key). Inference-ключа достаточно:
# Management-ключ нужен только для управления ключами (scripts/or-keys.sh).

param(
    [string]$Key = $env:OPENROUTER_API_KEY,
    [string]$Model = "deepseek/deepseek-v4.1-flash-1017"
)

$ErrorActionPreference = 'Continue'

function Section($t) { Write-Host "`n$t" -ForegroundColor Cyan }
function Ok($t)      { Write-Host "  [ok] $t" -ForegroundColor Green }
function Warn($t)    { Write-Host "  [!]  $t" -ForegroundColor Yellow }
function Fail($t)    { Write-Host "  [FAIL] $t" -ForegroundColor Red }

if (-not $Key) {
    Fail "OPENROUTER_API_KEY не задан."
    Write-Host "       Создай inference-ключ: https://openrouter.ai/settings/keys" -ForegroundColor Yellow
    exit 1
}

$headers = @{ Authorization = "Bearer $Key" }

Section "1. Кредиты аккаунта"
try {
    $c = Invoke-RestMethod -Uri 'https://openrouter.ai/api/v1/credits' -Headers $headers -TimeoutSec 25
    $total = [double]$c.data.total_credits
    $used  = [double]$c.data.total_usage
    Ok ("Всего кредитов: {0:N2} USD   |   израсходовано: {1:N2} USD   |   остаток: {2:N2} USD" -f $total, $used, ($total - $used))
} catch {
    Fail "Не удалось получить кредиты: $($_.Exception.Message)"
}

Section "2. Расход по текущему ключу"
try {
    $k = Invoke-RestMethod -Uri 'https://openrouter.ai/api/v1/key' -Headers $headers -TimeoutSec 25
    $d = $k.data
    Ok ("Ключ: {0}" -f $d.label)
    if ($null -ne $d.limit) {
        Ok ("Лимит ключа: {0} USD (сброс: {1}, осталось: {2:N2})" -f $d.limit, $d.limit_reset, $d.limit_remaining)
    } else { Warn "Лимит ключа не задан — расход не ограничен." }
    Ok ("Расход: всего {0:N2} | сегодня {1:N2} | неделя {2:N2} | месяц {3:N2} USD" -f `
        $d.usage, $d.usage_daily, $d.usage_weekly, $d.usage_monthly)
    if ($d.last_used_at) { Ok ("Последний запрос: {0}" -f $d.last_used_at) }
    if ($null -ne $d.budgets -and $d.budgets.Count -gt 0) {
        Warn ("Бюджеты: {0}" -f ($d.budgets | ConvertTo-Json -Compress))
    }
    if ($null -ne $d.effective_budget) {
        Ok ("Эффективный бюджет: {0}" -f ($d.effective_budget | ConvertTo-Json -Compress))
    }
    $perDay = [double]$d.usage_daily
    if ($perDay -gt 0) {
        Ok ("Прогноз на 30 дней по текущему темпу: {0:N2} USD" -f ($perDay * 30))
    }
} catch {
    Fail "Не удалось получить данные ключа: $($_.Exception.Message)"
}

Section "3. Провайдеры и цены: $Model"
try {
    $ep = Invoke-RestMethod -Uri "https://openrouter.ai/api/v1/models/$Model/endpoints" -Headers $headers -TimeoutSec 25
    $rows = $ep.data.endpoints | ForEach-Object {
        $p = $_.pricing
        [pscustomobject]@{
            Provider = $_.provider_name
            Slug     = ($_.tag -split '/')[0]
            In       = [math]::Round([double]$p.prompt * 1e6, 5)
            Out      = [math]::Round([double]$p.completion * 1e6, 5)
            Cache    = [math]::Round([double]$p.input_cache_read * 1e6, 5)
            Uptime   = $_.uptime_last_30m
        }
    } | Sort-Object In, Out
    if ($rows) {
        $rows | Select-Object -First 8 | Format-Table -AutoSize |
            Out-String -Width 200 | ForEach-Object { Write-Host $_ }
        Ok ("Всего провайдеров: {0}. Дешёвый фиксируется в теле запроса:" -f $rows.Count)
        Write-Host '       {"provider": {"order": ["<slug>"], "allow_fallbacks": false}}' -ForegroundColor Yellow
    } else { Warn "Провайдеры не вернулись." }
} catch {
    Fail "Не удалось получить провайдеров: $($_.Exception.Message)"
}

Section "4. Модели с самыми низкими ценами (OpenRouter)"
try {
    $all = Invoke-RestMethod -Uri 'https://openrouter.ai/api/v1/models' -TimeoutSec 30
    $cheap = $all.data | Where-Object { $_.pricing.prompt -and [double]$_.pricing.prompt -gt 0 } |
        Select-Object -First 400 |
        ForEach-Object {
            [pscustomobject]@{
                Model = $_.id
                In    = [math]::Round([double]$_.pricing.prompt * 1e6, 5)
                Out   = [math]::Round([double]$_.pricing.completion * 1e6, 5)
                Cache = [math]::Round([double]($_.pricing.input_cache_read) * 1e6, 5)
            }
        } | Sort-Object In | Select-Object -First 10
    $cheap | Format-Table -AutoSize | Out-String -Width 200 | ForEach-Object { Write-Host $_ }
} catch {
    Warn "Каталог моделей не открылся: $($_.Exception.Message)"
}

Write-Host "`nГотово.`n" -ForegroundColor Cyan
