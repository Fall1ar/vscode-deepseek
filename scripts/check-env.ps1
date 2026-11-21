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
Section "3. Ключ"
$key = $env:OPENROUTER_API_KEY
if ($key) {
    $masked = $key.Substring(0, [Math]::Min(10, $key.Length)) + '...' + $key.Substring([Math]::Max(0, $key.Length - 4))
    Ok ("OpenRouter: " + $masked)
} else {
    Warn "OPENROUTER_API_KEY не задан"
    Warn "Создай ключ: https://openrouter.ai/keys (поставь лимит, например 10 USD в месяц)"
}
$dkey = $env:DEEPSEEK_API_KEY
if ($dkey) {
    $masked = $dkey.Substring(0, [Math]::Min(6, $dkey.Length)) + '...' + $dkey.Substring([Math]::Max(0, $dkey.Length - 4))
    Ok ("DeepSeek (запасной путь): " + $masked)
} else {
    Warn "DEEPSEEK_API_KEY не задан (нужен только если пойдёшь напрямую, минуя OpenRouter)"
}

# --- 4. API -----------------------------------------------------------------
Section "4. Модели и цена"
if ($key) {
    $headers = @{ Authorization = "Bearer $key" }
    try {
        $m = Invoke-RestMethod -Uri 'https://openrouter.ai/api/v1/models' -Headers $headers -TimeoutSec 25
        $ids = @($m.data | ForEach-Object { $_.id } | Where-Object { $_ -like 'deepseek/*' })
        Ok ("DeepSeek-модели в каталоге: " + (($ids | Select-Object -First 8) -join ', '))
    } catch {
        Fail ("Каталог не открылся: " + $_.Exception.Message)
    }
    Ok "Актуальный самый дешёвый провайдер: scripts/or-price.sh (ключ не нужен)"
    try {
        $pre = Invoke-RestMethod -Uri 'https://openrouter.ai/api/v1/presets/deepseek-cheap' -Headers $headers -TimeoutSec 20
        Ok ("Пресет deepseek-cheap найден: " + ($pre.config.model) + " | provider " + ($pre.config.provider | ConvertTo-Json -Compress))
    } catch {
        Warn "Пресет deepseek-cheap НЕ создан — без него провайдера не зафиксировать."
        Warn "Создай: openrouter.ai/settings/presets/new (нужен management-ключ)"
    }
} else {
    Warn "Пропускаем проверку API: нет ключа"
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
