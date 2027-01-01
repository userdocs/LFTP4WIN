# A trial for item 6, on GitHub only. It is taken out again.
param([string]$Work, [switch]$Plain)
$ErrorActionPreference = 'Continue'
if (-not $env:GITHUB_ACTIONS -and -not $Plain) { exit 0 }
$icacls = "$env:SystemRoot\System32\icacls.exe"

if ($Plain) {
  # As a user with no administrator rights.
  Start-Transcript -LiteralPath "$Work\plain.log" | Out-Null
  try {
    whoami.exe /groups | Select-String 'S-1-5-32-544|Mandatory' | ForEach-Object { "       $_" }
    "PowerShell $($PSVersionTable.PSVersion)"
    $old = (Get-ChildItem -LiteralPath $Work -Directory -Filter 'old*')[0].FullName + '\lftpsync.cmd'
    $new = (Get-ChildItem -LiteralPath $Work -Directory -Filter 'new*')[0].FullName + '\lftpsync.cmd'
    foreach ($schedule in 'DAILY', 'HOURLY', 'WEEKLY', 'MONTHLY', 'ONLOGON') {
      foreach ($way in 'module', 'com') {
        "-- $schedule, $way"
        $start = New-Object Diagnostics.ProcessStartInfo "$env:SystemRoot\System32\schtasks.exe", "/Create /SC $schedule /TN lftp4win-trial /TR `"\`"$old\`"`" /ST 20:00 /F"
        $start.UseShellExecute = $false; $start.RedirectStandardInput = $true; $start.RedirectStandardOutput = $true; $start.RedirectStandardError = $true
        $process = [Diagnostics.Process]::Start($start); $process.StandardInput.Close()
        $said = $process.StandardOutput.ReadToEnd() + $process.StandardError.ReadToEnd(); $process.WaitForExit()
        "create exit $($process.ExitCode): $($said.Trim())"
        if ($process.ExitCode) { continue }
        $before = (schtasks.exe /query /tn lftp4win-trial /xml) -join "`n"
        $clock = [Diagnostics.Stopwatch]::StartNew()
        try {
          if ($way -eq 'module') {
            $task = Get-ScheduledTask -TaskName lftp4win-trial -TaskPath '\' -ErrorAction Stop
            "execute [$($task.Actions[0].Execute)] arguments [$($task.Actions[0].Arguments)] old is [$old]"
            $task.Actions[0].Execute = '"' + $new + '"'
            $null = Set-ScheduledTask -InputObject $task -ErrorAction Stop
          } else {
            $service = New-Object -ComObject Schedule.Service
            $service.Connect()
            $folder = $service.GetFolder('\')
            $definition = $folder.GetTask('lftp4win-trial').Definition
            $action = $definition.Actions.Item(1)
            "path [$($action.Path)] arguments [$($action.Arguments)] same $($action.Path.Trim([char]34) -eq $old)"
            $action.Path = '"' + $new + '"'
            $null = $folder.RegisterTaskDefinition('lftp4win-trial', $definition, 4, $null, $null, $definition.Principal.LogonType)
          }
          'changed'
        } catch { "CHANGE FAILS: $($_.Exception.Message)" }
        'took {0:n1} s' -f $clock.Elapsed.TotalSeconds
        $after = (schtasks.exe /query /tn lftp4win-trial /xml) -join "`n"
        $strip = { param($x) $x -replace '<Command>[^<]*</Command>', '<Command/>' }
        "rest the same: $((& $strip $before) -ceq (& $strip $after))"
        [regex]::Match($after, '<Command>[^<]*</Command>').Value
        if ($schedule -eq 'DAILY' -and $way -eq 'module') { $before; '--- after'; $after }
      }
      if ($schedule -eq 'DAILY') {
        schtasks.exe /run /tn lftp4win-trial
        Start-Sleep -Seconds 8
        "the sync ran: $(Test-Path -LiteralPath "$Work\ran.txt")"
        if (Test-Path -LiteralPath "$Work\ran.txt") { Get-Content -LiteralPath "$Work\ran.txt" }
        schtasks.exe /query /tn lftp4win-trial /v /fo list | Select-String 'Last Result|Logon Mode|Run As|Status'
      }
    }
  } finally {
    schtasks.exe /delete /tn lftp4win-trial /f
    Stop-Transcript | Out-Null
    [IO.File]::WriteAllText("$Work\plain.done", 'x')
  }
  exit 0
}

$e = [char]0xE9
$Work = Join-Path $env:RUNNER_TEMP 'trial6'
$null = New-Item -ItemType Directory -Force -Path $Work
function Get-Own { param($Path) (New-Object Security.AccessControl.FileSecurity $Path, 'Access').AreAccessRulesProtected }
Write-Host '== links, long paths and files of another owner'
foreach ($switches in @('/l'), @()) {
  $tree = "$Work\tree"; $far = "$Work\far"
  $null = New-Item -ItemType Directory -Force -Path "$tree\sub", "$far\deep"
  [IO.File]::WriteAllText("$far\deep\file", 'x'); [IO.File]::WriteAllText("$far\single", 'x'); [IO.File]::WriteAllText("$tree\sub\file", 'x')
  $null = New-Item -ItemType Junction -Path "$tree\sub\junction" -Target "$far"
  $null = New-Item -ItemType SymbolicLink -Path "$tree\sub\dirlink" -Target "$far"
  $null = New-Item -ItemType SymbolicLink -Path "$tree\sub\filelink" -Target "$far\single"
  $long = "$tree\" + ((1..8 | ForEach-Object { 'n' * 40 }) -join '\')
  $null = [IO.Directory]::CreateDirectory("\\?\$long"); [IO.File]::WriteAllText("\\?\$long\file", 'x')
  foreach ($item in "$tree\sub\file", $far, "$far\deep", "$far\deep\file", "$far\single", "\\?\$long\file") { & $icacls $item /inheritance:d /q | Out-Null }
  & $icacls $tree /reset /t /c /q @switches | Out-Host
  Write-Host "switches [$switches] exit $LASTEXITCODE"
  foreach ($item in "$tree\sub\file", $far, "$far\deep", "$far\deep\file", "$far\single", "\\?\$long\file") { Write-Host ("  own permissions {0,-5} {1}" -f (Get-Own $item), $item.Replace($Work, '').Replace('n' * 40, 'n')) }
  foreach ($link in 'junction', 'dirlink') { [IO.Directory]::Delete("$tree\sub\$link") }
  [IO.File]::Delete("$tree\sub\filelink")
  [IO.Directory]::Delete("\\?\$tree", $true); [IO.Directory]::Delete($far, $true)
}
takeown.exe /? | Select-String -Pattern 'skipsl|/D ' -Context 0, 2 | Out-Host
Write-Host '== exFAT'
$vhd = "$Work\fat.vhdx"
"create vdisk file=`"$vhd`" maximum=200 type=expandable", "select vdisk file=`"$vhd`"", 'attach vdisk', 'create partition primary', 'format fs=exfat quick', 'assign letter=Q' | diskpart.exe | Select-Object -Last 4 | Out-Host
if (Test-Path 'Q:\') {
  $null = New-Item -ItemType Directory 'Q:\in\sub'; [IO.File]::WriteAllText('Q:\in\sub\file', 'x')
  & $icacls 'Q:\in' /reset /t /l /c /q | Out-Host
  Write-Host "exFAT: icacls exit $LASTEXITCODE"
  "select vdisk file=`"$vhd`"", 'detach vdisk' | diskpart.exe | Out-Null
}

Write-Host '== the task, as a user with no administrator rights'
foreach ($name in "old (2) [x] $e", "new (2) [x] $e") {
  $null = [IO.Directory]::CreateDirectory("$Work\$name")
  [IO.File]::WriteAllText("$Work\$name\lftpsync.cmd", "@echo from %~nx0 > `"$Work\ran.txt`"`r`n@echo in [%~dp0] >> `"$Work\ran.txt`"`r`n")
}
$shell = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$env:PSModulePath = [Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
runas.exe /trustlevel:0x20000 "$shell -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -Plain -Work $Work"
for ($i = 0; $i -lt 180 -and -not (Test-Path "$Work\plain.done"); $i++) { Start-Sleep 1 }
Write-Host "done after $i s"
if (Test-Path "$Work\plain.log") { Get-Content "$Work\plain.log" | ForEach-Object { Write-Host "  | $_" } }
exit 0
