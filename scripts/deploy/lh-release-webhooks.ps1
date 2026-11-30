<#
.SYNOPSIS
  Segments-release LinkedHelper steps on lhserver: stop the Campaign Runners, add the run entry/exit webhook blocks, verify, restart.

.DESCRIPTION
  LinkedHelper is paused by stopping each sender account's Campaign Runner. This script NEVER pauses, unpauses, starts
  or stops a campaign, and never adds blocks to a campaign that was not active in the snapshot (paused, stopped, draft
  and archived campaigns stay as they are).

  Phases, in this order (espocrm repo, docs/features/CAMPAIGN_RUNS_LH_EVENING_STEPS.md):
    snapshot  read-only: the runner state of every account and every campaign's state and steps, into -StateFile (the
              record the other phases compare with) and -SnapshotOut. Does not replace the record between pause and resume.
    pause     runner-stop for each account whose runner was running in the snapshot. Needs the record of a live snapshot
              phase with matching runner states. Accounts recorded as unavailable are skipped throughout the release.
    blocks    with the account's runner idle: adds "Run exit (EspoCRM)" after the last step and "Run entry (EspoCRM)"
              moved to position 1, to every people campaign that was active in the snapshot (-Targets narrows the list)
    verify    runners idle; every campaign's state equal to the snapshot; every target: entry first, exit last, other
              steps in their old order, isValid true
    resume    runner-start for each account whose runner was running in the snapshot: -First starts one account (-Account
              names it), a second run without -First starts the rest. An account where a campaign is active that was not
              active in the snapshot is not started. A recorded running account that is missing now stops the phase before
              anything is started. The record is marked resumed only when every such runner runs.

  Exit code 2: the phase ran but found problems (see the log).

  -DryRun prints what each phase would change. It makes no lhremote call at all, so it needs -SnapshotFile (and
  -SnapshotFile needs -DryRun).

  Session: LinkedHelper runs in xuser's console session. Reads work from session 0 (SSH / service workers);
  writes were proven only in the console session (2026-11-30, T3.2). When a write phase starts in session 0 the
  script re-launches itself in the console session through a one-shot scheduled task created with /IT /RU xuser
  ("run only when user is logged on"), waits, and prints that run's log. xuser must be logged on (RDP session).

  Needs lhremote 0.28.7 or later (runner-status, runner-stop, runner-start; --cool-down 0).

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File lh-release-webhooks.ps1 -Phase blocks -DryRun -SnapshotFile snap.json
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][ValidateSet('snapshot', 'pause', 'blocks', 'verify', 'resume')][string]$Phase,
  [switch]$DryRun,
  [string]$SnapshotFile,
  [string]$SnapshotOut,
  [string]$StateFile = (Join-Path $env:USERPROFILE 'lh-release\state.json'),
  [string[]]$Targets,               # blocks, verify: "account:campaign", e.g. 329925:146
  [switch]$First,                   # resume: only one account's runner, then stop
  [string]$Account,                 # resume: only this account
  [string]$Cli = 'C:\Users\xuser\scripts\lhremote\dist\cli.js',
  [string]$EntryUrl = 'https://auto.insoftex.com/webhook/lh-entry',
  [string]$ExitUrl = 'https://auto.insoftex.com/webhook/lh-exit',
  [string]$EntryName = 'Run entry (EspoCRM)',
  [string]$ExitName = 'Run exit (EspoCRM)',
  [switch]$InConsole,               # internal: set by the console re-launch
  [string]$LogFile
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$utf8 = New-Object Text.UTF8Encoding($false)
if (-not $LogFile) { $LogFile = Join-Path (Split-Path $StateFile) "lh-release-$Phase-$((Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')).log" }
New-Item -ItemType Directory -Force (Split-Path $LogFile) | Out-Null
function Log($m) { $l = "$((Get-Date).ToUniversalTime().ToString('o')) $m"; Write-Host $l; [IO.File]::AppendAllText($LogFile, "$l`r`n", $utf8) }

$session = [Diagnostics.Process]::GetCurrentProcess().SessionId
$writes = -not $DryRun -and $Phase -in 'pause', 'blocks', 'resume'
if ($DryRun -and -not $SnapshotFile) { throw "-DryRun never calls lhremote: give -SnapshotFile (a file written by -Phase snapshot)" }
if ($SnapshotFile -and -not $DryRun) { throw "-SnapshotFile is for -DryRun only: a real run must read LinkedHelper" }
if ($Targets -and $Phase -notin 'blocks', 'verify') { throw "-Targets does not apply to phase $Phase (it acts on whole accounts)" }
if (($First -or $Account) -and $Phase -ne 'resume') { throw "-First and -Account apply to phase resume only" }

# ---- console-session re-launch -------------------------------------------------------------------------------
if ($writes -and $session -eq 0 -and -not $InConsole) {
  $task = "lh-release-$Phase-$PID"
  $child = Join-Path (Split-Path $LogFile) "$task.log"
  $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Phase', $Phase, '-StateFile', "`"$StateFile`"", '-Cli', "`"$Cli`"", '-InConsole', '-LogFile', "`"$child`"")
  if ($Targets) { $argList += @('-Targets', ($Targets -join ',')) }
  if ($First) { $argList += '-First' }
  if ($Account) { $argList += @('-Account', $Account) }
  $argList += @('-EntryUrl', "`"$EntryUrl`"", '-ExitUrl', "`"$ExitUrl`"", '-EntryName', "`"$EntryName`"", '-ExitName', "`"$ExitName`"")
  $cmd = Join-Path (Split-Path $LogFile) "$task.cmd"
  [IO.File]::WriteAllText($cmd, "@echo off`r`npowershell $($argList -join ' ') > `"$child.out`" 2>&1`r`necho exit=%ERRORLEVEL% >> `"$child.out`"`r`n")
  Log "session 0: re-launching in the console session via scheduled task $task (/IT /RU xuser)"
  & schtasks /Create /TN $task /TR "`"$cmd`"" /SC ONCE /ST 23:59 /SD 12/31/2030 /RU xuser /IT /F | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "could not create scheduled task $task; nothing was run" }
  & schtasks /Run /TN $task | Out-Null
  if ($LASTEXITCODE -ne 0) { & schtasks /Delete /TN $task /F | Out-Null; throw "could not start scheduled task $task; nothing was run" }
  $deadline = (Get-Date).AddMinutes(30)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep 5
    if ((Test-Path "$child.out") -and (Select-String -Path "$child.out" -Pattern '^exit=' -Quiet)) { break }
  }
  & schtasks /Delete /TN $task /F | Out-Null
  if (Test-Path $child) { Get-Content -Encoding utf8 $child | Write-Host }
  $code = (Select-String -Path "$child.out" -Pattern '^exit=(\d+)' -ErrorAction SilentlyContinue | Select -Last 1).Matches.Groups[1].Value
  # 2 = the phase ran and logged problems.
  if ($code -notin '0', '2') { Write-Error "console run did not finish cleanly (exit=$code); see $child and $child.out" }
  exit [int]$code
}

# ---- lhremote ------------------------------------------------------------------------------------------------
# Windows PowerShell 5.1 splits a native argument at a space inside embedded quotes and mangles backslash-quote.
# Same JSON value, written without either (compressed JSON has spaces only inside strings).
function ConvertTo-ArgSafeJson([string]$json) { $json.Replace('\\', '\u005c').Replace('\"', '\u0022').Replace(' ', '\u0020') }
$errFile = [IO.Path]::GetTempFileName()
function LH([string[]]$a, [switch]$Write) {
  if ($DryRun) { throw "internal: lhremote call in dry-run: $($a -join ' ')" }
  if ($PSVersionTable.PSVersion.Major -lt 7) { $a = $a | % { if ($_ -match '"') { $_ -replace '"', '\"' } else { $_ } } }
  $out = (& node.exe $Cli @a --json 2>$errFile | Out-String)
  $code = $LASTEXITCODE
  if ($code -ne 0) { throw "lhremote $($a[0]) $($a[1]) failed (exit $code): $((Get-Content -Raw $errFile).Trim())" }
  if ($out.Trim()) { return $out | ConvertFrom-Json }
}

function Get-Snapshot {
  if ($SnapshotFile) { return (Get-Content -Raw -Encoding utf8 $SnapshotFile | ConvertFrom-Json) }
  $snap = [ordered]@{ takenAt = (Get-Date).ToUniversalTime().ToString('o'); accounts = [ordered]@{}; runners = [ordered]@{} }
  $record = if ($Phase -ne 'snapshot') { Read-State }
  foreach ($acc in (LH @('list-accounts'))) {
    if ($acc.archived) { continue }
    $a = "$($acc.id)"
    $snap.accounts[$a] = @()
    if ($record.runners.$a -eq 'unavailable') { continue }
    try {
      $list = (LH @('campaign-list', '--account-id', $a)).campaigns
      $snap.accounts[$a] = @(foreach ($c in $list) { LH @('campaign-get', "$($c.id)", '--account-id', $a) })
    } catch {
      if ($Phase -ne 'snapshot' -or (Get-Runner $null $a) -ne 'unavailable') { throw }
      # Preserve the offline decision even if the instance comes online before New-State.
      $snap.runners[$a] = 'unavailable'
      Log "  account ${a}: campaign details unavailable for offline instance"
    }
  }
  return ([pscustomobject]$snap | ConvertTo-Json -Depth 12 | ConvertFrom-Json)
}
function Campaigns($snap) { foreach ($p in $snap.accounts.PSObject.Properties) { foreach ($c in @($p.Value)) { [pscustomobject]@{ Account = $p.Name; C = $c } } } }
function Account-Ids($snap) { @($snap.accounts.PSObject.Properties | % { $_.Name }) }
function Key($a, $c) { "${a}:$c" }
function Steps($c) { (@($c.actions) | ? { $_.name -notin $EntryName, $ExitName } | % { "$($_.id)" }) -join ',' }

# The account's Campaign Runner. Offline (-SnapshotFile): what the file recorded, else 'unknown'.
function Get-Runner($snap, [string]$a) {
  if ($SnapshotFile) { $r = $snap.runners.$a; if ($r) { return $r } else { return 'unknown' } }
  try { return (LH @('runner-status', '--account-id', $a)).runner }
  catch {
    # Only the explicit offline-instance diagnostic is safe to treat as a skipped sender.
    if ($_.Exception.Message -notmatch "Account ${a} instance is not running") { throw }
    return 'unavailable'
  }
}

# ---- the snapshot record -------------------------------------------------------------------------------------
function Read-State { if (Test-Path $StateFile) { Get-Content -Raw -Encoding utf8 $StateFile | ConvertFrom-Json } }
function Save-State($state) { [IO.File]::WriteAllText($StateFile, ($state | ConvertTo-Json -Depth 6), $utf8) }
function Set-Field($o, $name, $value) { $o | Add-Member -NotePropertyName $name -NotePropertyValue $value -Force }

function New-State($snap) {
  $runners = [ordered]@{}
  foreach ($a in (Account-Ids $snap)) {
    if ($snap.runners.$a -eq 'unavailable') { $runners[$a] = 'unavailable' }
    else { $runners[$a] = Get-Runner $snap $a }
  }
  $skipped = [ordered]@{}
  foreach ($a in $runners.Keys) {
    if ($runners[$a] -eq 'unavailable') { $skipped[$a] = 'runner unavailable at snapshot' }
  }
  $camps = @(Campaigns $snap | % { [ordered]@{ account = $_.Account; id = $_.C.id; name = $_.C.name; state = $_.C.state; targetKind = $_.C.targetKind; steps = (Steps $_.C) } })
  $source = if ($SnapshotFile) { 'file' } else { 'live' }
  return ([ordered]@{ takenAt = (Get-Date).ToUniversalTime().ToString('o'); source = $source; runners = $runners; skipped = $skipped; campaigns = $camps } | ConvertTo-Json -Depth 6 | ConvertFrom-Json)
}
function Recorded-Running($state) { @($state.runners.PSObject.Properties | ? { $_.Value -eq 'campaigns' } | % { $_.Name }) }
# A real pause or resume acts only on a record the snapshot phase read from LinkedHelper, every runner state known.
function Assert-LiveRecord($state) {
  if ($state.source -ne 'live') { throw "$StateFile is not the record of a live snapshot: run -Phase snapshot" }
  $bad = @($state.runners.PSObject.Properties | ? { $_.Value -notin 'campaigns', 'idle', 'unavailable' } | % { "$($_.Name)='$($_.Value)'" })
  if ($bad.Count) { throw "runner state not known at the snapshot: $($bad -join ', '); run -Phase snapshot when each runner reads campaigns or idle" }
}

# The record of the snapshot phase. A dry run may derive one from what it reads.
function Need-State($snap) {
  $state = Read-State
  if ($state -and $state.PSObject.Properties['campaigns']) { return $state }
  if ($DryRun) { Log "  (no ${StateFile}: record derived from this snapshot)"; return (New-State $snap) }
  throw "no snapshot record in ${StateFile}: run -Phase snapshot first"
}

function Base-Campaign($state, $key) { $state.campaigns | ? { (Key $_.account $_.id) -eq $key } | Select -First 1 }
function Live-Campaign($all, $key) { ($all | ? { (Key $_.Account $_.C.id) -eq $key } | Select -First 1).C }

# Campaigns whose state differs from the record, including new and missing ones.
function Compare-Campaigns($state, $all) {
  $live = @{}; foreach ($x in $all) { $live[(Key $x.Account $x.C.id)] = $x.C.state }
  $base = @{}; foreach ($b in $state.campaigns) { $base[(Key $b.account $b.id)] = $b.state }
  foreach ($k in @(@($live.Keys) + @($base.Keys) | Sort-Object -Unique)) {
    if ($state.runners.(($k -split ':')[0]) -eq 'unavailable') { continue }
    if ($live[$k] -ne $base[$k]) { [pscustomobject]@{ Key = $k; Account = ($k -split ':')[0]; Was = "$($base[$k])"; Now = "$($live[$k])" } }
  }
}

# Campaigns that get blocks: people campaigns that were active in the snapshot. Everything else is left alone.
function Target-Keys($state) {
  $keys = if ($Targets) { @($Targets | % { $_ -split ',' } | ? { $_ }) } else { @($state.campaigns | ? { $_.state -eq 'active' } | % { Key $_.account $_.id }) }
  foreach ($k in $keys) {
    $b = Base-Campaign $state $k
    if (-not $b) { Log "  SKIP ${k}: not in the snapshot" }
    elseif ($state.runners.($b.account) -eq 'unavailable') { continue }
    elseif ($b.state -ne 'active') { Log "  SKIP ${k}: $($b.state) in the snapshot; such campaigns are never changed" }
    elseif ($b.targetKind -and $b.targetKind -ne 'people') { Log "  SKIP ${k}: not a people campaign ($($b.targetKind))" }
    else { $k }
  }
}

function Assert-RunnerIdle($snap, [string]$a) {
  $r = Get-Runner $snap $a
  if ($r -eq 'idle') { return }
  if ($DryRun) { Log "  NOTE account ${a}: runner reads '$r'; the real run refuses unless it is idle"; return }
  throw "account ${a}: runner reads '$r', not idle; run -Phase pause first"
}

# Read both preconditions before each individual block write, including a reorder on a retry.
function Read-BlockTarget($snap, $a, $id, $expectedSteps, $wantEntry, $wantExit) {
  $runner = Get-Runner $snap $a
  if ($runner -eq 'idle') {
    $current = LH @('campaign-get', $id, '--account-id', $a)
    $names = @($current.actions | % { $_.name })
    if ($current.state -eq 'active' -and (Steps $current) -eq $expectedSteps -and
        @($names -eq $EntryName).Count -eq [int]$wantEntry -and @($names -eq $ExitName).Count -eq [int]$wantExit) { return $current }
  }
  Log "  WARNING ${a}:${id}: runner, campaign state or steps changed; remaining block writes skipped"
}

function Webhook-Template($camp) {
  $wh = @($camp.actions | ? { $_.config.actionType -eq 'SendPersonToWebhook' -and $_.name -notin $EntryName, $ExitName }) | Select -First 1
  if (-not $wh) { return $null }
  return [pscustomobject]@{
    coolDown = $wh.config.coolDown; maxResults = $wh.config.maxActionResultsPerIteration
    convertMultiLine = $wh.config.actionSettings.convertMultiLine; exportAsFlatObject = $wh.config.actionSettings.exportAsFlatObject
    exportSettings = $wh.config.actionSettings.exportSettings; from = $wh.id
  }
}

# ---- phases --------------------------------------------------------------------------------------------------
Log "phase=$Phase dryRun=$DryRun session=$session snapshot=$(if ($SnapshotFile) { $SnapshotFile } else { 'live' })"
$snap = Get-Snapshot
$all = @(Campaigns $snap)
$problems = 0

switch ($Phase) {
  'snapshot' {
    $old = Read-State
    $inRelease = $old -and $old.pausedAt -and -not $old.resumedAt
    $state = New-State $snap
    Set-Field $snap 'runners' $state.runners
    $outPath = if ($SnapshotOut) { $SnapshotOut } else { Join-Path (Split-Path $StateFile) "snapshot-$((Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')).json" }
    [IO.File]::WriteAllText($outPath, ($snap | ConvertTo-Json -Depth 12), $utf8)
    foreach ($x in $all) { Log "  $($x.Account):$($x.C.id) [$($x.C.state)] steps=$(@($x.C.actions).Count) $($x.C.name)" }
    foreach ($a in (Account-Ids $snap)) { Log "  account ${a}: runner $($state.runners.$a), active campaigns $(@($state.campaigns | ? { $_.account -eq $a -and $_.state -eq 'active' }).Count)" }
    Log "snapshot written: $outPath"
    if (-not @($state.runners.PSObject.Properties | ? { $_.Value -eq 'campaigns' }).Count) { Log "  WARNING: no runner reads 'campaigns'; resume would start nothing" }
    if ($DryRun) { Log "WOULD write the record $StateFile" }
    elseif ($inRelease) { throw "$StateFile is the record of a pause that was not resumed (pausedAt $($old.pausedAt)); not replaced" }
    else { Save-State $state; Log "record written: $StateFile" }
  }
  'pause' {
    $state = Need-State $snap
    if (-not $DryRun) {
      Assert-LiveRecord $state
      if ($state.resumedAt) { throw "$StateFile was already resumed (resumedAt $($state.resumedAt)): run -Phase snapshot again" }
    }
    # A re-run of an unfinished pause: runners it already stopped read idle.
    $rerun = [bool]$state.pausedAt
    $missing = @(Recorded-Running $state | ? { $_ -notin (Account-Ids $snap) })
    if ($missing.Count) { throw "account(s) running at the snapshot are missing now: $($missing -join ', ')" }
    $stop = @()
    # Every account is checked before the first runner is stopped.
    foreach ($a in (Account-Ids $snap)) {
      $was = "$($state.runners.$a)"
      if ($was -eq 'unavailable') { continue }
      if (-not $was) { throw "account ${a} is not in the snapshot record; take a new snapshot" }
      $now = Get-Runner $snap $a
      if ($was -eq 'campaigns' -or ($DryRun -and $was -eq 'unknown')) {
        if (-not $DryRun -and $now -ne 'campaigns' -and -not ($rerun -and $now -in 'idle', 'stopping-campaigns')) { throw "account ${a}: runner was running at the snapshot and now reads '$now'; take a new snapshot" }
        $stop += [pscustomobject]@{ Account = $a; Was = $was; Now = $now }
        continue
      }
      # An instance that went offline since an idle snapshot runs nothing: left alone like an idle one.
      if (-not $DryRun -and $now -notin 'idle', 'unavailable') { throw "account ${a}: runner was '$was' at the snapshot and now reads '$now'; take a new snapshot" }
      Log "  account ${a}: runner '$was' at the snapshot: left alone"
    }
    if ($DryRun) {
      foreach ($r in $stop) { Log "  WOULD runner-stop account $($r.Account) if it is running then (snapshot: $($r.Was); a dry run does not read the current runner state)" }
      break
    }
    # Recorded first: from here on the snapshot phase must not replace the record, even after a partial failure.
    Set-Field $state 'pausedAt' ((Get-Date).ToUniversalTime().ToString('o'))
    $state.PSObject.Properties.Remove('resumedAt')
    $state.PSObject.Properties.Remove('resumedAccounts')
    Save-State $state
    foreach ($r in $stop) {
      $now = Get-Runner $snap $r.Account
      if ($now -ne $r.Now) { Log "  WARNING account $($r.Account): runner changed from '$($r.Now)' to '$now'; stop skipped"; $problems++; continue }
      if ($now -eq 'idle') { continue }
      $res = LH @('runner-stop', '--account-id', $r.Account) -Write
      if ($res.runner -ne 'idle') { throw "account $($r.Account): runner reads '$($res.runner)' after runner-stop" }
      Log "  account $($r.Account): runner stopped (was $($res.previous))"
    }
    foreach ($d in (Compare-Campaigns $state @(Campaigns (Get-Snapshot)))) { Log "  CHANGED since the snapshot $($d.Key): '$($d.Was)' -> '$($d.Now)'"; $problems++ }
  }
  'blocks' {
    $state = Need-State $snap
    # Target-Keys also logs what it skips; keep only the keys.
    $keys = @(Target-Keys $state)
    # Every runner is checked before the first write.
    foreach ($a in @($keys | % { ($_ -split ':')[0] } | Sort-Object -Unique)) { Assert-RunnerIdle $snap $a }
    foreach ($k in $keys) {
      $a, $id = $k -split ':'
      $c = Live-Campaign $all $k
      if (-not $c -or $c.state -ne 'active') { Log "  SKIP ${k}: '$($c.state)' now, active in the snapshot; not changed"; $problems++; continue }
      $t = Webhook-Template $c
      if (-not $t) { $t = $all | % { Webhook-Template $_.C } | ? { $_ } | Select -First 1; Log "  NOTE ${k}: no own webhook step; export settings copied from action $($t.from)" }
      if (-not $t -or $null -eq $t.coolDown -or -not $t.exportSettings) { throw "campaign ${k}: no webhook step with cool-down and export settings to copy; nothing added to it" }
      $names = @($c.actions | % { $_.name })
      $hasEntry = $names -contains $EntryName; $hasExit = $names -contains $ExitName
      $before = ($c.actions | % { "$($_.id)" }) -join ','
      Log "  ${k} '$($c.name)' steps=$($names.Count) order=$before template=action $($t.from) coolDown=$($t.coolDown) maxResults=$($t.maxResults)"
      $set = { param($u) [ordered]@{ url = $u; convertMultiLine = $t.convertMultiLine; exportAsFlatObject = $t.exportAsFlatObject; exportSettings = $t.exportSettings } | ConvertTo-Json -Depth 10 -Compress | % { ConvertTo-ArgSafeJson $_ } }
      $common = @('--action-type', 'SendPersonToWebhook', '--cool-down', "$($t.coolDown)", '--max-results', "$($t.maxResults)", '--account-id', $a)
      $expectedSteps = (Base-Campaign $state $k).steps
      if ($hasExit) { Log "    exit block already present: skip" }
      elseif ($DryRun) { Log "    WOULD add '$ExitName' -> $ExitUrl as last step (after $(@($c.actions)[-1].id))" }
      else {
        if (-not (Read-BlockTarget $snap $a $id $expectedSteps $hasEntry $hasExit)) { $problems++; continue }
        LH (@('campaign-add-action', $id, '--name', $ExitName, '--action-settings', (& $set $ExitUrl)) + $common) -Write | Out-Null; Log "    added exit action"
        $hasExit = $true
      }
      if ($hasEntry) { Log "    entry block already present: skip" }
      elseif ($DryRun) { Log "    WOULD add '$EntryName' -> $EntryUrl and move it to position 1 (before $(@($c.actions)[0].id))" }
      else {
        if (-not (Read-BlockTarget $snap $a $id $expectedSteps $hasEntry $hasExit)) { $problems++; continue }
        LH (@('campaign-add-action', $id, '--name', $EntryName, '--action-settings', (& $set $EntryUrl)) + $common) -Write | Out-Null; Log "    added entry action"
        $hasEntry = $true
      }
      if (-not $DryRun) {
        $fresh = Read-BlockTarget $snap $a $id $expectedSteps $hasEntry $hasExit
        if (-not $fresh) { $problems++; continue }
        $acts = @($fresh.actions)
        $entry = @($acts | ? { $_.name -eq $EntryName })[0].id
        $exit = @($acts | ? { $_.name -eq $ExitName })[0].id
        $order = (@($entry) + @($acts | ? { $_.id -ne $entry -and $_.id -ne $exit } | % { $_.id }) + @($exit)) -join ','
        if ($order -ne (@($acts | % { $_.id }) -join ',')) {
          LH @('campaign-reorder-actions', $id, '--action-ids', $order, '--account-id', $a) -Write | Out-Null
          Log "    order now $order"
        }
        $after = (LH @('campaign-get', $id, '--account-id', $a)).state
        if ($after -ne 'active') { throw "campaign $k reads '$after' after adding the blocks (was active); stopping here" }
      }
    }
  }
  'verify' {
    $state = Need-State $snap
    foreach ($a in (Account-Ids $snap)) {
      if ($state.runners.$a -eq 'unavailable') { continue }
      $r = Get-Runner $snap $a
      if ($r -eq 'idle') { Log "  account ${a}: runner idle" }
      elseif ($r -eq 'unavailable') { Log "  NOTE account ${a}: instance offline now (runs nothing)" }
      else { Log "  RUNNER account ${a}: reads '$r', not idle"; $problems++ }
    }
    foreach ($d in (Compare-Campaigns $state $all)) { Log "  CHANGED $($d.Key): '$($d.Was)' in the snapshot, '$($d.Now)' now"; $problems++ }
    foreach ($k in @(Target-Keys $state)) {
      $c = Live-Campaign $all $k
      if (-not $c) { Log "  MISSING $k"; $problems++; continue }
      $acts = @($c.actions)
      $blocks = $acts.Count -ge 3 -and $acts[0].name -eq $EntryName -and $acts[0].config.actionSettings.url -eq $EntryUrl -and $acts[-1].name -eq $ExitName -and $acts[-1].config.actionSettings.url -eq $ExitUrl
      $middle = @(for ($i = 1; $i -lt $acts.Count - 1; $i++) { "$($acts[$i].id)" }) -join ','
      $same = $middle -eq (Base-Campaign $state $k).steps
      $ok = $blocks -and $same -and $c.isValid -eq $true
      Log "  $(if ($ok) { 'OK  ' } else { 'FAIL' }) $k blocks=$blocks oldStepsInOrder=$same isValid=$($c.isValid) first='$($acts[0].name)' last='$($acts[-1].name)' coolDown=$($acts[0].config.coolDown)/$($acts[-1].config.coolDown)"
      if (-not $ok) { $problems++ }
    }
    Log "verify: $problems problem(s)"
  }
  'resume' {
    $state = Need-State $snap
    if (-not $DryRun) {
      Assert-LiveRecord $state
      if (-not $state.pausedAt) { throw "$StateFile records no pause: nothing to resume" }
    }
    if ($state.resumedAt) { throw "$StateFile was already resumed at $($state.resumedAt); refusing resume" }
    $running = @(Recorded-Running $state)
    if ($DryRun) {
      foreach ($r in $state.runners.PSObject.Properties) {
        if ($r.Value -eq 'unknown') { Log "  account $($r.Name): snapshot runner state unknown; cannot determine whether to restart" }
      }
      if ($Account -and $state.runners.$Account -eq 'unknown') { break }
    }
    $missing = @($running | ? { $_ -notin (Account-Ids $snap) })
    if ($missing.Count) { Log "  MISSING account(s) running at the snapshot: $($missing -join ', '); nothing started"; $problems += $missing.Count; break }
    if ($Account -and $state.runners.$Account -eq 'unavailable') { break }
    if ($Account -and $Account -notin $running) { throw "account ${Account}: its runner was not running in the snapshot; not started" }
    $wanted = if ($Account) { @($Account) } else { $running }
    # Accounts this and earlier resume runs saw running again.
    $done = @($state.resumedAccounts | ? { $_ })
    $changes = @(Compare-Campaigns $state $all)
    foreach ($a in $wanted) {
      $wrong = @($changes | ? { $_.Account -eq $a -and $_.Now -eq 'active' })
      if ($DryRun) {
        # Offline the current runner state is not known: the real run starts only a runner that reads idle then.
        $will = @($state.campaigns | ? { $_.account -eq $a -and $_.state -eq 'active' } | % { $_.id }) -join ','
        if ($wrong.Count) { foreach ($d in $wrong) { Log "  WOULD NOT START account ${a}: campaign $($d.Key) is active but was '$($d.Was)' in the record" }; $problems++ }
        else { Log "  WOULD runner-start account $a only if its runner reads idle at resume time (current state unknown in a dry run; snapshot: campaigns; runs campaigns $will)" }
        if ($First) { break }
        continue
      }
      $now = Get-Runner $snap $a
      if ($now -eq 'campaigns') {
        Log "  account ${a}: runner already running"
        if (-not $DryRun -and $a -notin $done) { $done += $a; Set-Field $state 'resumedAccounts' @($done); Save-State $state }
        continue
      }
      if ($wrong.Count) {
        foreach ($d in $wrong) { Log "  NOT STARTED account ${a}: campaign $($d.Key) is active but was '$($d.Was)' in the snapshot" }
        $problems++; continue
      }
      if ($now -ne 'idle') { Log "  NOT STARTED account ${a}: runner reads '$now'"; $problems++; continue }
      $will = @($state.campaigns | ? { $_.account -eq $a -and $_.state -eq 'active' } | % { $_.id }) -join ','
      if ($DryRun) { Log "  WOULD runner-start account $a (runs campaigns $will)" }
      else {
        $latest = (LH @('campaign-list', '--account-id', $a)).campaigns
        $before = @($snap.accounts.$a | % { "$($_.id):$($_.state)" } | Sort-Object) -join ','
        $after = @($latest | % { "$($_.id):$($_.state)" } | Sort-Object) -join ','
        if ($before -ne $after -or (Get-Runner $snap $a) -ne 'idle') { Log "  WARNING account ${a}: active campaigns or runner changed; start skipped"; $problems++; continue }
        $res = LH @('runner-start', '--wake', '--account-id', $a) -Write
        if ($res.runner -ne 'campaigns') { throw "account ${a}: runner reads '$($res.runner)' after runner-start" }
        Log "  account ${a}: runner started (runs campaigns $will)"
        if ($a -notin $done) { $done += $a }
        Set-Field $state 'resumedAccounts' @($done); Save-State $state
      }
      if ($First) { break }
    }
    if (-not $DryRun) {
      $left = @($running | ? { $_ -notin $done -or (Get-Runner $snap $_) -ne 'campaigns' })
      if ($left.Count) {
        Log "  runners still to start: $($left -join ', ')"
        if (-not $First -and -not $Account) { $problems++ }
      }
      else { Set-Field $state 'resumedAt' ((Get-Date).ToUniversalTime().ToString('o')); Save-State $state; Log "  every runner that was running in the snapshot runs again" }
    }
  }
}
$skipped = @($state.runners.PSObject.Properties | ? { $_.Value -eq 'unavailable' })
if ($skipped.Count) {
  Log 'SKIPPED accounts:'
  foreach ($r in $skipped) { Log "  $($r.Name): runner unavailable at snapshot" }
}
if ($problems) { Log "done with $problems problem(s)"; exit 2 }
Log "done"
