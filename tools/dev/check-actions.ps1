#Requires -Version 7
# Fails when a workflow uses a GitHub Action that is not at its newest release.
# Asks GitHub each time, so it needs a connection, and fails without one.
param(
    # What to read: the folder, or with one of these the staged files or a commit.
    [switch]$Staged,
    [string]$Commit,
    [string]$Root = "$PSScriptRoot/../.."
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = (Resolve-Path $Root).Path
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
# Never stop to ask for a password: a repository that needs one is a failure.
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'

function Invoke-Git {
    $output = git -C $root -c core.quotePath=false @args
    if ($LASTEXITCODE -ne 0) { throw "git $args failed." }
    $output
}
function Get-Line([string]$File) {
    if ($Commit) { Invoke-Git show "${Commit}:$File" }
    elseif ($Staged) { Invoke-Git show ":$File" }
    else { Get-Content -LiteralPath (Join-Path $root $File) }
}

$files = if ($Commit) { Invoke-Git ls-tree -r --name-only --full-tree $Commit }
elseif ($Staged) { Invoke-Git ls-files }
else { Invoke-Git ls-files --cached --others --exclude-standard }
$files = @($files | Where-Object { $_ -match '^\.github/workflows/[^/]+\.ya?ml$|(^|/)action\.ya?ml$' } | Sort-Object -Unique)
# Git still lists a file that was deleted but not yet committed.
if (-not $Commit -and -not $Staged) { $files = @($files | Where-Object { Test-Path -LiteralPath (Join-Path $root $_) }) }

# The value of every 'uses' key in a workflow, with its line number. Text in quotes,
# comments and scripts is not a key. A value this cannot read comes back as it is,
# and is refused below, so nothing is missed in silence.
$token = [regex]'(?<=^|[\s,:\[{])"(?:\\.|[^"\\])*"|(?<=^|[\s,:\[{])''(?:''''|[^''])*''|(?<=^|\s)#.*|[^\s,\[\]{}]+|[,\[\]{}]'
function Get-Use([string[]]$Lines) {
    $textBelow = -1
    $anchors = @()
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $line = $Lines[$i].TrimEnd()
        if (-not $line) { continue }
        # The lines of a script are indented deeper than the key that starts it.
        if ($textBelow -ge 0 -and $line.Length - $line.TrimStart().Length -gt $textBelow) { continue }
        $textBelow = -1
        $words = @($token.Matches($line).Value | Where-Object { $_ -notmatch '^#' })
        for ($w = 0; $w -lt $words.Count; $w++) {
            $before = $w ? $words[$w - 1] : ''
            if ($before -and $before -notmatch '^([-?,\[{]|[&!].*)$') { continue }
            if ($words[$w] -cmatch '^(uses|"uses"|''uses''):?$') {
                $rest = @($words | Select-Object -Skip ($w + 1))
                $colon = $words[$w].EndsWith(':')
                if (-not $colon -and $rest -and $rest[0].StartsWith(':')) {
                    $colon = $true
                    $rest = @($rest[0].Substring(1)) + @($rest | Select-Object -Skip 1) | Where-Object { $_ }
                }
                if (-not $colon -and $before -ne '?') { continue }
                $anchor = @($rest)[0] -match '^&(.+)$' ? $Matches[1] : ''
                $value = @($rest)[$anchor ? 1 : 0]
                if (-not $value -or $value -match '^[|>][-+0-9]*$') {
                    # The value is on the next line that has one, if that is indented deeper.
                    $column = [regex]::Match($line, '^\s*(?:-\s+)*').Length
                    $below = $Lines | Select-Object -Skip ($i + 1) | Where-Object { $_ -match '^\s*[^\s#]' } | Select-Object -First 1
                    if ($below -and $below.Length - $below.TrimStart().Length -gt $column) { $value = $token.Match($below).Value }
                }
                if ($anchor) { $anchors += $anchor }
                # What an alias repeats was checked where it was named.
                if ("$value" -match '^\*(.+)$' -and $anchors -ccontains $Matches[1]) { continue }
                [pscustomobject]@{ Line = $i + 1; Value = "$value".Trim('"', "'") }
            }
        }
        if ($words.Count -and $words[-1] -match '^[|>][-+0-9]*$') {
            $key = [regex]::Match($line, '^\s*(?:-\s+)*').Length
            # '- |' has no key of its own, so the dash counts.
            $textBelow = $key -eq $line.LastIndexOf($words[-1]) ? $line.LastIndexOf('-', $key - 1) : $key
        }
    }
}

$uses = @(foreach ($file in $files) {
    foreach ($use in Get-Use @(Get-Line $file)) {
        if ($use.Value -match '^(\./|\$/|docker://)') { continue }
        $known = $use.Value -match '^(?<repo>[\w.-]+/[\w.-]+)(/[^@]*)?@(?<ref>.+)$'
        [pscustomobject]@{ Where = "${file}:$($use.Line)"; Value = $use.Value; Repo = $known ? $Matches.repo : ''; Ref = $known ? $Matches.ref : '' }
    }
})

$releases = @{}
$uses.Repo | Where-Object { $_ } | Sort-Object -Unique | ForEach-Object -ThrottleLimit 8 -Parallel {
    $output = git -C $using:root -c http.lowSpeedLimit=1 -c http.lowSpeedTime=20 ls-remote --tags --heads "https://github.com/$_" 2>&1
    [pscustomobject]@{ Repo = $_; Ok = $LASTEXITCODE -eq 0; Output = @($output | ForEach-Object { "$_" }) }
} | ForEach-Object {
    $release = @{ Ok = $_.Ok; Error = $_.Output -join ' '; Tags = [Collections.Hashtable]::new([StringComparer]::Ordinal); Heads = [Collections.Hashtable]::new([StringComparer]::Ordinal) }
    foreach ($line in $_.Output) {
        if ($line -match '^([0-9a-f]{40,64})\trefs/heads/(.+)$') { $release.Heads[$Matches[2]] = $Matches[1] }
        # An annotated tag is listed twice; the line ending in ^{} has its commit.
        elseif ($line -match '^([0-9a-f]{40,64})\trefs/tags/(.+)\^\{\}$') { $release.Tags[$Matches[2]] = $Matches[1] }
        elseif ($line -match '^([0-9a-f]{40,64})\trefs/tags/(.+)$' -and -not $release.Tags.ContainsKey($Matches[2])) { $release.Tags[$Matches[2]] = $Matches[1] }
    }
    $releases[$_.Repo] = $release
}

# The numbers in a version tag, or nothing for a pre-release or any other tag.
function Get-Number([string]$Tag) { if ($Tag -match '^v?(\d{1,12}(?:\.\d{1,12}){0,3})$') { $Matches[1] -split '\.' } }
# Text that sorts in version order, using only the first $Count numbers.
function Get-Key([string]$Tag, [int]$Count = 4) {
    $numbers = @(Get-Number $Tag)
    (0..($Count - 1) | ForEach-Object { ($_ -lt $numbers.Count ? $numbers[$_] : '0').PadLeft(12, '0') }) -join '.'
}

# The highest and most exact version among some tags, such as v7.0.2 rather than v7.
function Get-Newest([string[]]$Tag) { $Tag | Where-Object { $_ -and (Get-Number $_) } | Sort-Object { Get-Key $_ }, Length | Select-Object -Last 1 }

$failed = $false
foreach ($use in $uses) {
    $problem = $note = $null
    $release = $releases[$use.Repo]
    if (-not $use.Repo) { $problem = 'is not in the form owner/name@version' }
    elseif (-not $release.Ok) { $problem = "could not be checked with GitHub: $($release.Error)" }
    else {
        # Without version tags, the branches named after versions are the versions.
        $versions = (Get-Newest $release.Tags.Keys) ? $release.Tags : $release.Heads
        $newest = Get-Newest $versions.Keys
        $exact = "$newest ($($versions[$newest ?? '']))"
        $isCommit = $use.Ref -match '^[0-9a-f]{40,64}$'
        $commit = $isCommit ? $use.Ref : ($release.Tags[$use.Ref] ?? $release.Heads[$use.Ref])
        # Some actions keep v7, or releases/v7, as a branch.
        $name = $release.Tags.ContainsKey($use.Ref) ? $use.Ref : ($use.Ref -replace '^releases?/')
        $sameCommit = Get-Newest @($versions.Keys | Where-Object { $versions[$_] -eq $commit })

        if (-not $commit) { $problem = "does not exist$($newest ? "; the newest is $newest" : '')" }
        elseif (-not $newest) { $note = 'belongs to an action that publishes no versions, so it cannot be checked' }
        elseif ($isCommit) {
            if (-not $sameCommit) { $problem = "is not a released version; the newest is $exact" }
            elseif ((Get-Key $sameCommit) -ne (Get-Key $newest)) { $problem = "is out of date; the newest is $exact" }
        }
        elseif (Get-Number $name) {
            # v7 only promises the major version, so compare no more than that.
            $count = @(Get-Number $name).Count
            if ([string]::CompareOrdinal((Get-Key $name $count), (Get-Key $newest $count)) -lt 0) { $problem = "is out of date; the newest is $newest" }
            elseif ($sameCommit -and [string]::CompareOrdinal((Get-Key $sameCommit), (Get-Key $newest)) -lt 0 -and $count -lt @(Get-Number $sameCommit).Count) {
                $problem = "still points at $sameCommit; use the newest, $newest"
            }
        }
        elseif ($name -match '^v?\d') { $problem = "is not a plain version; the newest is $newest" }
        else { $note = "is not named after a version, so it cannot be checked; the newest is $newest" }
    }
    if ($problem) { $failed = $true; Write-Host "FAIL  $($use.Where)  $($use.Value) $problem" }
    elseif ($note) { Write-Host "SKIP  $($use.Where)  $($use.Value) $note" }
}
exit ($failed ? 1 : 0)
