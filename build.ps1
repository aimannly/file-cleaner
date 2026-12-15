# Build the single-file Windows executable with PyInstaller.
param(
    [string]$Python = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $Python) {
    $Python = Join-Path $root ".venv\Scripts\python.exe"
}
if (Test-Path -LiteralPath $Python) {
    $PythonExe = (Resolve-Path -LiteralPath $Python).Path
}
else {
    $command = Get-Command $Python -CommandType Application -ErrorAction SilentlyContinue
    if (-not $command) {
        throw "Python not found: $Python. Create .venv and install '.[build]' first."
    }
    $PythonExe = $command.Source
}
$running = Get-Process -Name FileCleaner -ErrorAction SilentlyContinue
if ($running) {
    throw "Close FileCleaner.exe before building (process id: $($running.Id))."
}

Push-Location $root
try {
    & $PythonExe -m PyInstaller --version | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "PyInstaller is not installed. Run: $PythonExe -m pip install -e '.[build]'"
    }
    & $PythonExe -m PyInstaller --noconfirm --clean FileCleaner.spec
    if ($LASTEXITCODE -ne 0) {
        throw "PyInstaller failed with exit code $LASTEXITCODE"
    }
    $exe = Join-Path $root "dist\FileCleaner.exe"
    if (-not (Test-Path $exe)) {
        throw "Build finished but $exe is missing."
    }
    $size = [math]::Round((Get-Item $exe).Length / 1MB, 1)
    Write-Host "Built $exe ($size MB)"
}
finally {
    Pop-Location
}
