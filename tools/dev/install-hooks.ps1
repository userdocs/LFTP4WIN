#Requires -Version 7
# Copies tools/dev/hooks into this clone's .git/hooks. Safe to run again.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$common = git -C $root rev-parse --path-format=absolute --git-common-dir
if ($LASTEXITCODE -ne 0) { throw "$root is not a Git repository." }
$target = Join-Path $common 'hooks'
New-Item -ItemType Directory -Force $target | Out-Null

foreach ($hook in Get-ChildItem "$PSScriptRoot/hooks" -File) {
    $dest = Join-Path $target $hook.Name
    if ((Test-Path $dest) -and (Get-FileHash $dest).Hash -ne (Get-FileHash $hook).Hash) {
        Copy-Item $dest "$dest.replaced" -Force
        Write-Host "Kept the previous $($hook.Name) as $dest.replaced"
    }
    Copy-Item $hook $dest -Force
    if (-not $IsWindows) { chmod +x $dest }
}

# A shared core.hooksPath hides .git/hooks unless its hooks call them.
$shared = git -C $root config --get --type=path core.hooksPath
if ($shared) {
    foreach ($hook in Get-ChildItem "$PSScriptRoot/hooks" -File) {
        $outer = Join-Path $shared $hook.Name
        if (-not (Test-Path $outer) -or -not (Select-String -Path $outer -SimpleMatch "hooks/$($hook.Name)" -Quiet)) {
            throw "core.hooksPath is $shared, and its $($hook.Name) does not run this repository's hook."
        }
    }
}
Write-Host "Hooks installed in $target"
