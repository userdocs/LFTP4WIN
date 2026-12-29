# Install Isolation Implementation Plan

> **Archived on 2026-12-29 and not followed. Do not execute this plan.** The work is now `docs/dev/BACKLOG.md`, run with the feature-dev plugin. See `../README.md`.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Keep an LFTP4WIN install to its own folder, prove it with the install test, and keep installs already in use working.

**Architecture:** The install test gains a before-and-after snapshot of everything outside the folder, plus checks of the inside. A second test proves that an install made by the old installer survives the new skeleton. The skeleton gains one start-up file that every entry point calls; it sets the environment and rewrites the mount table. Identity moves to `nsswitch.conf`, permissions are reset after Cygwin setup has run, and a helper removes the one registry value Cygwin always writes.

**Tech Stack:** Windows batch (`cmd`), bash under Cygwin, PowerShell 5.1-compatible test scripts run with `pwsh`, GitHub Actions on `windows-latest`.

**Spec:** `docs/superpowers/specs/2026-12-28-install-isolation-design.md`. Read it first. Section numbers below (for example "spec 7.3") refer to it.

## Global Constraints

- Two repositories: this one, and the skeleton at `../LFTP4WIN-CORE`. Both on `modernise`. Read `../LFTP4WIN-CORE/AGENTS.md` before changing the skeleton.
- Commit as `userdocs <16525024+userdocs@users.noreply.github.com>` only. No co-author trailer. Never `--no-verify`. Never push.
- When a task changes both repositories, commit the skeleton first, then this one.
- `*.cmd` files are CRLF. Every other new file is LF. The skeleton's `.gitattributes` is `* -text`, so a file is stored exactly as written.
- To change a generated file (`LFTP4WIN-updater.cmd`, `LFTP4WIN-terminal.cmd`, `system/portable-init.sh`), change the `echo` lines in `LFTP4WIN-installer.cmd`: `^` before `( ) | & < >`, `%%` for `%`. Then read the generated file in a kept install.
- An install already in use keeps its old launchers, updater and `portable-init.sh`. Every skeleton commit must work with them. From task 2 on, the `compat` gate checks this.
- No administrator rights. Double-clicking the installer must keep working.
- One install at a time. Never start an install test, or either repository's `install` or `compat` gate, while another is running.
- Never run `system/scripts/lftpsync.sh` or `help/remove usb.cmd` to probe an install.
- A new file in the skeleton is only installed by the test once it is added with `git add`.
- Paths in batch files: always `set "NAME=value"` with the quotes, and never expand a path inside a parenthesised block without quotes around it. A folder may be called `LFTP4WIN (2)`.
- While iterating, run `pwsh tests/Test-Install.ps1 -CorePath ../LFTP4WIN-CORE` (about five minutes; add `-Keep` to look at the result). Before each commit run `pwsh tools/dev/verify.ps1` here, wait for it to finish, then run it in the skeleton.
- After each task: tick its boxes here, update `docs/superpowers/STATUS.md` (finished task, one-line gate result, next task), and commit both with the task.
- Dispatch, from `CLAUDE.md`: every subagent runs on Fable at medium effort and on no other model. Tasks go to `lftp4win-implementer` and reviews to `lftp4win-reviewer`. Tasks 2, 3, 4 and 5 change what the two repositories expect of each other, so each of those gets its own review before the next task starts.

## Names fixed by this plan

| Thing | Name |
| :--- | :--- |
| Start-up file (skeleton) | `system/lftp4win-env.cmd` |
| Mount-table writer (skeleton) | `system/lftp4win-fstab.sh` |
| Identity file (skeleton) | `system/etc/nsswitch.conf` |
| Reset marker, inside an install | `system\.permissions-reset` |
| Removal script (skeleton) | `system/lftp4win-forget.ps1` |
| Removal helper (skeleton) | `help/remove traces.cmd` |
| Test helpers (here) | `tests/Common.ps1`, `tests/Isolation.ps1` |
| Test runner (here) | `tests/run-in-install.cmd` |
| Compatibility check (here) | `tests/Test-Compat.ps1`, gate name `compat` |

## Review Focus

Conditions the spec implies and a user is likely to meet. Each has a test in the task named.

1. **The folder is called `LFTP4WIN (2)` or has a space or accent in its name.** It starts and works. Task 6, the move test.
2. **A second install sits beside this one with a longer name** (`LFTP4WIN` and `LFTP4WIN2`). The removal script leaves the other one's programs and registry value alone. Task 7.
3. **LFTP4WIN is started while another of its windows is open.** The second start works, and the mount table file is whole afterwards. Task 4.
4. **It is started with none of the variables set**, as Task Scheduler does. Home is still the folder's `home`. Task 5.
5. **The permission reset runs once**, not at every start, or every start costs six seconds. Task 6.

Not covered, and recorded in `STATUS.md` in task 8: installing straight into a folder with a space in its name. The test's own notes say to avoid it, and nothing here tests it.

---

### Task 1: Snapshot of the outside, and stop setup writing the registry

**Files:**
- Create: `tests/Isolation.ps1`
- Modify: `tests/Test-Install.ps1`
- Modify: `LFTP4WIN-installer.cmd` (the setup call at lines 141-151, and the updater's at lines 378-388)

**Interfaces:**
- Produces, in `tests/Isolation.ps1` (dot-sourced, no side effects on load):
  - `Get-OutsideState` returns `[hashtable]` of string to string. Keys: `reg:<key path>\<value name>` for every value under `HKCU:\Software\Cygwin` and `HKLM:\SOFTWARE\Cygwin`, recursively; `env:user:<name>` from `HKCU:\Environment`; `env:machine:<name>` from `HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment`; `task:<task path><task name>` for every scheduled task; `lnk:<full path>` for every `*.lnk` under the user's and the common Desktop and Start Menu; `profile:<name>` for each name in spec 7.1's list that exists in `$env:USERPROFILE`, valued with its `LastWriteTimeUtc.Ticks`.
  - `Compare-OutsideState -Before <hashtable> -After <hashtable> -AllowedInstallRoots <string[]>` returns `[string[]]`, one readable line per key added, removed or changed. A key is allowed, and not reported, only when it was added, matches `reg:*\Installations\*`, and its value equals `\??\<root>` for one of the roots, compared without case.
  - `Remove-InstallationValues -InstallRoots <string[]>` deletes, in both hives, every `Installations` value whose data equals `\??\<root>`. Returns the number removed. A failure on `HKLM` is not an error.
- Produces, in `Test-Install.ps1`:
  - `$installRoots`, a list that starts as `"$InstallDir\system"`. Later tasks add to it.
  - `Invoke-InstalledBash -Script <path>` runs `bash -li <path>`. `Invoke-InstalledBash -Command <string>` writes the string to a temporary script file (UTF-8, no byte-order mark, LF) and runs `bash -l <that file>`, so that no quoting passes through a command line. Both return bash's output as an array of lines, set `$script:bashExit`, and set `[Console]::OutputEncoding` to UTF-8 for the call. The environment it sets is unchanged in this task.

- [ ] **Step 1: Record the baseline.** Before changing anything, run `pwsh tests/Test-Install.ps1 -CoreUrl https://github.com/userdocs/LFTP4WIN-CORE/archive/master.zip`. Expected: `49 of 49 checks passed`. Write the result in `STATUS.md` under "Open": it settles step 1 of spec section 10. If a check fails, record which, and carry on without fixing it.

- [ ] **Step 2: Write `tests/Isolation.ps1`** with the three functions above, and change `Invoke-InstalledBash` and its two existing callers to the new parameters.

- [ ] **Step 3: Write the failing checks in `Test-Install.ps1`.** Dot-source `Isolation.ps1`. Take `$before = Get-OutsideState` after the lock is held and before the installer is copied. Add this as the last block before the summary; every block a later task adds goes above it:

```powershell
Write-Host ''
Write-Host '== Nothing outside the folder'
$outside = @(Compare-OutsideState -Before $before -After (Get-OutsideState) -AllowedInstallRoots $installRoots)
$outside | ForEach-Object { Write-Host "  changed: $_" }
Test-That 'nothing outside the folder changed' { $outside.Count -eq 0 }
Test-That 'updater passes --no-write-registry' {
  (Get-Content -LiteralPath (Get-InstallPath 'LFTP4WIN-updater.cmd') -Raw) -match '--no-write-registry'
}
```

In the outer `finally`, before the lock is released, call `Remove-InstallationValues -InstallRoots $installRoots`, so the test leaves no value of its own.

- [ ] **Step 4: Run it and see it fail.**
Run: `pwsh tests/Test-Install.ps1 -CorePath ../LFTP4WIN-CORE`
Expected: both new checks FAIL. The changed lines name `reg:...\Cygwin\setup\rootdir`. If any other key is listed, stop and report it; do not add it to what is allowed.

- [ ] **Step 5: Add `--no-write-registry` to both setup calls.** In the installer's own call, as a new line after `--no-admin ^`. In the updater's `:run_cygwin_update`, as a new `echo     --no-write-registry ^^` line after the `--no-admin ^^` line.

- [ ] **Step 6: Confirm the option against the program itself.** In a scratch folder outside both repositories, download `https://cygwin.org/setup-x86_64.exe` and run `cmd /c "setup-x86_64.exe --no-admin --help > help.txt 2>&1"`, stopping it after 30 seconds if it has not ended. Expected: `help.txt` lists `--no-write-registry`. If the file is empty, say so in the task report; step 7 is then the proof.

- [ ] **Step 7: Run it and see it pass.**
Run: `pwsh tests/Test-Install.ps1 -CorePath ../LFTP4WIN-CORE`
Expected: every check passes, 51 in all.

- [ ] **Step 8: Gates, then commit.**

```powershell
git add -- tests/Isolation.ps1 tests/Test-Install.ps1 LFTP4WIN-installer.cmd docs/superpowers
git commit -m "test: fail when an install changes anything outside its folder"
```

---

### Task 2: The compatibility check

Built before any skeleton change, so that every later skeleton commit is checked against an install made by the old installer.

**Files:**
- Create: `tests/Common.ps1`, `tests/Test-Compat.ps1`
- Modify: `tests/Test-Install.ps1`, `tools/dev/gates.json`, `../LFTP4WIN-CORE/tools/dev/gates.json`, `.github/workflows/test-install.yml`, `../LFTP4WIN-CORE/.github/workflows/test-install.yml`

**Interfaces:**
- Produces, in `tests/Common.ps1`, moved out of `Test-Install.ps1` with behaviour unchanged:
  - `Enter-InstallTestLock -TimeoutMinutes <int>` returns the open `[IO.FileStream]`, or prints the existing message and exits 3.
  - `New-CoreArchive -CorePath <string> -Destination <string>` writes the zip with the `LFTP4WIN-CORE-master/` prefix and returns its `file:///` URL.
  - `Test-That -Name <string> -Condition <scriptblock>` and `Complete-Checks -Title <string>`, which prints the summary, writes the step summary on GitHub, and returns the number of failed checks.
- Produces `tests/Test-Compat.ps1 -CorePath <string> [-InstallDir <string>] [-Keep] [-LockTimeoutMinutes <int>]`, exit codes 0, 1 and 3 as `Test-Install.ps1`.
- Produces, inside `Test-Compat.ps1`: `Invoke-OldLauncherBash -Script <path>` and `-Command <string>`, the same as task 1's `Invoke-InstalledBash` but with the old launcher's environment: `LFTP4WIN_BASE`, `LFTP4WIN_ROOT`, `PATH`, `USERNAME=LFTP4WIN`, `HOME`, `GROUP=None`, `GRP` empty, `SHELL=/bin/bash`.
- Fixed values in `Test-Compat.ps1`: old installer commit `acb97f07033fc08a404cd58c283f54fd322e9421`, old skeleton commit `6138e2892d77f59042fbf4812b3f3425644d50bc`.

What `Test-Compat.ps1` does, in order:

1. Takes the lock. Saves the `rootdir` values under `HKCU:\Software\Cygwin\setup`, because the old installer overwrites them, and puts them back at the end. Removes its own `Installations` values at the end.
2. Downloads `https://raw.githubusercontent.com/userdocs/LFTP4WIN/<old installer commit>/LFTP4WIN-installer.cmd` into the install folder. As bytes, so the line endings survive, replaces every `LFTP4WIN-CORE/archive/master.zip` with `LFTP4WIN-CORE/archive/<old skeleton commit>.zip`.
3. Runs it with `cmd /d /c ".\LFTP4WIN-installer.cmd < nul"`. The redirect makes its closing `timeout /T 60` return at once.
4. Starts it the old way: `Invoke-OldLauncherBash -Script system\portable-init.sh`.
5. Updates the skeleton as the old `portable-init.sh` does: through `Invoke-OldLauncherBash -Command`, `bsdtar -X /.core-update-excludes -xmf <local skeleton zip> --strip-components=1 -C <install folder>`, with both paths given through `cygpath`.
6. Starts it the old way again.

- [ ] **Step 1: Move the helpers into `tests/Common.ps1`** and make `Test-Install.ps1` use them. Run `pwsh tests/Test-Install.ps1 -CorePath ../LFTP4WIN-CORE` and `pwsh tests/Test-Lock.ps1`. Expected: both pass as before.

- [ ] **Step 2: Write `tests/Test-Compat.ps1`** with the six stages and these checks. `$homeOld` is the one line printed by `cygpath -w "$(getent passwd "$(id -un)" | cut -d: -f6)"`.

```powershell
Test-That 'old installer exits 0' { $installExit -eq 0 }
Test-That 'old first start exits 0' { $firstExit -eq 0 }
Test-That 'update unpacks' { $updateExit -eq 0 }
Test-That 'old start exits 0 after the update' { $secondExit -eq 0 }
Test-That 'lftp runs from the old launcher''s environment' { $lftpExit -eq 0 -and $lftpVersion -match 'LFTP' }
Test-That 'the account''s home is still the folder''s home' { $homeOld -eq "$InstallDir\home" }
```

- [ ] **Step 3: Run it.**
Run: `pwsh tests/Test-Compat.ps1 -CorePath ../LFTP4WIN-CORE`
Expected: `6 of 6 checks passed`. This guard passes on today's skeleton; its failing case arrives in task 4, which adds two checks that fail first.

- [ ] **Step 4: Add the gate.** In `tools/dev/gates.json`: `"compat": "./tests/Test-Compat.ps1 -CorePath ../LFTP4WIN-CORE"`. In the skeleton's: `"compat": "../LFTP4WIN/tests/Test-Compat.ps1 -CorePath ."`.

- [ ] **Step 5: Add it to both workflows.** Before editing, read the current `docs.github.com` page for workflow syntax, as `AGENTS.md` rule 6 requires. In each `test-install.yml`, add a step after "Install and check" named "Check an older install still works" that runs `./installer/tests/Test-Compat.ps1 -CorePath core`, and raise `timeout-minutes` from 30 to 45. Run `pwsh tools/dev/check-actions.ps1` in each repository.

- [ ] **Step 6: Gates in both repositories, then commit, skeleton first.**

```powershell
git -C ../LFTP4WIN-CORE add -- tools/dev/gates.json .github/workflows/test-install.yml
git -C ../LFTP4WIN-CORE commit -m "ci: check that an older install still works with this skeleton"
git add -- tests tools/dev/gates.json .github/workflows/test-install.yml docs/superpowers
git commit -m "test: an install made by the old installer survives the new skeleton"
```

---

### Task 3: Identity from `nsswitch.conf`

**Files:**
- Create: `../LFTP4WIN-CORE/system/etc/nsswitch.conf`
- Modify: `LFTP4WIN-installer.cmd` (lines 42-43, 83-86, 169-170, 201, 419-426, 476), `tests/Test-Install.ps1`

**Interfaces:**
- Consumes: `Invoke-InstalledBash -Command`, from task 1. Every launcher, old and new, sets `HOME`; `db_home: env` reads it.

- [ ] **Step 1: Write the failing checks.** Remove `passwd maps the user to LFTP4WIN`, `group file is not empty` and `passwd still maps the user to LFTP4WIN`. Add `system\etc\nsswitch.conf` to the skeleton file list. Add after the "First start" block:

```powershell
Write-Host ''
Write-Host '== Identity'
Test-That 'no passwd file' { -not (Test-Path -LiteralPath (Get-InstallPath 'system\etc\passwd')) }
Test-That 'no group file' { -not (Test-Path -LiteralPath (Get-InstallPath 'system\etc\group')) }
$who = @(Invoke-InstalledBash -Command 'id -un; cygpath -w "$(getent passwd "$(id -un)" | cut -d: -f6)"')
Test-That 'the user inside is the Windows account' { $who[0] -eq [Environment]::UserName }
Test-That 'the account''s home is the folder''s home' { $who[1] -eq "$InstallDir\home" }
```

- [ ] **Step 2: Run it and see it fail.**
Expected FAIL: the four identity checks and the missing skeleton file. The user inside is `LFTP4WIN`.

- [ ] **Step 3: Write `system/etc/nsswitch.conf`**, LF endings, and `git add` it:

```
# Cygwin takes the user and group from Windows. The home folder is the
# HOME that the launcher sets, so it follows the install folder.
passwd: db
group: db
db_home: env
db_shell: /bin/bash
```

- [ ] **Step 4: The installer.** Delete the `LFTP4WIN_USERNAME` setting and its comment (lines 42-43), the four `set` lines 83-86, and the `mkgroup` and `passwd` lines 169-170 with their comment. Delete the generated `set "USERNAME=...` line from the updater (201) and from the launcher (476). In the generated `portable-init.sh`, delete the lines from `## Map Current Windows User to root user` through the `echo "$USERNAME:...` line (419-426), keeping `unset HISTFILE`.

- [ ] **Step 5: Run both tests and see them pass.**
Run: `pwsh tests/Test-Install.ps1 -CorePath ../LFTP4WIN-CORE`, then `pwsh tests/Test-Compat.ps1 -CorePath ../LFTP4WIN-CORE`
Expected: every check passes in both. The second proves an old install, which still writes `passwd` at every start, keeps its home.

- [ ] **Step 6: Gates in both repositories, then commit, skeleton first.**

```powershell
git -C ../LFTP4WIN-CORE add -- system/etc/nsswitch.conf
git -C ../LFTP4WIN-CORE commit -m "feat: take the user and group from Windows"
git add -- LFTP4WIN-installer.cmd tests docs/superpowers
git commit -m "feat: stop writing passwd and group"
```

---

### Task 4: The start-up file, in the skeleton

**Files:**
- Create: `../LFTP4WIN-CORE/system/lftp4win-env.cmd`, `../LFTP4WIN-CORE/system/lftp4win-fstab.sh`
- Modify: `../LFTP4WIN-CORE/Double Click Me - WinSCP Startup.cmd`, `../LFTP4WIN-CORE/automation/1 - Optional - lftpsync settings tester.cmd`, `../LFTP4WIN-CORE/automation/2 - Optional - lftpsync settings debugging.cmd`, `../LFTP4WIN-CORE/system/scripts/lftpsync.cmd`, `../LFTP4WIN-CORE/help/start - vscode.cmd`
- Create: `tests/run-in-install.cmd`
- Modify: `tests/Test-Install.ps1`, `tests/Test-Compat.ps1`

**Interfaces:**
- Produces `system/lftp4win-env.cmd`, used as `call "<root>\lftp4win-env.cmd"`. No `setlocal`, no output, leaves no helper variables behind, ends with `exit /b 0`. After the call:
  - `LFTP4WIN_ROOT` is the folder the file is in, with no trailing backslash. `LFTP4WIN_BASE` is its parent, with a trailing backslash.
  - `PATH=%LFTP4WIN_ROOT%\bin`, `HOME=%LFTP4WIN_BASE%home`, `SHELL=/bin/bash`, `CYGWIN=winsymlinks:sys`. `SHELL` stays because `winscp_terminal.WinSCPextension.sh` and `winscp_terminal_quick.WinSCPextension.sh` run `"${SHELL}"`.
  - `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_CACHE_HOME`, `LFTP_HOME`, `CURL_HOME`, `BASH_ENV` and `ENV` are not defined.
  - `USERNAME`, `GROUP` and `GRP` are not touched.
  - `system\etc\fstab` has been rewritten, in two steps: first `cmd` writes the one line `none /cygdrive cygdrive binary,noacl,posix=0,sparse,user 0 0` over the file, then it runs `"%LFTP4WIN_ROOT%\bin\bash.exe" "%LFTP4WIN_ROOT%\lftp4win-fstab.sh"`. If that second step fails the one-line table stays, which Cygwin accepts. The first step is what makes a moved folder safe: a root line naming the old place must be gone before any Cygwin program runs.
- Produces `tests/run-in-install.cmd <InstallDir> <-l or -li> <script file>`: calls the install's `system\lftp4win-env.cmd`, exits 9 if that file is missing, then runs `"%LFTP4WIN_ROOT%\bin\bash.exe"` with the two remaining arguments and exits with its exit code. Only paths pass through it, never a bash command.
- Changes `Invoke-InstalledBash` in `Test-Install.ps1` to run through `run-in-install.cmd`, setting no environment of its own. Same parameters and results as task 1.

- [ ] **Step 1: Write the failing checks.** Change `Invoke-InstalledBash` as above. Add to the skeleton file list: `system\lftp4win-env.cmd`, `system\lftp4win-fstab.sh`. Add after the "Identity" block:

```powershell
Write-Host ''
Write-Host '== Start-up'
$mount = (Invoke-InstalledBash -Command 'mount') -join "`n"
Test-That 'root is mounted noacl' { $mount -match ' on / type \S+ \(binary,noacl\)' }
Test-That 'fstab has unix line endings' {
  [IO.File]::ReadAllBytes((Get-InstallPath 'system\etc\fstab')) -notcontains 13
}
$inside = (Invoke-InstalledBash -Command 'echo "PATH=$PATH"; echo "TMP=$TMP"; echo "CYGWIN=$CYGWIN"') -join "`n"
Test-That 'PATH inside has no /cygdrive entry' { $inside -match 'PATH=' -and $inside -notmatch 'PATH=.*/cygdrive' }
Test-That 'TMP inside is /tmp' { $inside -match '(?m)^TMP=/tmp$' }
Test-That 'CYGWIN is winsymlinks:sys' { $inside -match '(?m)^CYGWIN=winsymlinks:sys$' }
```

Add the entry-point check. `$generated` is `'LFTP4WIN-terminal.cmd', 'LFTP4WIN-updater.cmd'`; task 5 empties it.

```powershell
$starts = '(?i)\\bin\\|mintty|ConEmu64\.exe|WinSCP\.exe|code\.exe|VSCodium\.exe'
$entryPoints = Get-ChildItem -LiteralPath $InstallDir -Recurse -Filter *.cmd |
  Where-Object { $_.FullName -notlike "$InstallDir\system\applications\*" } |
  Where-Object { $_.Name -notin (@('LFTP4WIN-installer.cmd', 'lftp4win-env.cmd') + $generated) }
foreach ($file in $entryPoints) {
  $lines = Get-Content -LiteralPath $file.FullName | Where-Object { $_ -notmatch '^\s*(::|rem |taskkill )' }
  if ($lines -match $starts) {
    Test-That "calls the start-up file: $($file.FullName.Substring($InstallDir.Length + 1))" { $lines -match 'lftp4win-env\.cmd' }
  }
}
```

Add the second-window check (Review Focus 3). `$sleepScript` is a temporary script file whose one line is `sleep 20`:

```powershell
$other = Start-Process $env:ComSpec -PassThru -WindowStyle Hidden -ArgumentList '/d', '/c', "`"`"$PSScriptRoot\run-in-install.cmd`" `"$InstallDir`" -l `"$sleepScript`"`""
Start-Sleep -Seconds 3
$second = (Invoke-InstalledBash -Command 'lftp --version') -join "`n"
Test-That 'a second start works while the first is running' { $script:bashExit -eq 0 -and $second -match 'LFTP' }
Test-That 'fstab is whole after a second start' {
  @(Get-Content -LiteralPath (Get-InstallPath 'system\etc\fstab') | Where-Object { $_ -match '^\S+ / \S+ override,binary,noacl 0 0$' }).Count -eq 1
}
$other.WaitForExit(30000) | Out-Null
```

In `Test-Compat.ps1`, add two checks after the existing six. `$mountNew` and `$homeNew` come from `mount` and from the home command of task 2, run through `tests/run-in-install.cmd`:

```powershell
Test-That 'the new start-up file works on the updated install' { $mountNew -match ' on / type \S+ \(binary,noacl\)' }
Test-That 'home is the same through the new start-up file' { $homeNew -eq "$InstallDir\home" }
```

- [ ] **Step 2: Run both and see them fail.**
Expected in `Test-Install.ps1`: `portable-init.sh exits 0` FAILS with exit 9 (no start-up file), and the new checks fail. Expected in `Test-Compat.ps1`: the two new checks fail, the first six pass.

- [ ] **Step 3: Write `system/lftp4win-fstab.sh`**, LF endings, exactly:

```bash
#!/bin/bash
# Rewrites /etc/fstab for where this install is now.
# Run by lftp4win-env.cmd before anything else from Cygwin starts.
root="$(/usr/bin/cygpath -m /)"
printf '%s\n' \
  '# Written at every start by system/lftp4win-env.cmd. Do not edit.' \
  "${root// /\\040} / ntfs override,binary,noacl 0 0" \
  'none /cygdrive cygdrive binary,noacl,posix=0,sparse,user 0 0' > /etc/fstab
```

- [ ] **Step 4: Write `system/lftp4win-env.cmd`** to the interface above. Work out the two folders from `%~dp0` with `for %%i in ("%~dp0.") do set "LFTP4WIN_ROOT=%%~fi"` and the same for the parent.

- [ ] **Step 5: Make the five skeleton entry points call it.**
  - `Double Click Me - WinSCP Startup.cmd`: replace everything from `set LFTP4WIN_BASE=%~dp0` to the `sed` line with `call "%~dp0system\lftp4win-env.cmd"`. Keep the `portable-init.sh` line, the keys block and the WinSCP line.
  - `automation/1`, `automation/2`: add `call "%~dp0..\system\lftp4win-env.cmd"` after the `setlocal` line.
  - `system/scripts/lftpsync.cmd`: add `call "%~dp0..\lftp4win-env.cmd"` after the `setlocal` line.
  - `help/start - vscode.cmd` becomes three lines: `@echo off`, the `call "%~dp0..\system\lftp4win-env.cmd"` line, and `start "" "%~dp0..\system\applications\VSCode\code.exe" "%~dp0.."`. Keep the text `code.exe`: `bash.bashrc` swaps it with `sed`.

- [ ] **Step 6: `git add` the two new skeleton files, run both tests and see them pass.**
Expected: every check passes in both. The two generated launchers are not checked for the call until task 5.

- [ ] **Step 7: Gates in both repositories, then commit, skeleton first.**

```powershell
git -C ../LFTP4WIN-CORE add -- system/lftp4win-env.cmd system/lftp4win-fstab.sh "Double Click Me - WinSCP Startup.cmd" automation system/scripts/lftpsync.cmd "help/start - vscode.cmd"
git -C ../LFTP4WIN-CORE commit -m "feat: one start-up file that sets the environment and the mount table"
git add -- tests docs/superpowers
git commit -m "test: start Cygwin through the skeleton's start-up file"
```

---

### Task 5: The installer and its generated files use the start-up file

**Files:**
- Modify: `LFTP4WIN-installer.cmd` (after line 81, after line 136, the updater block from line 194, the launcher block from line 472)
- Modify: `tests/Isolation.ps1`, `tests/Test-Install.ps1`

**Interfaces:**
- Consumes: `system/lftp4win-env.cmd` and its contract, from task 4.
- Produces, in `tests/Isolation.ps1`: `Get-ReparsePointItems -Path <string>`, returning the relative path of every item under the folder whose attributes include `ReparsePoint`.

- [ ] **Step 1: Write the failing checks.** Empty `$generated`, so both generated launchers are checked for the call. Add `Get-ReparsePointItems`. Before the installer runs, set these in the test's own process and restore them in the existing `finally`. `$decoy` is a new folder beside the install folder holding an empty `home` folder and `bashenv.sh`, whose one line is `echo ran > '<decoy, with forward slashes>/bashenv-ran'`; `$decoyPosix` is `$decoy` with forward slashes:

```powershell
$env:HOME = "$decoy\home"
$env:CYGWIN = 'winsymlinks:native'
$env:XDG_CONFIG_HOME = "$decoy\xdg"
$env:LFTP_HOME = "$decoy\lftp"
$env:CURL_HOME = "$decoy\curl"
$env:BASH_ENV = "$decoyPosix/bashenv.sh"
$env:ENV = "$decoyPosix/bashenv.sh"
$env:PATH = "$decoy\bin;$env:PATH"
```

Add after the "Start-up" block:

```powershell
Write-Host ''
Write-Host '== Nothing outside steers it'
$homeInside = (Invoke-InstalledBash -Command 'cygpath -w "$HOME"') -join ''
Test-That 'HOME inside is the folder''s home' { $homeInside -eq "$InstallDir\home" }
$leaked = (Invoke-InstalledBash -Command 'printenv XDG_CONFIG_HOME LFTP_HOME CURL_HOME BASH_ENV ENV') -join ''
Test-That 'outside variables are not visible inside' { $leaked -eq '' }
Test-That 'nothing was written to the decoy folder' {
  @(Get-ChildItem -LiteralPath $decoy -Recurse -Force).Count -eq 2
}
Test-That 'no reparse points in the install' { @(Get-ReparsePointItems -Path $InstallDir).Count -eq 0 }
```

Add the plain-environment check (Review Focus 4): remove those eight variables, putting back only the original `PATH`, run `cygpath -w "$HOME"` through `Invoke-InstalledBash` again, and `Test-That 'HOME is the folder''s home with nothing set outside'` the same way. Set the eight back afterwards.

- [ ] **Step 2: Run it and see it fail.**
Expected FAIL: the two "calls the start-up file" checks for the generated launchers, `nothing was written to the decoy folder` (the installer's own Cygwin programs read `BASH_ENV`), and `no reparse points in the install` (`system\lib\terminfo`).

- [ ] **Step 3: The installer's own environment.** After line 81 add `set "CYGWIN=winsymlinks:sys"` and one `set "NAME="` line for each of the seven cleared names in task 4's interface. After the two `call :download` lines (line 136), and before "Running Cygwin setup", add `set "HOME=%~dp0home"`. It goes after the downloads on purpose: Windows `curl` reads `%HOME%\.curlrc`, and on a re-install the skeleton's `home\.curlrc` holds `--insecure`.

- [ ] **Step 4: The generated terminal launcher.** Replace the generated lines from `set LFTP4WIN_BASE=%~dp0` through the `sed` line (installer lines 472-495, keeping `set TERMINAL=mintty`) so that the launcher contains:

```bat
if exist "%~dp0system\lftp4win-env.cmd" (
  call "%~dp0system\lftp4win-env.cmd"
) else (
  set "LFTP4WIN_BASE=%~dp0"
  set "LFTP4WIN_ROOT=%~dp0system"
  set "PATH=%~dp0system\bin"
  set "HOME=%~dp0home"
)
```

The `else` branch is for an install made with `INSTALL_LFTP4WIN_CORE=no`, and for a skeleton that has no start-up file yet. It keeps the mount table the installer wrote.

- [ ] **Step 5: The generated updater.** Replace its `set "LFTP4WIN_BASE` through `set "SHELL=/bin/bash"` lines (installer lines 194-205) with the same block, keeping `INSTALL_TEMP`, `CYGWIN_SETUP_EXE` and `CORE_UPDATE`. Change its bare `timeout /t 2 /nobreak` to `"%%SystemRoot%%\System32\timeout.exe" /t 2 /nobreak`: with `PATH` holding only Cygwin's `bin`, the bare name runs Cygwin's `timeout`.

- [ ] **Step 6: Run it, see it pass, and read the generated files.**
Run: `pwsh tests/Test-Install.ps1 -CorePath ../LFTP4WIN-CORE -Keep`
Expected: every check passes. Then read `LFTP4WIN-terminal.cmd` and `LFTP4WIN-updater.cmd` in the kept folder and confirm the block reads as in step 4, with no stray `^` or `%%`. Delete the kept folder.

- [ ] **Step 7: Gates, then commit.**

```powershell
git add -- LFTP4WIN-installer.cmd tests docs/superpowers
git commit -m "feat: launchers and updater use the skeleton's start-up file"
```

---

### Task 6: Permissions, and moving the folder

**Files:**
- Modify: `../LFTP4WIN-CORE/system/.core-cleanup`, `../LFTP4WIN-CORE/help/troubleshooting - ownership.cmd`
- Modify: `tests/Isolation.ps1`, `tests/Test-Install.ps1`

**Interfaces:**
- Produces, in `tests/Isolation.ps1`: `Get-OwnPermissionItems -Path <string>`, returning the relative path of every item under the folder whose permissions are protected from inheritance or include a rule that is not inherited.
- Produces, in `.core-cleanup`: a reset that runs when `/.permissions-reset` is missing or older than `/etc/setup/installed.db`. It runs `"$(cygpath -S)/icacls.exe" "$(cygpath -w /)" /reset /t /c /q` with its output discarded and its failure ignored, then touches `/.permissions-reset`.
- After the move test, `$InstallDir` holds the new path, `$installRoots` holds both `system` paths, and the end-of-test clean-up removes the new folder.

- [ ] **Step 1: Write the failing checks.** Add `Get-OwnPermissionItems`. Add after the "Nothing outside steers it" block:

```powershell
Write-Host ''
Write-Host '== Permissions'
$own = @(Get-OwnPermissionItems -Path $InstallDir)
$own | Select-Object -First 10 | ForEach-Object { Write-Host "  own permissions: $_" }
Test-That 'nothing in the install has its own permissions' { $own.Count -eq 0 }
$marker = Get-InstallPath 'system\.permissions-reset'
$firstReset = (Get-Item -LiteralPath $marker -Force).LastWriteTimeUtc
Invoke-InstalledBash -Script (Get-InstallPath 'system\portable-init.sh') | Out-Null
Test-That 'the reset does not run again at the next start' {
  (Get-Item -LiteralPath $marker -Force).LastWriteTimeUtc -eq $firstReset
}
```

Then the move test. The new name is built from a character code, because Windows PowerShell reads this file as ANSI:

```powershell
Write-Host ''
Write-Host '== Moved'
$movedName = "$(Split-Path -Leaf $InstallDir) (2) mov$([char]0xE9)d"
Rename-Item -LiteralPath $InstallDir -NewName $movedName
$InstallDir = Join-Path (Split-Path -Parent $InstallDir) $movedName
$installRoots += "$InstallDir\system"
$moved = @(Invoke-InstalledBash -Command 'lftp --version | head -1; ls ~/.bashrc; cygpath -w /; touch /tmp/after-move')
Test-That 'lftp runs after the move' { $script:bashExit -eq 0 -and $moved[0] -match 'LFTP' }
Test-That 'home is found after the move' { $moved[1] -match '\.bashrc$' }
Test-That 'root is the new folder' { $moved[2] -eq "$InstallDir\system" }
Test-That 'a new file after the move has no permissions of its own' {
  @(Get-OwnPermissionItems -Path (Get-InstallPath 'system\tmp')).Count -eq 0
}
```

- [ ] **Step 2: Run it and see it fail.**
Expected FAIL: `nothing in the install has its own permissions`, with thousands of items, and the marker check (no marker). The four "Moved" checks should already pass; if one fails, that is a defect in task 4's files and is fixed here.

- [ ] **Step 3: Add the reset to `system/.core-cleanup`**, as a function called at the end of the file, to the interface above. Old installs source this file at every start with their old mount table, so it must not assume `noacl`.

- [ ] **Step 4: Fix `help/troubleshooting - ownership.cmd`.** It sets `FIX_PERMS_PATH="%CD%"` and then quotes it again, which breaks on a folder name with a space. Use `set "FIX_PERMS_PATH=%CD%"`.

- [ ] **Step 5: Run both tests and see them pass.**
Expected: every check passes in both. The first start takes about six seconds longer than before.

- [ ] **Step 6: Gates in both repositories, then commit, skeleton first.**

```powershell
git -C ../LFTP4WIN-CORE add -- system/.core-cleanup "help/troubleshooting - ownership.cmd"
git -C ../LFTP4WIN-CORE commit -m "feat: reset permissions after Cygwin setup has run"
git add -- tests docs/superpowers
git commit -m "test: no permissions of its own, and the folder can be moved"
```

---

### Task 7: Removing what is left

**Files:**
- Create: `../LFTP4WIN-CORE/system/lftp4win-forget.ps1`, `../LFTP4WIN-CORE/help/remove traces.cmd`
- Modify: `../LFTP4WIN-CORE/help/remove usb.cmd`, `../LFTP4WIN-CORE/system/applications/winscp/winscp_lftpsync_setup.WinSCPextension.sh` (lines 58, 59 and 77)
- Modify: `tests/Test-Install.ps1`

**Interfaces:**
- Produces `system/lftp4win-forget.ps1 [-StopPrograms]`, written for Windows PowerShell 5.1. Root is `$PSScriptRoot`; base is its parent with a trailing backslash. It prints one line for each thing it does and exits 0. In order:
  1. With `-StopPrograms`: stop every process whose executable path starts with base, compared without case. The trailing backslash is what keeps `LFTP4WIN2` safe from `LFTP4WIN`.
  2. Delete every value under `HKCU:\Software\Cygwin\Installations` and `HKLM:\SOFTWARE\Cygwin\Installations` whose data equals `\??\<root>`, without case. If the `HKLM` one cannot be deleted, print that it needs an administrator.
  3. If a scheduled task named `lftpsync` exists in the root task folder and one of its actions names a path under base, remove it.
- Produces `help/remove traces.cmd`: runs the script with `"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File`, then `pause` unless `LFTP4WIN_UNATTENDED` is defined.
- `help/remove usb.cmd` becomes the same call with `-StopPrograms` and no `taskkill` lines.

- [ ] **Step 1: Write the failing checks.** Add `system\lftp4win-forget.ps1` and `help\remove traces.cmd` to the skeleton file list. Add after the "Moved" block. `$sleepLong` is a temporary script file whose one line is `sleep 120`:

```powershell
Write-Host ''
Write-Host '== Removal'
$sibling = "${InstallDir}2"
New-Item -ItemType Directory -Path $sibling | Out-Null
Copy-Item -LiteralPath $env:ComSpec -Destination $sibling
$beside = Start-Process "$sibling\cmd.exe" -PassThru -WindowStyle Hidden -ArgumentList '/d', '/c', 'ping -n 120 127.0.0.1 >nul'
$ours = Start-Process $env:ComSpec -PassThru -WindowStyle Hidden -ArgumentList '/d', '/c', "`"`"$PSScriptRoot\run-in-install.cmd`" `"$InstallDir`" -l `"$sleepLong`"`""
Start-Sleep -Seconds 3
& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File (Get-InstallPath 'system\lftp4win-forget.ps1') -StopPrograms | Out-Host
Test-That 'programs from this folder are stopped' {
  -not (Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith("$InstallDir\", 'OrdinalIgnoreCase') })
}
Test-That 'a program from the folder beside it is left running' { -not $beside.HasExited }
$values = (Get-OutsideState).GetEnumerator() | Where-Object { $_.Key -like 'reg:*\Installations\*' }
Test-That 'no registry value names this folder' { -not ($values | Where-Object { $_.Value -eq "\??\$InstallDir\system" }) }
Test-That 'remove usb.cmd no longer stops programs by name' {
  (Get-Content -LiteralPath (Get-InstallPath 'help\remove usb.cmd') -Raw) -notmatch 'taskkill'
}
Test-That 'the scheduled task command is found without a fixed drive' {
  (Get-Content -LiteralPath (Get-InstallPath 'system\applications\winscp\winscp_lftpsync_setup.WinSCPextension.sh') -Raw) -notmatch '/cygdrive/c/Windows'
}
```

Afterwards stop `$beside` and `$ours` if still running and remove `$sibling`. Then set `LFTP4WIN_UNATTENDED`, run `help\remove traces.cmd` through `cmd /d /c`, and `Test-That 'remove traces.cmd exits 0'`.

- [ ] **Step 2: Run it and see it fail.**
Expected FAIL: the two missing files and the six removal checks.

- [ ] **Step 3: Write `system/lftp4win-forget.ps1`** to the interface above, and `git add` it.

- [ ] **Step 4: Write `help/remove traces.cmd`, rewrite `help/remove usb.cmd`**, and `git add` the new one.

- [ ] **Step 5: The scheduled-task command.** In the extension, replace the three uses of `/cygdrive/c/Windows/System32/SchTasks` with `"$(cygpath -S)/schtasks.exe"`. Nothing else on those lines changes; the task keeps the name `lftpsync`.

- [ ] **Step 6: Run both tests and see them pass.**
Expected: every check passes in both.

- [ ] **Step 7: Gates in both repositories, then commit, skeleton first.**

```powershell
git -C ../LFTP4WIN-CORE add -- system/lftp4win-forget.ps1 help system/applications/winscp/winscp_lftpsync_setup.WinSCPextension.sh
git -C ../LFTP4WIN-CORE commit -m "feat: remove the traces an install leaves, for this folder only"
git add -- tests docs/superpowers
git commit -m "test: removal touches this folder only"
```

---

### Task 8: Documentation and hand-over

**Files:**
- Modify: `README.md`, `AGENTS.md`, `docs/superpowers/STATUS.md`
- Modify: `../LFTP4WIN-CORE/AGENTS.md`, `../LFTP4WIN-CORE/help/readme.md`

- [ ] **Step 1: `README.md`.** Add a section "What LFTP4WIN changes on your PC" saying, in this order: nothing outside its folder, with two exceptions; Cygwin records the folder's path in one registry value, which `help\remove traces.cmd` removes; the optional "lftpsync setup" command creates one scheduled task named `lftpsync`, removed by `automation\5` or the same helper; run the helper before moving or deleting the folder; inside the terminal you are your Windows account. In "Testing", describe the new checks and the `compat` gate in two or three lines.

- [ ] **Step 2: `AGENTS.md`, here.** In "Commands", add `tests/Test-Compat.ps1` and the `compat` gate, and say it takes the same lock. In "Installer rules", add: the generated launchers call `system\lftp4win-env.cmd` and fall back to setting `PATH` and `HOME` when it is missing.

- [ ] **Step 3: `AGENTS.md`, skeleton.** In "Skeleton rules", add: every batch file that starts a program from `system\` calls `system\lftp4win-env.cmd` first, and the install test checks it; after that call, Windows tools are run by full path under `%SystemRoot%\System32`; `system/.core-cleanup` runs on installs in use at every start, with their old mount table. Add the `compat` gate to its commands.

- [ ] **Step 4: `help/readme.md`, skeleton.** One paragraph on `remove traces.cmd`, and that `remove usb.cmd` now closes only this folder's programs.

- [ ] **Step 5: `STATUS.md`.** Move this plan to "Completed milestones" with the final gate results from both repositories. Under "Open", add: installing straight into a folder with a space in its name is untested; the scheduled-task removal in `lftp4win-forget.ps1` has no automated test; the manual check in spec section 9 is the owner's to run; installs in use keep writing `setup\rootdir` and their old mount table until the launchers move into the skeleton.

- [ ] **Step 6: Gates in both repositories, then commit, skeleton first.**

```powershell
git -C ../LFTP4WIN-CORE add -- AGENTS.md help/readme.md
git -C ../LFTP4WIN-CORE commit -m "docs: the start-up file rule and the removal helper"
git add -- README.md AGENTS.md docs/superpowers
git commit -m "docs: what LFTP4WIN changes on a PC, and how to undo it"
```

- [ ] **Step 7: Final review.** Dispatch `lftp4win-reviewer` on the whole of both branches since `982f4ab` here and `662aa4a` in the skeleton, with the spec and this plan.
