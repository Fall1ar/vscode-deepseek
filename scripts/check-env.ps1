#!/usr/bin/env pwsh
# Проверка окружения для работы с DeepSeek в VS Code.
#   powershell -ExecutionPolicy Bypass -File scripts\check-env.ps1

$ErrorActionPreference = 'Continue'

function Section($t) { Write-Host "`n$t" -ForegroundColor Cyan }
function Ok($t)      { Write-Host "  [ok] $t" -ForegroundColor Green }
function Warn($t)    { Write-Host "  [!]  $t" -ForegroundColor Yellow }
function Fail($t)    { Write-Host "  [FAIL] $t" -ForegroundColor Red }

# --- 1. Расширения ----------------------------------------------------------
Section "1. Расширения VS Code"
$wanted = @(
    @{ id = 'anthropic.claude-code';            name = 'Claude Code (официальный)' },
    @{ id = 'ddcode-gui.deepseek-chat-vscode';  name = 'DD Code GUI (DeepSeek Harness)' },
    @{ id = 'maskzh.claude-code-integration';   name = 'Claude Code Integration' },
    @{ id = 'saoudrizwan.claude-dev';           name = 'Cline (агент в редакторе)' }
)
$code = Get-Command code -ErrorAction SilentlyContinue
$installed = @()
if ($code) {
    $raw = & code --list-extensions 2>$null
    if ($raw) { $installed = @($raw) }
}
foreach ($w in $wanted) {
    if ($installed -contains $w.id) { Ok ($w.name + " (" + $w.id + ")") }
    else { Warn ($w.name + " не установлен — code --install-extension " + $w.id) }
}

# --- 2. CLI -----------------------------------------------------------------
Section "2. Терминальные инструменты"
foreach ($tool in @(@{ c = 'claude'; n = 'Claude Code' }, @{ c = 'codex'; n = 'Codex CLI' }, @{ c = 'aider'; n = 'Aider' })) {
    if (Get-Command $tool.c -ErrorAction SilentlyContinue) { Ok ($tool.n + " — найден") }
    else { Warn ($tool.n + " не найден (не обязательно)") }
}

# --- 3. Ключ ----------------------------------------------------------------
Section "3. Ключ DeepSeek"
$key = $env:DEEPSEEK_API_KEY
if (-not $key) { $key = $env:ANTHROPIC_AUTH_TOKEN }
if (-not $key) {
    Warn "DEEPSEEK_API_KEY не задан"
    Warn "Получи ключ: https://platform.deepseek.com/api_keys, потом setx DEEPSEEK_API_KEY \"...\""
} else {
    $masked = $key.Substring(0, [Math]::Min(6, $key.Length)) + '...' + $key.Substring([Math]::Max(0, $key.Length - 4))
    Ok ("Ключ найден: " + $masked)
}

# --- 4. API -----------------------------------------------------------------
Section "4. Модели и цена"
if ($key) {
    $headers = @{ Authorization = "Bearer $key" }
    try {
        $m = Invoke-RestMethod -Uri 'https://api.deepseek.com/v1/models' -Headers $headers -TimeoutSec 25
        $ids = @($m.data | ForEach-Object { $_.id })
        Ok ("Модели: " + ($ids -join ', '))
    } catch {
        Fail ("Каталог моделей не открылся: " + $_.Exception.Message)
    }

    $now = (Get-Date).ToUniversalTime()
    $h = [int]$now.Hour
    $dow = [int]$now.DayOfWeek
    $isPeak = ($dow -ge 1 -and $dow -le 5) -and ((($h -ge 1) -and ($h -lt 4)) -or (($h -ge 6) -and ($h -lt 10)))
    if ($isPeak) {
        Warn "Сейчас PEAK: input $0.30 / cache $0.006 / output $1.20 за M"
    } else {
        Ok "Сейчас OFF-PEAK: input $0.15 / cache $0.003 / output $0.60 за M"
    }
    Ok "Peak-окно: 01:00-04:00 и 06:00-10:00 UTC, Пн-Пт (04:00-07:00 и 09:00-13:00 МСК)"
} else {
    Warn "Пропускаем: нет ключа"
}

# --- 5. Конфиги -------------------------------------------------------------
Section "5. Конфиги"
$home_ = $env:USERPROFILE
$checks = @(
    @{ p = Join-Path $home_ '.codex\config.toml';      n = 'Codex CLI' },
    @{ p = Join-Path $home_ '.aider.conf.yml';          n = 'Aider' },
    @{ p = Join-Path $home_ '.continue\config.yaml';    n = 'Continue' }
)
foreach ($c in $checks) {
    if (Test-Path $c.p) { Ok ($c.n + ": " + $c.p) }
    else { Warn ($c.n + ": не найден " + $c.p) }
}

Write-Host "`nГотово.`n" -ForegroundColor Cyan
