#Requires -Version 7
# Runs the gates in gates.json in parallel and prints one line for each.
param([Parameter(ValueFromRemainingArguments)][string[]]$Gate)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$config = Get-Content "$PSScriptRoot/gates.json" -Raw | ConvertFrom-Json -AsHashtable
$logs = Join-Path $root '.superpowers/verify'
New-Item -ItemType Directory -Force $logs | Out-Null

if (-not $config.gates.Count) { Write-Host 'FAIL  no gates are defined in tools/dev/gates.json'; exit 1 }
# Every project gets this one, listed or not.
$config.gates['actions'] = './tools/dev/check-actions.ps1'
$names = $Gate ? $Gate : @($config.gates.Keys | Sort-Object)
$unknown = $names | Where-Object { -not $config.gates.ContainsKey($_) }
if ($unknown) { Write-Host "Unknown gate: $($unknown -join ', '). Known: $(@($config.gates.Keys | Sort-Object) -join ', ')"; exit 2 }

$run = {
    param($name, $command, $root, $logs)
    $log = Join-Path $logs "$name.log"
    $clock = [Diagnostics.Stopwatch]::StartNew()
    Push-Location $root
    # $? catches a command that cannot start; the exit code catches the rest.
    pwsh -NoProfile -Command "`$ErrorActionPreference = 'Stop'; $command; exit `$LASTEXITCODE" *> $log
    $code = $LASTEXITCODE
    Pop-Location
    [pscustomobject]@{ Name = $name; Code = $code; Log = $log; Seconds = [int]$clock.Elapsed.TotalSeconds }
}

if ($config.setup) {
    $setup = & $run 'setup' $config.setup $root $logs
    if ($setup.Code -ne 0) {
        Write-Host "FAIL  setup ($($setup.Seconds)s)  $($setup.Log)"
        Get-Content $setup.Log -Tail 20
        exit 1
    }
}

$body = $run.ToString()
$results = $names | ForEach-Object -ThrottleLimit 4 -Parallel {
    & ([scriptblock]::Create($using:body)) $_ ($using:config).gates[$_] $using:root $using:logs
}
foreach ($r in $results | Sort-Object Name) {
    Write-Host "$($r.Code -eq 0 ? 'PASS' : 'FAIL')  $($r.Name) ($($r.Seconds)s)$($r.Code -eq 0 ? '' : "  $($r.Log)")"
    if ($r.Code -ne 0) { Get-Content $r.Log -Tail 20 }
    # A gate can pass without having tested everything.
    else { Select-String -Path $r.Log -Pattern '^SKIP' | ForEach-Object { Write-Host "      $($_.Line)" } }
}
exit (@($results | Where-Object Code -ne 0).Count -gt 0 ? 1 : 0)
