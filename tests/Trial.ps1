# A trial for item 7, on GitHub only. It is taken out again.
param([string]$Work, [switch]$Plain)
$ErrorActionPreference = 'Continue'
if (-not $env:GITHUB_ACTIONS -and -not $Plain) { exit 0 }
$system32 = "$env:SystemRoot\System32"

function Invoke-Said {
  param([string]$File, [string]$Arguments)
  $start = New-Object Diagnostics.ProcessStartInfo $File, $Arguments
  $start.UseShellExecute = $false; $start.RedirectStandardInput = $true; $start.RedirectStandardOutput = $true; $start.RedirectStandardError = $true
  $process = [Diagnostics.Process]::Start($start); $process.StandardInput.Close()
  $said = $process.StandardOutput.ReadToEnd() + $process.StandardError.ReadToEnd(); $process.WaitForExit()
  "exit $($process.ExitCode): $($said.Trim() -replace '\s+', ' ')"
}
function Show-Task {
  $xml = (& "$system32\schtasks.exe" /query /tn lftp4win-trial /xml 2>$null) -join "`n"
  if (-not $xml) { '  no task'; return }
  '  ' + (([regex]::Match($xml, '(?s)<Triggers>.*?</Triggers>').Value + [regex]::Match($xml, '(?s)<Principals>.*?</Principals>').Value + [regex]::Match($xml, '(?s)<Settings>.*?</Settings>').Value + [regex]::Match($xml, '(?s)<Actions.*?</Actions>').Value) -replace '\s*\n\s*', '')
  & "$system32\schtasks.exe" /delete /tn lftp4win-trial /f 2>&1 | ForEach-Object { "  $_" }
}
function Test-Logon {
  $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
  $command = (Get-ChildItem -LiteralPath $Work -Directory -Filter 'sync*')[0].FullName + '\lftpsync.cmd'
  "== ONLOGON as $($identity.Name), administrator: $((New-Object Security.Principal.WindowsPrincipal $identity).IsInRole(544)), PowerShell $($PSVersionTable.PSVersion)"
  $tr = "/TN lftp4win-trial /TR `"\`"$command\`"`" /F"
  foreach ($more in '/SC ONLOGON', "/SC ONLOGON /RU `"$($identity.Name)`"", "/SC ONLOGON /RU `"$($identity.Name)`" /IT", "/SC ONLOGON /RU `"$($identity.Name)`" /NP", '/SC DAILY /ST 20:00') {
    "-- schtasks $more"; '  ' + (Invoke-Said "$system32\schtasks.exe" "/Create $more $tr"); Show-Task
  }
  '-- xml'
  $name = [Security.SecurityElement]::Escape("`"$command`"")
  $name = [regex]::Replace($name, '[^\x00-\x7F]', { "&#$([int][char]$args[0].Value);" })
  $xml = "<?xml version=`"1.0`"?><Task version=`"1.2`" xmlns=`"http://schemas.microsoft.com/windows/2004/02/mit/task`"><Triggers><LogonTrigger><UserId>$($identity.User)</UserId></LogonTrigger></Triggers><Principals><Principal id=`"Author`"><UserId>$($identity.User)</UserId><LogonType>InteractiveToken</LogonType></Principal></Principals><Actions><Exec><Command>$name</Command></Exec></Actions></Task>"
  [IO.File]::WriteAllText("$Work\task.xml", $xml)
  '  ' + (Invoke-Said "$system32\schtasks.exe" "/Create /TN lftp4win-trial /XML `"$Work\task.xml`" /F"); Show-Task
  '-- com'
  try {
    $service = New-Object -ComObject Schedule.Service; $service.Connect()
    $definition = $service.NewTask(0)
    $trigger = $definition.Triggers.Create(9); $trigger.UserId = $identity.Name
    $definition.Actions.Create(0).Path = "`"$command`""
    $null = $service.GetFolder('\').RegisterTaskDefinition('lftp4win-trial', $definition, 6, $null, $null, 3)
    '  made'
  } catch { "  FAILS: $($_.Exception.Message)" }
  Show-Task
}
function Show-Program {
  param([string]$From)
  "== programs seen by $From, PowerShell $($PSVersionTable.PSVersion)"
  Get-CimInstance Win32_Process | Where-Object { $_.Name -like 'trial7*' } | Sort-Object ProcessId | ForEach-Object {
    $process = Get-Process -Id $_.ProcessId -ErrorAction SilentlyContinue
    $path = $_.ExecutablePath; $ours = $false; $up = $path
    while ($up) { if ([IO.File]::Exists([IO.Path]::Combine($up, 'marker.tmp'))) { $ours = $true; break }; $up = [IO.Path]::GetDirectoryName($up) }
    "  $($_.Name) $($_.ProcessId): cim [$path] process [$($process.Path)] marker $ours window $($process.MainWindowHandle) [$($process.MainWindowTitle)]"
  }
}

if ($Plain) {
  Start-Transcript -LiteralPath "$Work\plain.log" | Out-Null
  try {
    Test-Logon
    Show-Program 'a user with no administrator rights'
    Get-Process trial7-high -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill(); 'killed one of the administrator' } catch { "cannot kill: $($_.Exception.GetBaseException().Message)" } }
    $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('Software\trial7')
    "can read HKLM: $($null -ne $key)"
    try { $null = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('Software\trial7', $true); 'can write HKLM' } catch { "cannot write HKLM: $($_.Exception.GetBaseException().GetType().Name)" }
  } finally {
    Stop-Transcript | Out-Null
    [IO.File]::WriteAllText("$Work\plain.done", 'x')
  }
  exit 0
}

$Work = Join-Path $env:RUNNER_TEMP 'trial7'
$e = [char]0xE9
$install = "$Work\it's (2) [x] & $e"
$null = [IO.Directory]::CreateDirectory("$install\system\bin"), [IO.Directory]::CreateDirectory("$Work\sync (2) [x] & $e")
[IO.File]::WriteAllText("$Work\sync (2) [x] & $e\lftpsync.cmd", '@rem')
[IO.File]::WriteAllText("$install\system\marker.tmp", '')
Test-Logon | Out-Host

$source = @'
using System; using System.Windows.Forms;
public static class Trial {
  [STAThread] public static void Main(string[] args) {
    Form form = new Form(); form.Text = "trial7"; form.ShowInTaskbar = true;
    form.FormClosing += delegate(object s, FormClosingEventArgs e) { if (args.Length > 0) { e.Cancel = true; } };
    Application.Run(form);
  }
}
'@
[IO.File]::WriteAllText("$Work\trial.cs", $source)
& "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe "/out:$Work\window.exe" /r:System.Windows.Forms.dll "$Work\trial.cs" | Out-Host
foreach ($name in 'direct', 'junction', 'subst', 'high') { Copy-Item "$system32\ping.exe" "$install\system\bin\trial7-$name.exe" }
foreach ($name in 'closes', 'stays') { Copy-Item "$Work\window.exe" "$install\system\bin\trial7-$name.exe" }
$null = New-Item -ItemType Junction -Path "$Work\junction" -Target $install
subst.exe X: $install
function Start-Trial {
  param([string]$File, [string]$Arguments)
  $start = New-Object Diagnostics.ProcessStartInfo $File, $Arguments
  $start.UseShellExecute = $false; $start.CreateNoWindow = $true; $start.RedirectStandardOutput = $true
  [Diagnostics.Process]::Start($start)
}
$all = @(
  Start-Trial "$install\system\bin\trial7-direct.exe" '-n 300 127.0.0.1'
  Start-Trial "$install\system\bin\trial7-high.exe" '-n 300 127.0.0.1'
  Start-Trial "$Work\junction\system\bin\trial7-junction.exe" '-n 300 127.0.0.1'
  Start-Trial 'X:\system\bin\trial7-subst.exe' '-n 300 127.0.0.1'
  Start-Trial "$install\system\bin\trial7-closes.exe"
  Start-Trial "$install\system\bin\trial7-stays.exe" 'stay'
)
Start-Sleep -Seconds 4
Show-Program 'the administrator' | Out-Host
foreach ($process in $all[4], $all[5]) {
  $process.Refresh()
  "close main window of $($process.ProcessName): $($process.CloseMainWindow()), ended within 5 s: $($process.WaitForExit(5000))" | Out-Host
}
$null = New-Item -Path 'HKLM:\Software\trial7' -Force
$shell = "$system32\WindowsPowerShell\v1.0\powershell.exe"
$env:PSModulePath = [Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
runas.exe /trustlevel:0x20000 "$shell -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -Plain -Work $Work"
for ($i = 0; $i -lt 120 -and -not (Test-Path "$Work\plain.done"); $i++) { Start-Sleep 1 }
Write-Host "done after $i s"
if (Test-Path "$Work\plain.log") { Get-Content "$Work\plain.log" | ForEach-Object { Write-Host "  | $_" } }
subst.exe X: /d
$all | ForEach-Object { if (-not $_.HasExited) { $_.Kill() } }
Remove-Item 'HKLM:\Software\trial7'
exit 0
