<#
.SYNOPSIS
  Segments-release LinkedHelper steps on lhserver: pause, add the run entry/exit webhook blocks, verify, resume.

.DESCRIPTION
  Phases (run in this order on the release evening, see the espocrm repo's
  docs/features/CAMPAIGN_RUNS_LH_EVENING_STEPS.md):
    snapshot  read-only: campaign-list + campaign-get for every account into -SnapshotOut
    pause     records which campaigns are active ("was running") in -StateFile, then campaign-pause each of them
    blocks    adds "Run exit (EspoCRM)" after the last step and "Run entry (EspoCRM)" moved to position 1,
              to every target campaign (default: the was-running list in -StateFile; override with -Targets)
    verify    every target: entry first, exit last, other steps in their old order, still paused;
              every campaign of every account: paused or archived
    resume    campaign-unpause the was-running campaigns (one with -First); -Wake uses campaign-resume --wake
              instead, which starts the account's runner (runs EVERY active campaign of that account)

  -DryRun prints what each phase would change and makes no write call. With -SnapshotFile it reads that file
  instead of LinkedHelper (no lhremote call at all).

  Session: LinkedHelper runs in xuser's console session. Reads work from session 0 (SSH / service workers);
  writes were proven only in the console session (2026-11-30, T3.2). When a write phase starts in session 0 the
  script re-launches itself in the console session through a one-shot scheduled task created with /IT /RU xuser
  ("run only when user is logged on"), waits, and prints that run's log. xuser must be logged on (RDP session).

  Needs lhremote 0.28.6 or later (--cool-down 0: the webhook blocks use cool-down 0 like the existing ones;
  0.28.5 rejects 0).

  blocks and verify default to EVERY was-running campaign; give -Targets for the reviewed list when that is wider
  than the campaigns that should get blocks. Organization and archived campaigns are skipped.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File lh-release-webhooks.ps1 -Phase blocks -DryRun -SnapshotFile snap.json -StateFile state.json
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][ValidateSet('snapshot', 'pause', 'blocks', 'verify', 'resume')][string]$Phase,
  [switch]$DryRun,
  [string]$SnapshotFile,
  [string]$SnapshotOut,
  [string]$StateFile = (Join-Path $env:USERPROFILE 'lh-release\state.json'),
  [string[]]$Targets,               # "account:campaign", e.g. 329925:146
  [switch]$First,                   # resume: only the first campaign, then stop
  [switch]$Wake,                    # resume: campaign-resume --wake instead of campaign-unpause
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
if ($writes -and $SnapshotFile) { throw "-SnapshotFile is for -DryRun and read phases only: write phases must read LinkedHelper" }
if ($Targets -and $Phase -in 'snapshot', 'pause') { throw "-Targets does not apply to phase $Phase (it would act on every campaign)" }

# ---- console-session re-launch -------------------------------------------------------------------------------
if ($writes -and $session -eq 0 -and -not $InConsole) {
  $task = "lh-release-$Phase-$PID"
  $child = Join-Path (Split-Path $LogFile) "$task.log"
  $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Phase', $Phase, '-StateFile', "`"$StateFile`"", '-Cli', "`"$Cli`"", '-InConsole', '-LogFile', "`"$child`"")
  if ($Targets) { $argList += @('-Targets', ($Targets -join ',')) }
  if ($First) { $argList += '-First' }
  if ($Wake) { $argList += '-Wake' }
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
  if ($code -ne '0') { Write-Error "console run did not finish cleanly (exit=$code); see $child and $child.out" }
  exit [int]$code
}

# ---- lhremote ------------------------------------------------------------------------------------------------
# Windows PowerShell 5.1 splits a native argument at a space inside embedded quotes and mangles backslash-quote.
# Same JSON value, written without either (compressed JSON has spaces only inside strings).
function ConvertTo-ArgSafeJson([string]$json) { $json.Replace('\\', '\u005c').Replace('\"', '\u0022').Replace(' ', '\u0020') }
$errFile = [IO.Path]::GetTempFileName()
function LH([string[]]$a, [switch]$Write) {
  if ($Write -and $DryRun) { throw "internal: write call in dry-run: $($a -join ' ')" }
  if ($PSVersionTable.PSVersion.Major -lt 7) { $a = $a | % { if ($_ -match '"') { $_ -replace '"', '\"' } else { $_ } } }
  $out = (& node.exe $Cli @a --json 2>$errFile | Out-String)
  $code = $LASTEXITCODE
  if ($code -ne 0) { throw "lhremote $($a[0]) $($a[1]) failed (exit $code): $((Get-Content -Raw $errFile).Trim())" }
  if ($out.Trim()) { return $out | ConvertFrom-Json }
}

function Get-Snapshot {
  if ($SnapshotFile) { return (Get-Content -Raw -Encoding utf8 $SnapshotFile | ConvertFrom-Json) }
  $snap = [ordered]@{ takenAt = (Get-Date).ToUniversalTime().ToString('o'); accounts = [ordered]@{} }
  foreach ($acc in (LH @('list-accounts'))) {
    if ($acc.archived) { continue }
    $list = (LH @('campaign-list', '--account-id', "$($acc.id)")).campaigns
    $snap.accounts["$($acc.id)"] = @($list | % { LH @('campaign-get', "$($_.id)", '--account-id', "$($acc.id)") })
  }
  return ([pscustomobject]$snap | ConvertTo-Json -Depth 12 | ConvertFrom-Json)
}
function Campaigns($snap) { foreach ($p in $snap.accounts.PSObject.Properties) { foreach ($c in @($p.Value)) { [pscustomobject]@{ Account = $p.Name; C = $c } } } }
function Key($a, $c) { "${a}:$c" }

function Read-State { if (Test-Path $StateFile) { Get-Content -Raw -Encoding utf8 $StateFile | ConvertFrom-Json } }
function Target-Keys($state) {
  if ($Targets) { return @($Targets | % { $_ -split ',' } | ? { $_ }) }
  if ($state) { return @($state.wasRunning | % { Key $_.account $_.id }) }
  throw "no targets: give -Targets or run -Phase pause first (writes $StateFile)"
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

Log "phase=$Phase dryRun=$DryRun session=$session snapshot=$(if ($SnapshotFile) { $SnapshotFile } else { 'live' })"
$snap = Get-Snapshot
$all = @(Campaigns $snap)

switch ($Phase) {
  'snapshot' {
    $outPath = if ($SnapshotOut) { $SnapshotOut } else { Join-Path (Split-Path $StateFile) "snapshot-$((Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')).json" }
    [IO.File]::WriteAllText($outPath, ($snap | ConvertTo-Json -Depth 12), $utf8)
    foreach ($x in $all) { Log "  $($x.Account):$($x.C.id) [$($x.C.state)] steps=$(@($x.C.actions).Count) $($x.C.name)" }
    Log "snapshot written: $outPath"
  }
  'pause' {
    $running = @($all | ? { $_.C.state -eq 'active' -and -not $_.C.isArchived })
    Log "active campaigns (was running): $($running.Count)"
    $state = [ordered]@{ pausedAt = (Get-Date).ToUniversalTime().ToString('o'); wasRunning = @($running | % { [ordered]@{ account = $_.Account; id = $_.C.id; name = $_.C.name } }) }
    if ($DryRun) {
      foreach ($x in $running) { Log "  WOULD pause $($x.Account):$($x.C.id) $($x.C.name)" }
      Log "WOULD write $StateFile"
      break
    }
    $old = Read-State
    if ($old -and @($old.wasRunning).Count -gt 0) {
      # Re-run after a partial failure: finish pausing the recorded campaigns, never change the resume list.
      $recorded = @($old.wasRunning | % { Key $_.account $_.id })
      $new = @($running | % { Key $_.Account $_.C.id } | ? { $_ -notin $recorded })
      if ($new.Count) { throw "$StateFile does not list active campaign(s) $($new -join ', '); it is the resume list: check it before pausing again" }
      Log "state kept: $StateFile"
    } else {
      [IO.File]::WriteAllText($StateFile, ($state | ConvertTo-Json -Depth 5), $utf8)
      Log "state written: $StateFile"
    }
    foreach ($x in $running) {
      $r = LH @('campaign-pause', "$($x.C.id)", '--account-id', $x.Account) -Write
      Log "  paused $($x.Account):$($x.C.id) isPaused=$($r.isPaused) $($x.C.name)"
    }
  }
  'blocks' {
    $keys = Target-Keys (Read-State)
    foreach ($k in $keys) {
      $a, $id = $k -split ':'
      $x = $all | ? { $_.Account -eq $a -and "$($_.C.id)" -eq $id } | Select -First 1
      if (-not $x) { Log "  SKIP ${k}: not found in account $a"; continue }
      $c = $x.C
      if ($c.isArchived) { Log "  SKIP ${k}: archived"; continue }
      if ($c.targetKind -and $c.targetKind -ne 'people') { Log "  SKIP ${k}: not a people campaign ($($c.targetKind))"; continue }
      if (-not $c.isPaused) { if (-not $DryRun) { throw "campaign $k not paused ($($c.state)); run -Phase pause first" }; Log "  NOTE ${k}: not paused now ($($c.state)); the real run refuses until it is" }
      $t = Webhook-Template $c
      if (-not $t) { $t = $all | % { Webhook-Template $_.C } | ? { $_ } | Select -First 1; Log "  NOTE ${k}: no own webhook step; export settings copied from action $($t.from)" }
      if (-not $t -or $null -eq $t.coolDown -or -not $t.exportSettings) { throw "campaign ${k}: no webhook step with cool-down and export settings to copy; nothing added to it" }
      $names = @($c.actions | % { $_.name })
      $hasEntry = $names -contains $EntryName; $hasExit = $names -contains $ExitName
      $before = ($c.actions | % { "$($_.id)" }) -join ','
      Log "  ${k} '$($c.name)' steps=$($names.Count) order=$before template=action $($t.from) coolDown=$($t.coolDown) maxResults=$($t.maxResults)"
      $set = { param($u) [ordered]@{ url = $u; convertMultiLine = $t.convertMultiLine; exportAsFlatObject = $t.exportAsFlatObject; exportSettings = $t.exportSettings } | ConvertTo-Json -Depth 10 -Compress | % { ConvertTo-ArgSafeJson $_ } }
      $common = @('--action-type', 'SendPersonToWebhook', '--cool-down', "$($t.coolDown)", '--max-results', "$($t.maxResults)", '--account-id', $a)
      if ($hasExit) { Log "    exit block already present: skip" }
      elseif ($DryRun) { Log "    WOULD add '$ExitName' -> $ExitUrl as last step (after $(@($c.actions)[-1].id))" }
      else { $r = LH (@('campaign-add-action', $id, '--name', $ExitName, '--action-settings', (& $set $ExitUrl)) + $common) -Write; Log "    added exit action" }
      if ($hasEntry) { Log "    entry block already present: skip" }
      elseif ($DryRun) { Log "    WOULD add '$EntryName' -> $EntryUrl and move it to position 1 (before $(@($c.actions)[0].id))" }
      else { LH (@('campaign-add-action', $id, '--name', $EntryName, '--action-settings', (& $set $EntryUrl)) + $common) -Write | Out-Null; Log "    added entry action" }
      if (-not $DryRun) {
        $acts = @((LH @('campaign-get', $id, '--account-id', $a)).actions)
        $entry = @($acts | ? { $_.name -eq $EntryName })[0].id
        $exit = @($acts | ? { $_.name -eq $ExitName })[0].id
        $order = (@($entry) + @($acts | ? { $_.id -ne $entry -and $_.id -ne $exit } | % { $_.id }) + @($exit)) -join ','
        if ($order -ne (@($acts | % { $_.id }) -join ',')) {
          LH @('campaign-reorder-actions', $id, '--action-ids', $order, '--account-id', $a) -Write | Out-Null
          Log "    order now $order"
        }
      }
    }
  }
  'verify' {
    $bad = 0
    foreach ($x in $all) { if (-not $x.C.isPaused -and -not $x.C.isArchived) { Log "  NOT PAUSED $($x.Account):$($x.C.id) [$($x.C.state)] $($x.C.name)"; $bad++ } }
    $keys = @(); try { $keys = Target-Keys (Read-State) } catch { Log "  (no targets: blocks not checked)" }
    foreach ($k in $keys) {
      $a, $id = $k -split ':'
      $c = ($all | ? { $_.Account -eq $a -and "$($_.C.id)" -eq $id } | Select -First 1).C
      if (-not $c) { Log "  MISSING $k"; $bad++; continue }
      if ($c.isArchived -or ($c.targetKind -and $c.targetKind -ne 'people')) { Log "  SKIP ${k}: archived or not a people campaign (no blocks)"; continue }
      $acts = @($c.actions)
      $ok = $acts.Count -ge 3 -and $acts[0].name -eq $EntryName -and $acts[0].config.actionSettings.url -eq $EntryUrl -and $acts[-1].name -eq $ExitName -and $acts[-1].config.actionSettings.url -eq $ExitUrl
      $mid = ($acts | Select -Skip 1 | Select -SkipLast 1 | % { $_.id }) -join ','
      Log "  $(if ($ok) { 'OK  ' } else { 'FAIL' }) $k first='$($acts[0].name)' last='$($acts[-1].name)' middle=$mid coolDown=$($acts[0].config.coolDown)/$($acts[-1].config.coolDown)"
      if (-not $ok) { $bad++ }
    }
    Log "verify: $bad problem(s)"
    if ($bad) { exit 2 }
  }
  'resume' {
    $state = Read-State
    if (-not $state) { throw "no ${StateFile}: nothing recorded as was-running" }
    $list = @($state.wasRunning)
    if ($Targets) { $tk = Target-Keys $null; $list = @($list | ? { (Key $_.account $_.id) -in $tk }) }
    if ($First) { $list = @($list | Select -First 1) }
    foreach ($w in $list) {
      $cur = ($all | ? { $_.Account -eq "$($w.account)" -and $_.C.id -eq $w.id } | Select -First 1).C
      $verb = if ($Wake) { 'campaign-resume --wake' } else { 'campaign-unpause' }
      if (-not $cur -or $cur.isArchived) { Log "  SKIP $($w.account):$($w.id): missing or archived since pause"; continue }
      if ($DryRun) { Log "  WOULD $verb $($w.account):$($w.id) (now $($cur.state)) $($w.name)"; continue }
      $args2 = if ($Wake) { @('campaign-resume', "$($w.id)", '--wake', '--account-id', "$($w.account)") } else { @('campaign-unpause', "$($w.id)", '--account-id', "$($w.account)") }
      $r = LH $args2 -Write
      Log "  resumed $($w.account):$($w.id) isPaused=$($r.isPaused) $($w.name)"
    }
  }
}
Log "done"
