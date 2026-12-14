function Test-IsAdministrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Start-ElevatedProcess {
    $scriptPath = $script:SelfPath
    if ([string]::IsNullOrWhiteSpace($scriptPath)) {
        try { $scriptPath = $MyInvocation.MyCommand.Path } catch { $scriptPath = $null }
    }
    if ([string]::IsNullOrWhiteSpace($scriptPath) -or -not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
        return $false
    }
    $arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $scriptPath
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList $arguments -Verb RunAs -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}

