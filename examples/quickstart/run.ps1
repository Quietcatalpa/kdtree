$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$expectedPath = Join-Path $PSScriptRoot 'expected_output.txt'
$requestPath = Join-Path $PSScriptRoot 'request.txt'
$request = (Get-Content -LiteralPath $requestPath -Raw).Trim() -split '\s+'
$actualPath = [System.IO.Path]::GetTempFileName()

try {
    $moon = Start-Process -FilePath moon -ArgumentList (@('run', 'cmd/main', '--') + $request) `
        -WorkingDirectory $repoRoot -NoNewWindow -Wait -PassThru -RedirectStandardOutput $actualPath
    if ($moon.ExitCode -ne 0) {
        Get-Content -LiteralPath $actualPath
        [Console]::Error.WriteLine("moon exited with code $($moon.ExitCode)")
        exit $moon.ExitCode
    }

    $expected = [System.IO.File]::ReadAllText($expectedPath).Replace("`r`n", "`n")
    $actual = [System.IO.File]::ReadAllText($actualPath).Replace("`r`n", "`n")
    if ([string]::Equals($expected, $actual, [StringComparison]::Ordinal)) {
        Write-Output 'OK: output matches expected_output.txt'
        exit 0
    }

    Write-Output 'Output differs (<= expected, => actual):'
    Compare-Object -ReferenceObject ($expected -split "`n") -DifferenceObject ($actual -split "`n") `
        -CaseSensitive -SyncWindow 0 | Format-Table -AutoSize
    exit 1
} finally {
    Remove-Item -LiteralPath $actualPath
}
