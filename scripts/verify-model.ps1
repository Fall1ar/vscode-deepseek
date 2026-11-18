<#
  verify-model.ps1 — реальная проверка, что ключ и модель работают.
  Запуск:  powershell -ExecutionPolicy Bypass -File verify-model.ps1
  Ключ берётся из $env:MINIMAX_API_KEY (или $env:OPENAI_API_KEY), можно задать -Key.
#>

param(
    [string]$Key = $env:MINIMAX_API_KEY,
    [string]$Model = 'MiniMax-M3.1-Flash',
    [string]$Base = 'https://api.minimax.io/v1'
)

$ErrorActionPreference = 'Continue'

if (-not $Key) { $Key = $env:OPENAI_API_KEY }
if (-not $Key) {
    Write-Host "Нет ключа. Задай MINIMAX_API_KEY или запусти: verify-model.ps1 -Key <ключ>" -ForegroundColor Red
    exit 1
}

Write-Host "Проверяю $Model на $Base ..." -ForegroundColor Cyan

# --- 1. Модель в каталоге -------------------------------------------------
Write-Host "`n[1] Каталог моделей" -ForegroundColor Cyan
try {
    $m = Invoke-RestMethod -Uri "$Base/models" -Headers @{ Authorization = "Bearer $Key" } -TimeoutSec 25
    $ids = @($m.data | ForEach-Object { $_.id })
    Write-Host "  доступно: $($ids -join ', ')"
    if ($ids -notcontains $Model) {
        Write-Host "  [!] '$Model' в каталоге нет. Проверь модель: M2.5/M2.7 выведены из эксплуатации 18.11.2026." -ForegroundColor Yellow
    }
} catch {
    Write-Host "  [FAIL] $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "         Частая причина: неверный base URL (нужен https://api.minimax.io/v1) или пустой баланс при PAYG-ключе." -ForegroundColor Yellow
    exit 2
}

# --- 2. Реальный запрос ----------------------------------------------------
Write-Host "`n[2] Тестовый запрос (chat/completions)" -ForegroundColor Cyan
$body = @{
    model       = $Model
    messages    = @(@{ role = 'user'; content = 'Ответь ровно одним словом: работает?' })
    max_tokens  = 64
    temperature = 0.1
} | ConvertTo-Json -Depth 6

$sw = [Diagnostics.Stopwatch]::StartNew()
try {
    $r = Invoke-RestMethod -Method Post -Uri "$Base/chat/completions" `
         -Headers @{ Authorization = "Bearer $Key"; 'Content-Type' = 'application/json' } `
         -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 60
    $sw.Stop()

    $text = $r.choices[0].message.content
    Write-Host "  ответ: $text" -ForegroundColor Green
    Write-Host "  время: $([int]$sw.Elapsed.TotalMilliseconds) мс"

    if ($r.usage) {
        Write-Host "`n[3] Расход" -ForegroundColor Cyan
        Write-Host "  input tokens : $($r.usage.prompt_tokens)"
        Write-Host "  output tokens: $($r.usage.completion_tokens)"
        $cached = $r.usage.prompt_tokens_details.cached_tokens
        if ($null -ne $cached) {
            $pct = if ($r.usage.prompt_tokens -gt 0) { [int](100 * $cached / $r.usage.prompt_tokens) } else { 0 }
            Write-Host "  из них в кэше: $cached ($pct%)" -ForegroundColor $(if ($pct -gt 30) { 'Green' } else { 'Yellow' })
            if ($pct -lt 30) {
                Write-Host "  [!] Кэш почти не работает. Проверь supportsPromptCache / promptCaching." -ForegroundColor Yellow
            }
        } else {
            Write-Host "  (в ответе нет prompt_tokens_details — кэш не отдаётся)" -ForegroundColor Yellow
        }
    }
    Write-Host "`nГОТОВО: $Model работает на твоём ключе." -ForegroundColor Green
    exit 0
} catch {
    Write-Host "  [FAIL] $($_.Exception.Message)" -ForegroundColor Red
    if ($_.ErrorDetails.Message) { Write-Host "  $($_.ErrorDetails.Message)" -ForegroundColor DarkYellow }
    Write-Host "`nЧастые причины:" -ForegroundColor Yellow
    Write-Host "  401 — неверный ключ или ключ от другого региона (нужен minimax.io, не minimaxi.com)"
    Write-Host "  400 с mention effort — пробовали reasoning.effort=none; так нельзя, модель всегда размышляет"
    Write-Host "  404 model not found — модель выведена из эксплуатации (M2.5/M2.7 — нет с 18.11.2026) или нет доступа к семейству"
    exit 3
}
