<#
  check-env.ps1 — проверка готовности VS Code + MiniMax.
  Запуск:  powershell -ExecutionPolicy Bypass -File check-env.ps1

  Ничего не меняет: только читает состояние и печатает отчёт + следующие шаги.
#>

$ErrorActionPreference = 'Continue'
$Global:OK = 0; $Global:WARN = 0; $Global:FAIL = 0

function Section($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "  [OK]    $m" -ForegroundColor Green;  $Global:OK++ }
function Warn($m) { Write-Host "  [!]     $m" -ForegroundColor Yellow; $Global:WARN++ }
function Fail($m) { Write-Host "  [FAIL]  $m" -ForegroundColor Red;    $Global:FAIL++ }

Write-Host "MiniMax + VS Code: проверка окружения" -ForegroundColor White

# --- 1. Инструменты ---------------------------------------------------------
Section "1. Базовые инструменты"

$code = Get-Command code -ErrorAction SilentlyContinue
if ($code) { Ok "VS Code CLI: $($code.Source)" } else { Warn "code в PATH нет (обычно: VS Code -> правый клик по иконке -> Install 'code' command in PATH)" }

$node = Get-Command node -ErrorAction SilentlyContinue
if ($node) {
    $ver = (& node --version) 2>$null
    Ok "Node.js: $ver"
} else { Warn "Node.js нет — нужен для Codex CLI, OpenCode, Aider и расширений" }

$git = Get-Command git -ErrorAction SilentlyContinue
if ($git) { Ok "git: $(& git --version)" } else { Fail "git нет — без него никуда" }

$uv = Get-Command uv -ErrorAction SilentlyContinue
if ($uv) { Ok "uv: $(& uv --version)  (нужен для Graphify)" } else { Warn "uv нет — для Graphify: https://docs.astral.sh/uv/getting-started/installation/" }

$py = Get-Command python -ErrorAction SilentlyContinue
if ($py) { Ok "python: $(& python --version 2>&1)" } else { Warn "python нет (нужен для Graphify: Python 3.10+)" }

# --- 2. Расширения VS Code -------------------------------------------------
Section "2. Расширения VS Code"
if ($code) {
    $installed = & code --list-extensions 2>$null
    $want = @(
        @{ id = 'saoudrizwan.claude-dev';      name = 'Cline' },
        @{ id = 'DenizhanDaklr.minimax-vscode'; name = 'MiniMax (coding) — модели в Copilot Chat' },
        @{ id = 'Hukilow.minimax-usage';        name = 'MiniMax Usage — квота в статус-баре' },
        @{ id = 'klarkxy.minimax-vscode-copilot'; name = 'Minimax VScode Copilot — расширенный' }
    )
    foreach ($w in $want) {
        if ($installed -contains $w.id) { Ok "$($w.name)  [$($w.id)]" }
        else { Warn "$($w.name) не установлен  ->  code --install-extension $($w.id)" }
    }
} else {
    Warn "Пропускаем проверку расширений: нет code CLI"
}

# --- 3. Ключ ---------------------------------------------------------------
Section "3. Ключ MiniMax"
$key = $env:MINIMAX_API_KEY
if (-not $key) { $key = $env:OPENAI_API_KEY }
if (-not $key) {
    Warn "MINIMAX_API_KEY / OPENAI_API_KEY в окружении не заданы"
    Warn "Ключ создаётся бесплатно: platform.minimax.io -> API-ключи (PAYG) или console/plan -> Plan Details (M Plan)"
} else {
    $masked = $key.Substring(0, [Math]::Min(6, $key.Length)) + '...' + $key.Substring([Math]::Max(0, $key.Length - 4))
    Ok "Ключ найден: $masked"
}

# --- 4. Проверка API -------------------------------------------------------
Section "4. Модель отвечает?"
if ($key) {
    $headers = @{ Authorization = "Bearer $key"; 'Content-Type' = 'application/json' }
    try {
        $models = Invoke-RestMethod -Uri 'https://api.minimax.io/v1/models' -Headers $headers -TimeoutSec 25
        $ids = @($models.data | ForEach-Object { $_.id })
        if ($ids.Count -gt 0) {
            Ok "Модели в каталоге: $($ids -join ', ')"
            if ($ids -contains 'MiniMax-M3.1-Flash') {
                Ok "MiniMax-M3.1-Flash доступна по этому ключу"
            } else {
                Warn "MiniMax-M3.1-Flash в каталоге НЕТ. Проверь модель: M2.5/M2.7 выведены из эксплуатации 18.11.2026"
            }
        } else { Warn "Каталог пуст" }
    } catch {
        Fail "Каталог моделей не открылся: $($_.Exception.Message)"
        Write-Host "  Частая причина — неверный регион base URL (нужен https://api.minimax.io/v1) или пустой баланс при PAYG." -ForegroundColor Yellow
    }
} else {
    Warn "Пропускаем: нет ключа в окружении"
}

# --- 5. Конфиги ------------------------------------------------------------
Section "5. Конфиги"
$home_ = $env:USERPROFILE
$checks = @(
    @{ path = "$home_\.codex\config.toml";            name = 'Codex CLI' },
    @{ path = "$home_\.continue\config.yaml";         name = 'Continue' },
    @{ path = "$home_\.continue\.env";                 name = 'Continue (.env с ключом)' },
    @{ path = "$home_\.aider.conf.yml";                name = 'Aider' }
)
foreach ($c in $checks) {
    if (Test-Path $c.path) { Ok "$($c.name): $($c.path)" }
    else { Warn "$($c.name): нет $($c.path)" }
}

# --- Итог ------------------------------------------------------------------
Write-Host ""
Write-Host "Итог: OK=$Global:OK  WARN=$Global:WARN  FAIL=$Global:FAIL" -ForegroundColor White
Write-Host ""
Write-Host "Следующие шаги:" -ForegroundColor White
Write-Host "  1) code --install-extension saoudrizwan.claude-dev"
Write-Host "  2) code --install-extension DenizhanDaklr.minimax-vscode"
Write-Host "  3) code --install-extension Hukilow.minimax-usage"
Write-Host "  4) В Cline: API Provider = OpenAI Compatible, Base URL = https://api.minimax.io/v1,"
Write-Host "     Model ID = MiniMax-M3.1-Flash, Context Window = 524288, Prompt Cache = true"
Write-Host "  5) powershell -ExecutionPolicy Bypass -File verify-model.ps1"
