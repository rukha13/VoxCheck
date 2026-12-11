<#
Start the VoxCheck demo on this laptop and open it in the browser.

  Easiest:  double-click "Start VoxCheck.bat" in the AI Project folder
  Or:       powershell -ExecutionPolicy Bypass -File scripts\start_demo.ps1
            powershell -ExecutionPolicy Bypass -File scripts\start_demo.ps1 -Port 5050   # another port

Checks Python, the packages, ffmpeg and the downloaded speech models first, and says what to do if something is
missing. Keep the window open while you use the app; press Ctrl+C or close the window to stop it.
#>
param(
    [int]$Port = 5000,
    [switch]$NoBrowser          # start without opening the browser (for testing)
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$url = "http://127.0.0.1:$Port"

function Say([string]$msg, [string]$color = "Gray") { Write-Host $msg -ForegroundColor $color }
function Fail([string]$msg) { Say ""; Say $msg Red; exit 1 }

Say ""
Say "VoxCheck - starting the demo" Cyan
Say "----------------------------" Cyan

# Already running on this port? Then just open it.
try {
    $h = Invoke-RestMethod "$url/health" -TimeoutSec 2
    if ($h.ok) {
        Say "VoxCheck is already running at $url" Green
        if (-not $NoBrowser) { Start-Process $url }
        exit 0
    }
} catch {}

# 1. Python
if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    Fail "Python was not found. Install Python 3.12 from https://www.python.org (tick 'Add python.exe to PATH'), then run this again."
}
Say ("[ok] " + (& python --version)) Green

# 2. Python packages (and the transformers version the models were tested with)
$ErrorActionPreference = "Continue"      # Windows PowerShell would treat a Python warning on stderr as a failure
$tv = & python -c "import flask, torch, librosa, soundfile, transformers; print(transformers.__version__)" 2>$null
$importOk = $LASTEXITCODE -eq 0
$ErrorActionPreference = "Stop"
if (-not $importOk) {
    Fail ("Some Python packages are missing. Install them once with:`n`n    cd `"$root`"`n    python -m pip install -r requirements.txt`n")
}
if ($tv -match '^([5-9]|\d{2,})\.') {
    Fail ("transformers $tv is installed, but VoxCheck needs a version below 5. Fix it once with:`n`n    python -m pip install `"transformers<5`"`n")
}
Say "[ok] Python packages (transformers $tv)" Green

# 3. ffmpeg (optional: without it, microphone recordings and wav / mp3 / ogg / flac still work)
$ff = (Get-Command ffmpeg -ErrorAction SilentlyContinue) -or (Test-Path (Join-Path $root "tools\ffmpeg\ffmpeg.exe"))
if ($ff) { Say "[ok] ffmpeg" Green }
else { Say "[!]  ffmpeg not found: m4a / webm uploads will not work (install: winget install Gyan.FFmpeg)" Yellow }

# 4. The three pretrained speech models (downloaded once, ~2.9 GB)
$hub = Join-Path $env:USERPROFILE ".cache\huggingface\hub"
$need = @("models--microsoft--wavlm-base-plus", "models--facebook--wav2vec2-xls-r-300m", "models--microsoft--wavlm-large")
$missing = @($need | Where-Object { -not (Test-Path (Join-Path $hub $_)) })
if ($missing.Count -eq 0) { Say "[ok] Speech models are downloaded" Green }
else { Say "[!]  First start: the speech models (~2.9 GB) will be downloaded now. This needs internet and takes a while." Yellow }

# 5. Start the app and wait until it can really analyse audio
$env:PYTHONIOENCODING = "utf-8"
$env:HF_HUB_DISABLE_SYMLINKS_WARNING = "1"
Say ""
Say "Loading the models (usually 10-60 seconds)..." Cyan
$app = Start-Process python -ArgumentList "app.py", "--port", "$Port" -PassThru -NoNewWindow
try {
    $ready = $false
    for ($i = 0; $i -lt 450; $i++) {                      # up to 15 minutes (a first start also downloads)
        Start-Sleep -Seconds 2
        if ($app.HasExited) { throw "VoxCheck stopped while starting - read the messages above." }
        try {
            $h = Invoke-RestMethod "$url/health" -TimeoutSec 3
            if ($h.ok) { $ready = $true; break }
            if ($h.error) { throw "VoxCheck started, but cannot analyse audio: $($h.error)" }
        } catch [System.Net.WebException] {}
    }
    if (-not $ready) { throw "VoxCheck did not become ready in time." }

    Say ""
    Say "==============================================================" Green
    Say "  VoxCheck is running:  $url" Green
    Say "  Keep this window open while you use it." Green
    Say "  To stop: press Ctrl+C here, or close this window." Green
    Say "==============================================================" Green
    Say ""
    if (-not $NoBrowser) { Start-Process $url }
    Wait-Process -Id $app.Id
}
catch {
    Say ""
    Say $_.Exception.Message Red
}
finally {
    if ($app -and -not $app.HasExited) { Stop-Process -Id $app.Id -Force -ErrorAction SilentlyContinue }
    Say "VoxCheck stopped."
}
