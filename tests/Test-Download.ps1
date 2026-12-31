#Requires -Version 5.1
<#
.SYNOPSIS
  Checks that the installer refuses downloads that are not what they should be.
  Installs nothing.

.DESCRIPTION
  Takes the functions out of LFTP4WIN-installer.cmd without running it, and
  gives them servers with a wrong certificate and Cygwin setup programs that
  were changed. Needs the internet: badssl.com for the servers and cygwin.com
  for the setup program.

  The installer runs in Windows PowerShell and in PowerShell 7, so this script
  starts itself again in Windows PowerShell when PowerShell 7 runs it.

.PARAMETER InstallerPath
  The installer to test. Defaults to the one in this repository.
#>
[CmdletBinding()]
param([string]$InstallerPath = (Join-Path $PSScriptRoot '..\LFTP4WIN-installer.cmd'))

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Common.ps1') -TestTitle "Download test, PowerShell $($PSVersionTable.PSVersion.Major)"

Write-Host "== PowerShell $($PSVersionTable.PSVersion)"

$text = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $InstallerPath).ProviderPath)
$parsed = [Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$null)
$functions = $parsed.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $false)
. ([scriptblock]::Create(($functions.Extent.Text -join "`n")))
foreach ($name in 'PROXY_HOST', 'PROXY_PORT') { Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue }

$work = Join-Path ([IO.Path]::GetTempPath()) ('lftp4win-download-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $work | Out-Null

# Gives the message of what a script block throws, or nothing.
function Get-Refusal {
  param([scriptblock]$Do)
  try { $null = & $Do } catch { return "$($_.Exception.GetBaseException().Message)" }
}

# Gives whether the signature is good for the bytes.
function Test-Signed {
  param([byte[]]$Bytes, [byte[]]$Signature)
  $stream = New-Object IO.MemoryStream (, $Bytes)
  try { [bool](Test-CygwinSignature -File $stream -Signature $Signature) } catch { $false }
}

try {
  Write-Host ''
  Write-Host '== Servers'
  $target = Join-Path $work 'page'
  # Without this one, being offline would look like every server being refused.
  Test-That 'a good server is accepted' {
    Save-Download -Uri 'https://tls-v1-2.badssl.com:1012/' -Destination $target
    (Get-Item -LiteralPath $target).Length -gt 0
  }
  $servers = [ordered]@{
    'a certificate that has expired'     = 'https://expired.badssl.com/'
    'a certificate for another name'     = 'https://wrong.host.badssl.com/'
    'a certificate signed by itself'     = 'https://self-signed.badssl.com/'
    'TLS 1.1'                            = 'https://tls-v1-1.badssl.com:1011/'
    'a server that leads to HTTP'        = 'https://httpbin.org/redirect-to?url=http%3A%2F%2Fexample.com%2F'
    'a page that is not there'           = 'https://github.com/userdocs/LFTP4WIN-CORE/archive/no-such-branch.zip'
    'an address without HTTPS'           = 'http://example.com/'
    'a file, where it is not allowed'    = ([Uri]$InstallerPath).AbsoluteUri
  }
  foreach ($case in $servers.Keys) {
    # Not $name in the block: Test-That has one of its own.
    $address = $servers[$case]
    Test-That "refused: $case" {
      [IO.File]::WriteAllText($target, 'from before')
      (Get-Refusal { Save-Download -Uri $address -Destination $target }) -and -not (Test-Path -LiteralPath $target)
    }
  }
  Test-That 'a file is copied where it is allowed' {
    Save-Download -Uri ([Uri]$InstallerPath).AbsoluteUri -Destination $target -AllowFile
    (Get-Item -LiteralPath $target).Length -eq (Get-Item -LiteralPath $InstallerPath).Length
  }
  Test-That 'a download goes through the proxy' {
    $listener = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $proxy = [PowerShell]::Create().AddScript({
        param($listener)
        $client = $listener.AcceptTcpClient()
        (New-Object IO.StreamReader $client.GetStream()).ReadLine()
        $client.Dispose()
        # So that the attempts after the first end at once.
        $listener.Stop()
      }).AddArgument($listener)
    $waiting = $proxy.BeginInvoke()
    try {
      $env:PROXY_HOST = '127.0.0.1'
      $env:PROXY_PORT = $listener.LocalEndpoint.Port
      $refusal = Get-Refusal { Save-Download -Uri 'https://cygwin.com/' -Destination $target }
      # A download that went past the proxy leaves nobody to wait for.
      $refusal -and $waiting.AsyncWaitHandle.WaitOne(5000) -and "$($proxy.EndInvoke($waiting))" -like 'CONNECT cygwin.com:443 *'
    } finally {
      $listener.Stop()
      Remove-Item -LiteralPath Env:PROXY_HOST, Env:PROXY_PORT
    }
  }
  Test-That 'a redirect stays on HTTPS' {
    $from = [Uri]'https://github.com/a/b'
    (Get-NextAddress -From $from -Location 'https://codeload.github.com/x').AbsoluteUri -ceq 'https://codeload.github.com/x' -and
    (Get-NextAddress -From $from -Location '/c').AbsoluteUri -ceq 'https://github.com/c'
  }
  foreach ($to in 'http://github.com/a/b', 'file:///C:/Windows/win.ini', 'ftp://github.com/a', '//', '') {
    Test-That "refused: a redirect to '$to'" { Get-Refusal { Get-NextAddress -From 'https://github.com/a/b' -Location $to } }
  }

  Write-Host ''
  Write-Host "== The signature of Cygwin's setup"
  foreach ($file in 'setup-x86_64.exe', 'setup-x86_64.exe.sig', 'setup/setup-2.867.x86_64.exe', 'setup/setup-2.867.x86_64.exe.sig', 'setup/setup-2.913.x86_64.exe', 'setup/setup-2.913.x86_64.exe.sig') {
    Save-Download -Uri "https://cygwin.com/$file" -Destination (Join-Path $work (Split-Path $file -Leaf))
  }
  $exe = [IO.File]::ReadAllBytes("$work\setup-x86_64.exe")
  $signature = [IO.File]::ReadAllBytes("$work\setup-x86_64.exe.sig")
  $older = [IO.File]::ReadAllBytes("$work\setup-2.913.x86_64.exe")
  Test-That 'good: the setup program of today' { Test-Signed $exe $signature }
  Test-That 'good: 2.913, which has a second signature with an older key' { Test-Signed $older ([IO.File]::ReadAllBytes("$work\setup-2.913.x86_64.exe.sig")) }
  Test-That 'refused: 2.867, which has only the older key' {
    -not (Test-Signed ([IO.File]::ReadAllBytes("$work\setup-2.867.x86_64.exe")) ([IO.File]::ReadAllBytes("$work\setup-2.867.x86_64.exe.sig")))
  }
  Test-That 'refused: another version with the signature of this one' { -not (Test-Signed $older $signature) }
  Test-That 'refused: one bit changed in the program' {
    $changed = [byte[]]$exe.Clone()
    $changed[5000] = $changed[5000] -bxor 1
    -not (Test-Signed $changed $signature)
  }
  Test-That 'refused: something added to the program' { -not (Test-Signed ([byte[]]($exe + [byte]0)) $signature) }
  Test-That 'refused: a changed byte anywhere in the signature that counts' {
    # The two bytes with a hint of the hash, and the part that is not signed, do not count.
    $hashed = 256 * $signature[7] + $signature[8]
    $accepted = foreach ($at in @(3..(8 + $hashed)) + @(($signature.Length - 40)..($signature.Length - 1))) {
      $changed = [byte[]]$signature.Clone()
      $changed[$at] = $changed[$at] -bxor 1
      if (Test-Signed $exe $changed) { $at }
    }
    -not $accepted
  }
  foreach ($length in 0, 1, 3, 20, ($signature.Length - 1)) {
    Test-That "refused: the first $length bytes of the signature" { -not (Test-Signed $exe ([byte[]]($signature | Select-Object -First $length))) }
  }

  Write-Host ''
  Write-Host "== Getting Cygwin's setup"
  $setup = Get-CygwinSetup -Folder $work
  try {
    Test-That 'gives the program, open' { $setup.CanRead -and $setup.Name -eq "$work\setup-x86_64.exe" }
    Test-That 'cannot be written to while it is open' { Get-Refusal { [IO.File]::WriteAllText("$work\setup-x86_64.exe", 'x') } }
    Test-That 'cannot be put aside while it is open' { Get-Refusal { [IO.File]::Move("$work\setup-x86_64.exe", "$work\aside.exe") } }
  } finally {
    $setup.Dispose()
  }
  # In place of the download: a program that Cygwin did not sign, with the signature of the one it did.
  function Save-Download {
    param([Uri]$Uri, [string]$Destination)
    if ($Uri.AbsolutePath -like '*.sig') { [IO.File]::WriteAllBytes($Destination, $signature) } else { [IO.File]::Copy("$env:SystemRoot\System32\where.exe", $Destination, $true) }
  }
  Test-That 'refused: another program, and it is deleted' {
    (Get-Refusal { Get-CygwinSetup -Folder $work }) -match 'sign' -and -not (Test-Path -LiteralPath "$work\setup-x86_64.exe")
  }

  $failed = Complete-Checks
} finally {
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

if ($PSVersionTable.PSVersion.Major -gt 5) {
  Write-Host ''
  # PowerShell 7 leaves its own module path behind, which Windows PowerShell cannot use.
  $saved = $env:PSModulePath
  try {
    Remove-Item -LiteralPath Env:PSModulePath
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -InstallerPath $InstallerPath
    if ($LASTEXITCODE) { $failed++ }
  } finally {
    $env:PSModulePath = $saved
  }
}
exit [int]($failed -gt 0)
