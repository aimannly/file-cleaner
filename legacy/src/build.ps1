# Assemble JunkCleaner.ps1 (WPF GUI edition) from parts.
[CmdletBinding()]
param(
    [string]$OutputPath = 'D:\project\file cleaner\JunkCleaner.ps1',
    [switch]$SkipParseCheck
)

$ErrorActionPreference = 'Stop'
$partsDir = Join-Path $PSScriptRoot 'parts'
$order = @(
    '00-header.ps1'
    '10-i18n.ps1'
    '11-gui-strings.ps1'
    '20-core.ps1'
    '30-bootstrap.ps1'
    '40-wpf.ps1'
    '45-wpf-dialogs.ps1'
    '50-ui.ps1'
    '60-execution.ps1'
    '70-main.ps1'
)

$builder = New-Object System.Text.StringBuilder
foreach ($name in $order) {
    $path = Join-Path $partsDir $name
    if (-not (Test-Path -LiteralPath $path)) { throw "Missing part: $name" }
    $text = [IO.File]::ReadAllText($path)
    $text = $text.TrimEnd() + "`r`n"
    [void]$builder.Append($text)
    [void]$builder.Append("`r`n")
}

$content = $builder.ToString()
$content = $content -replace "(?<!`r)`n", "`r`n"
$encoding = New-Object System.Text.UTF8Encoding($true)
[IO.File]::WriteAllText($OutputPath, $content, $encoding)

$bytes = [IO.File]::ReadAllBytes($OutputPath)
Write-Output ('Wrote: ' + $OutputPath)
Write-Output ('Bytes: ' + $bytes.Length)
Write-Output ('SHA256: ' + (Get-FileHash -LiteralPath $OutputPath -Algorithm SHA256).Hash)

if (-not $SkipParseCheck) {
    $tokens = $null
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($OutputPath, [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0) {
        foreach ($e in $errors) {
            Write-Output ('PARSE ERROR: line ' + $e.Extent.StartLineNumber + ': ' + $e.Message)
        }
        throw "Parse check failed with $($errors.Count) error(s)."
    }
    Write-Output 'Parse check: OK'
}
