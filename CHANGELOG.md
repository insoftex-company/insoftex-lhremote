# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

- `scripts/deploy/lh-release-webhooks.ps1`: `-DryRun` never calls lhremote and needs `-SnapshotFile`; a real pause or resume needs the record of a live snapshot with known runner states; a recorded running account that is missing stops resume, and the record is marked resumed only when every runner runs again.

## [0.28.7] — 2026-11-30

### Campaign Runner commands

- New CLI commands `runner-status`, `runner-stop` and `runner-start` (needs `--wake`) read, stop and start one account's Campaign Runner without changing any campaign. `runner-stop` never starts the runner, also not to unstick it.
- `scripts/deploy/lh-release-webhooks.ps1` pauses LinkedHelper by stopping each account's runner and never pauses, unpauses or resumes a campaign.
- Synchronized all workspace package, MCP registry and Claude plugin metadata to 0.28.7.

## [0.28.6] — 2026-11-30

### `--cool-down 0` accepted

- `campaign-add-action` and `campaign-update-action` accept `--cool-down 0` (the CLI required a positive value; the MCP tools already accepted 0). Negative, fractional, non-numeric and blank values are rejected; `--offset` now rejects a blank value too.
- New `scripts/deploy/lh-release-webhooks.ps1`: one-off segments-release steps (snapshot, pause, webhook blocks, verify, resume) with `-DryRun`.
- Synchronized all workspace package, MCP registry and Claude plugin metadata to 0.28.6.

## [0.28.5] — 2026-11-16

### Port-owner lookup works on macOS 27

- `findListeningTcpPid` (used by instance discovery to find the launcher process) now asks `lsof` on macOS/Linux instead of `pid-port`. On macOS 27.2.1, `netstat`, which `pid-port` 2.1.1 parses, prints nothing (exit 0) when spawned from Node, though it works from a shell, so every lookup failed. `lsof` still lists the sockets. `pid-port` remains the fallback when `lsof` is missing. Several owners of one port now give `null`, as on Windows.
- Windows is unchanged.
- Synchronized all workspace package, MCP registry and Claude plugin metadata to 0.28.5.

## [0.28.4] — 2026-11-16

### Archived accounts left out of `list-accounts`

- LinkedHelper can't delete an account, only archive it, and archived accounts stay in its account list. `LauncherService.listAccounts` now reports `archived` (from LH's `hidden` flag) and leaves archived accounts out unless `includeArchived` is set. New CLI flag `--include-archived`, new MCP parameter `includeArchived`; the CLI table marks archived accounts.
- **Evidence:** on the Insoftex machine (LinkedHelper 2.140.x), the one archived account had `hidden: true` and the active account `false`; no other field marked the archive. Whether the cross-workspace API (`includeAllWorkspaces`) returns `hidden` isn't verified; an account without it counts as not archived.
- **Behaviour change:** account auto-resolution (MCP tools without `accountId`, `start-instance` / `stop-instance` MCP tools without one) no longer counts archived accounts. A machine with one active and one archived account now resolves to the active one instead of failing with "multiple accounts".
- Scripts that walk every account (for example a feed loader) skip archived accounts without a change on their side.
- New `scripts/probe-account-fields.mjs`: a read-only probe of LH's in-memory account fields, secrets redacted.
- Synchronized all workspace package, MCP registry and Claude plugin metadata to 0.28.4.

## [0.28.3] — 2026-11-16

### New `hello` (MCP tool and CLI command)

- Reports which lhremote is running: version, the real path of the running copy (symlinks and Windows junctions resolved), Node.js version, platform and process id. Needs no LinkedHelper connection. Use it after a deploy or an MCP reconnect to confirm which build answers. `lhremote --version` still prints the version only.
- The version comes from the calling front end (CLI or MCP server), not from core, so it also works in the esbuild bundle.
- Synchronized all workspace package, MCP registry and Claude plugin metadata to 0.28.3.

## [0.28.2] — 2026-11-16

### New `campaign-stop-people` (MCP tool and CLI command)

- Stops people wherever they are in a campaign's sequence. For each person still in progress, it first adds an action-level exclude on every action after the one they are on. It then removes them from their current action through a live instance. Finally it reads the database back and reports per person `stopped` / `finished` / `alreadyStopped` / `notInCampaign`, with verification flags. The CLI exits with code 1 when a stop doesn't verify.
- **Why** (Insoftex WP0 T0.5, LinkedHelper 2.140.4):
  - `campaign-remove-people` removes from the campaign's first action only, so it doesn't stop a person who has moved on.
  - A campaign-level exclude doesn't stop a running person.
  - An action-level exclude drops the person when they reach that action (`result = -2`).
  - Removal from an action not yet reached writes nothing.
  - Both mechanisms survive other people's later imports and removals.
- New `CampaignService.removePeopleFromAction`, which `removePeople` now uses. New `CampaignRepository.getPeopleProgress`: the latest target-list state and the results per action.

### Documented

- `docs/linkedhelper-runtime.md` covers verified LinkedHelper behaviour and known lhremote gaps. One of them: `campaign-start` with `personIds` runs `resetForRerun`, which re-queues the person at every action and deletes their results. It also starts LinkedHelper's global runner, which runs every active campaign of the account.
- Synchronized all workspace package, MCP registry and Claude plugin metadata to 0.28.2.

## [0.28.1] — 2026-11-15

### Removed people no longer listed as queued

- `campaign-list-people` / `listPeople` showed people removed with `campaign-remove-people` as still `queued`. LinkedHelper (observed on 2.140.4) records a removal as a new `action_target_people` row with `state = -1` for the same person and action, and the old `MAX(state)` aggregation hid it. Each (person, action) now reports its latest row, and removal rows are excluded. A removed person who is imported again is listed as queued again.
- `listOrganizations` applies the same rule to `action_target_organizations`. The organization removal model is assumed to match people's; it hasn't been observed at runtime.
- Added regression tests for removal, re-import after removal, and latest-row state.
- Found in insoftex-espocrm-extension WP0 T0.5 (branch `wp0/t05-results`, `tests/wp0/t05/STATUS.md`, Test E).
- Synchronized all workspace package, MCP registry and Claude plugin metadata to 0.28.1.

## [0.28.0] — 2026-11-02

### Windows discovery and account startup

- Fixed missing account CDP ports on Windows TCP providers reporting listener state zero. PID-to-port discovery falls back to the TCP provider; reverse lookup validates listener ownership and refuses ambiguous results.
- Start accounts through LinkedHelper's native workspace/version-aware workflow when available, avoiding incompatible bundled runners and database-version initialization errors. Preserve the legacy fallback for older launchers and keep automatic campaign startup disabled.
- Added executable startup regression cases, native listener coverage, relative-path Windows entry wrappers, and deployment guidance for stale upstream MCP caches.
- Wait for Chromium's first page target before starting browser integration tests, avoiding startup races on busy Windows hosts.
- Verified 4,243 unit/integration tests, native Windows process/socket checks, CLI/MCP startup, and an authorized live account restart. See `docs/reviews/2026-11-02-windows-runtime-verification.md` for scoped evidence and data-safety limits.
- Synchronized all workspace package, MCP registry, and Claude plugin metadata to 0.28.0. This release includes the upstream integration and compatibility changes below.

### Windows stability (2026-11-01)

- Coalesced slow process scans, prevented stale cache overwrite, and bounded hidden CIM queries with a larger output buffer.
- Preserved Unicode, embedded quotes, braces, and backslashes in account identity arguments; validated CDP responses before accepting a listener.
- Refused duplicate launches after PID-exit timeouts or access-denied termination, accepted legitimate restart port reuse, and handled Squirrel bootstrap exit during shutdown.
- Replaced hardcoded-user startup helpers with shared PowerShell discovery, a startup mutex, bounded CDP checks, and recovery without automatic process termination.
- Added native Windows process, PowerShell parser, and deployed CLI/MCP startup checks to CI. Local macOS verification and remaining native checks are recorded in `docs/reviews/2026-11-01-windows-stability.md`.

### Insoftex integration (2026-11-01)

- Imported upstream through `e162cd2` while preserving Windows discovery, launcher recovery, async lifecycle tools, and organization campaigns.
- Bound explicit account selections to verified instance CDP ports, including DOM actions and retry recovery; ambiguous or mismatched selections are refused.
- Propagated lifecycle cancellation and retained single-writer ownership until cancelled work finishes unwinding.
- Serialized launcher sessions at the service boundary and acquired batch-start locks in queue-before-gate order.
- Corrected orphan scan composition, observed the readiness grace window, and revalidated candidates before confirmed termination.
- Made Windows packaging compatible with pnpm 11's non-injected workspace through legacy deployment.
- Corrected CI coverage argument forwarding and preserved the fork's generated command references.

See `docs/reviews/2026-11-01-upstream-integration.md` for the Claude review handoff, test evidence, compatibility changes, and remaining Windows/live validation.

### Added

- `@insoftex/lhremote-cli` publishes a `./run` subpath exporting `runProgram` and `runProgramBin` (#963). `runProgramBin` is the bin runner both CLI entrypoints now use: it takes a thunk rather than a built program, so the program's import and its construction both happen inside the runner's own `try`. The subpath exists because that package's `exports["."]` resolves to the program graph the bins are deliberately deferring, so reaching the runner through it would defeat the fix; `lhremote` re-exports it under its own `./run.js`, which is what keeps the two `cli.ts` files byte-identical while each loads its own program.

### Changed

- **BREAKING (runtime behavior)** — `get-post` and `get-post-engagers` now fail loudly on a corroborated-empty extraction instead of returning an empty success (#834). When the page reports a positive `commentCount` (or the reactions modal a positive total) and the scrape yields no rows, the operation raises `ExtractionFailedError`: the CLI exits `1` and MCP returns `isError: true`, where both previously returned `comments: []` / `engagers: []` alongside a success status. Calls that were silently losing data to stale selectors will now surface as errors — this is the point of the change, but it is a live behavior flip for existing callers and scripts that treat an empty list as a valid answer.
- **BREAKING (runtime behavior)** — `get-post-engagers` now also fails loudly when the reactions modal cannot be READ at all, independently of any count (#840). If no registered DOM adapter resolves the open modal it raises `DOMVariantUnsupportedError`, and if more than one claims it, `DOMVariantAmbiguousError` — where it previously coalesced "nothing read the region" with "the region held nobody" and returned `engagers: []` alongside a success status. This is a second, separate flip from the one above: it fires before the reaction total is consulted, so it does not need a contradicting count — an unreadable modal raises whatever the total reads. It is **not** reachable on a post with genuinely no reactions: such a post renders no reactions affordance, so the call returns an empty list before any modal is opened.
- **BREAKING (runtime behavior)** — `get-post-stats` now refuses a post-detail page no DOM adapter can read, instead of returning zeroes alongside a success status (#857). Binding the engagement-count read to the adapter registry makes selection's other two outcomes reachable here for the first time: no adapter claiming the page raises `DOMVariantUnsupportedError`, two or more claiming it raises `DOMVariantAmbiguousError`. The CLI exits `1` and MCP returns `isError: true` where both previously returned `reactionCount: 0, commentCount: 0, shareCount: 0`. Narrower than the two flips above, because the readiness gate already refused a persistently unclaimed page before the counts were ever read — what is new is a page that changes between the readiness poll and the extraction.
- **BREAKING (runtime behavior)** — `get-post` now refuses a post-detail page whose engagement-counts row rendered but read as all zeroes, instead of returning it alongside a success status (#951). The CLI exits `1` and MCP returns `isError: true`, the same surfaces the flips above already reach on this error class. It publishes the same three counters `get-post-stats` does, off the same extraction record, and until now ignored the flag saying whether the row they came from resolved at all — so an unreadable row produced `commentCount: 0`, which then corroborated an empty `comments: []` and returned. The container tier `get-post-stats` gained in #852 now runs here too, and runs BEFORE the cardinal check: a count read out of that row is only worth consulting once the row has been vouched for, and the diagnosis names `engagementCounts` against `countsRoot=rendered` so the repair points at the counter patterns rather than at the comment selectors. It fires whatever `commentCount` was asked for — that input skips comment loading, not counter reading, and the returned `post` carries the counters either way. Two shapes are newly loud: an all-zero read beside a resolved row, and an all-zero read beside comments that were actually scraped, which the cardinal check is structurally unable to see. Unreachable on the `sdui` dialect, whose adapter declares no counts anchor (#950).
- Legitimately empty results are deliberately unaffected by any of these flips: a post with zero comments, a post with zero reactions, and an image-only or link-only post with no body text all continue to return normally. Emptiness is rejected on exactly two grounds — a count read from the same page contradicts it, or no adapter could read the region it came from — and never merely for being empty.

### Fixed

- Both CLI bins — `lhremote` and `lhremote-cli` — printed a raw ESM crash dump instead of a diagnosed message when anything in their own import graph threw at module scope (#963). Each evaluated its whole program graph before any `try` existed, so a throw anywhere under it escaped into the loader: `@insoftex/lhremote-mcp`'s `require("../package.json")`, the MCP SDK, `zod`, `commander`, `@insoftex/lhremote-core`. The program is now loaded through a thunk invoked inside the runner's `try`, and the error formatter itself is reached by dynamic import rather than statically, so what is printed is solely what `errorMessage` renders, followed by exit `1`. Measured on the built bins with that `require("../package.json")` forced to fail: 24 lines of dump before, three after — the after-count belongs to the error, since Node renders `MODULE_NOT_FOUND` with its own require stack, and what the fix decides is that nothing else is printed alongside it. #959 had already closed this for the `lhremote-mcp` bin; `npx lhremote mcp` is the invocation the README, `packages/mcp`'s README and `.mcp.json` all give an MCP client, none of which mentions `lhremote-mcp`. `lhremote mcp`'s failure output is now byte-identical to `lhremote-mcp`'s.
- `lhremote --version` failed outright whenever the MCP server graph could not be evaluated, having no reason to load it at all (#963). The `mcp` subcommand's server import moved from module scope into the subcommand's action, so building the program no longer evaluates it: under the same forced fault, `--version` now prints `0.1.0` and exits `0` where it previously wrote 24 lines to stderr and exited `1`.
- `get-post-engagers` returned `engagers: []` with `total: 0` on **every** post served the legacy markup, no matter how many reactions it had (#840, closing the engagers half of #823). It located the reactions affordance by matching the text `"N reactions"`, but legacy renders the control's text as the bare count and puts the words in `aria-label` only — so the modal was never opened at all. The reactions modal is now bound to the DOM-variant adapter registry with a `legacy` and an `sdui` adapter, and the trigger is matched on its accessible name. Two consequences for callers: a page no registered adapter can read now raises instead of returning an empty list — recorded as its own **BREAKING (runtime behavior)** entry under *Changed* above, because it is a behavior flip and not only a fix — and a reactions-modal readiness timeout raises a typed error naming the modal instead of a generic `Error`. A post with genuinely no reactions still returns normally with an empty list.
- `get-post-stats` reported engagement counts parsed out of `document.body.textContent`, which is wrong three independent ways and silent in all three (#857, closing the last post-detail instance of #824's count-concatenation class). Under `textContent` adjacent element text nodes concatenate with **no separator**, so a counts row rendering `2` beside `41 comments` flattened to `241 comments` and the comment pattern captured `241` for a post with 41 comments — measured live. LinkedIn also renders a reaction count as a bare number with the word only on the control's `aria-label`, so a text-only read found no reactions at all and returned `0` for a post with two; and with no scope at all, the first `"<N> comments"`-shaped run **anywhere** on the page won, chrome and a comment's own counter included. The operation now evaluates the same registry-generated post-detail extraction script `get-post` does, which reads each counter from the element that renders it. The readiness seam tracked as #852 is untouched and stays open: a page whose counts region never rendered still returns zeroes.
- The reactions-modal total read required the tab label `"All (2)"` with parentheses and returned `0` against legacy's `"All 2"`, so a modal that had opened could still report a zero total next to engagers on screen. Parentheses are now optional, and the count is preferentially read from the trigger's own accessible name before the modal opens.

### Fixed

- **`find-app` no longer reports a bogus, shifting CDP port for a freshly-spawned instance** — When
  Windows WMI's `Win32_Process.CommandLine` briefly comes back `null` for a process right after it
  spawns (a known WMI quirk), process discovery now retries the scan once, after a short delay
  (`LHREMOTE_CMDLINE_RETRY_DELAY_MS`, default 500 ms), instead of immediately falling back to
  probing every TCP port the process holds and reporting whichever one happened to come back
  first as "the" CDP port. That fallback also no longer reports an unconfirmed port at all when no
  cmdline hint is available and nothing answers as CDP — it reports `cdpPort: null` — since the
  same PID could otherwise appear to have a different CDP port across successive `find-app` calls.

- **Write-path account resolution (`import-people-from-urls` and friends) no longer reports a
  running account as "instance is not running"** — `scanRunningInstances()` and `scanOrphans()`
  (`process-inspector.ts`) had their own, separately-implemented copy of the process scan that
  `find-app` uses, and it hadn't received the `cmdline: null` retry above: a freshly-spawned
  instance whose `CommandLine` WMI hadn't populated yet would resolve as `accountId: null` instead
  of its real account id, so `resolveInstancePort` (`instance-context.ts`) — which matches running
  instances by account id — could never find it and threw `InstanceNotRunningError` for an account
  that was, in fact, running. The scan-and-retry logic used by `find-app` is now shared
  (`gather-lh-processes.ts`) between both code paths so this class of bug can't drift out of sync
  between them again. `scanOrphans()`'s CDP-port fallback was aligned the same way as `find-app`'s
  (`cdpPort: null` instead of an unconfirmed guess) to avoid the same failure mode there.

## [0.24.0] — 2026-07-01

### Added

- **Campaign target verification by LinkedIn URL** — `campaign-list-people` now supports
  `--urls` and `--urls-file` on the CLI, with matching MCP support underneath.  The operation
  parses LinkedIn profile URLs into public IDs, filters campaign people against those IDs,
  returns matched entries plus unresolved URLs, and is covered by unit and end-to-end tests.
  ADR-010 documents the decision and tradeoffs.

- **Regression coverage for launcher and campaign edits** — Added a multi-instance detection
  regression test for the "launcher CDP down" case and an end-to-end test that verifies campaign
  action reordering still behaves correctly after edits.

- **Broader visit-profile end-to-end coverage** — Added tests for URL-based profile visits and
  for failure handling when a bad `personId` is supplied, including verification that the
  instance remains connectable after the failed action.

### Fixed

- **Launcher CDP port discovery is more reliable when the launcher is degraded** — Instance and
  app discovery now better distinguish real instance endpoints from launcher or non-instance CDP
  targets when multiple processes are present or the launcher CDP is unavailable.  Status and
  discovery flows now classify running instances more accurately in that failure mode.

- **`visit-profile` no longer reports false success on failed ephemeral execution** — When the
  ephemeral campaign service returns `success: false`, the operation now throws a
  `CampaignExecutionError` instead of returning stale profile data as though the action succeeded.

- **Ephemeral cleanup clears leftover LinkedHelper dialogs** — After `safeStop()`,
  `EphemeralCampaignService.cleanup()` now performs a best-effort popup-dismiss sweep so action
  failure dialogs do not poison the next ephemeral run.

- **`visit-profile` API surface now matches sibling ephemeral action tools** — `keepCampaign`
  and `timeout` are now accepted and forwarded consistently through core and MCP layers, with
  tests covering the passthrough behavior.

### Changed

- **Version surface advanced to `0.24.0`** — The workspace package manifests, package-specific
  manifests, plugin/server metadata, and staging dist manifest now advertise the same feature
  release version.

## [0.23.2] — 2026-06-23

### Fixed

- **Launcher-CDP contention eliminated** — All launcher CDP sessions now pass through a single
  in-process async gate (`withLauncherCDPGate`) so that at most one session is open at any
  moment.  `list-accounts`, `start-instance`, `stop-instance`, `ensure-instances`, and the
  stop/start phases of `restart-instance` each acquire the gate before connecting and release it
  immediately after disconnecting.  Concurrent in-process tools no longer collide at the CDP level.

- **Restart hold window shrunk from minutes to seconds (F2)** — `restart-instance` previously
  held the launcher CDP connection for the entire operation (~2 m 15 s), blocking all other
  launcher-dependent tools.  The connection is now opened only for the individual stop RPC and
  start RPC, and released immediately after each.  The PID-exit wait and connectable-poll run
  with no launcher connection held.  A clean uncontended restart now completes in well under 15 s.

- **Contention-resilient acquisition (F3)** — `LauncherService.reconnect()` previously passed
  the full remaining budget as the per-iteration `resolveAppPort` timeout, allowing one stalled
  port scan to consume the entire 60 s budget.  Each iteration now caps the resolve timeout at
  5 s so the retry loop remains responsive across up to 12 attempts within the budget.  Under
  external-client contention (e.g. a concurrent CLI session), `restart-instance` backs off and
  retries rather than hard-failing.

- **Reconnect loop now retries when launcher port is temporarily absent** — When the launcher
  briefly drops its CDP port after processing a write op (stop/start), `resolveAppPort` inside
  `LauncherService.reconnect()` threw `LinkedHelperUnreachableError`, which propagated
  immediately out of the retry loop — burning only one 5 s scan instead of the full 60 s budget.
  The loop now catches `LinkedHelperUnreachableError` from `resolveAppPort`, pauses 500 ms,
  and retries within the remaining budget.  `LinkedHelperNotRunningError` (launcher process gone)
  still propagates immediately.  Only the F3 cap-related fix was shipped in 0.23.2 initially;
  this completes the intent of that fix.

- **Integration test suites skip gracefully when Playwright Chromium is absent** — The four
  CDP/DOM integration test suites previously threw at the suite level when the Chromium binary was
  not installed, causing `pnpm test` to exit non-zero.  They now use `describe.skipIf` so the
  suite is skipped rather than failed.  CI still installs Chromium via `playwright install`, so
  integration coverage is unaffected there.

- **Granular restart progress (F4)** — `restart-instance` now emits a progress message at every
  sub-step: `scanning-instances` → `acquiring-launcher (stop)` → `stopping <accountId>` →
  `waiting-for-exit` → `acquiring-launcher (start)` → `starting` → `waiting-for-connectable`
  → `verifying` → `verified` (or `verified=false`).  A ~2 min gap between progress messages
  is no longer possible.

## [0.23.1] — 2026-06-23

### Fixed

- **Long-running server could not acquire launcher CDP after prior ops** — `CDPClient` had a
  fire-and-forget auto-reconnect that ran after any unexpected WebSocket close.  When
  `LauncherService.reconnect()` replaced the old `CDPClient` with a fresh one, the orphaned old
  client's background reconnect would eventually succeed (after the new connection was properly
  disconnected in the operation's `finally` block), grabbing the launcher's CDP target
  indefinitely.  All subsequent `acquireLauncherWithRecovery` calls saw
  `webSocketDebuggerUrl: null` ("another debugger may be attached") and busy-looped in
  `reconnect()` for the full 60-second budget before failing with "LinkedHelper is running but
  CDP is not reachable."  Fresh CLI processes worked because they had no orphaned
  `CDPClient`s.  Fix: removed `CDPClient` auto-reconnect entirely — `LauncherService` and
  `withLauncherRecovery` manage all reconnection explicitly.  Also added a 500 ms pause
  between `reconnect()` loop iterations to prevent busy-looping when the target is
  momentarily taken.

## [0.23.0] — 2026-06-23

### Added

- **Async operation model (T2)**: Long-running tools (`restart-instance`, `ensure-instances`,
  `start-instance`, `stop-instance`, `launch-app`, `quit-app`) now use a 2-second grace window.
  If the operation completes within 2 s it returns synchronously; otherwise it returns
  `{ status: "in_progress", operationId }` immediately and continues in the background.
  Three new MCP tools manage async operations:
  - `get-operation` — poll a running or completed operation by ID
  - `cancel-operation` — request cancellation; ongoing work is aborted via `AbortSignal`
  - `list-operations` — enumerate active and recently completed operations (10-min TTL)

- **MCP progress & cancellation (T4)**: All async operation work functions receive a merged
  `AbortSignal` that is triggered by either operation cancellation or the MCP
  `notifications/cancelled` message for the originating request.

- **Flap-tolerant launcher acquisition (T3)**: `acquireLauncherWithRecovery` now accepts and
  threads an `AbortSignal` through all recovery and wait functions.  `AbortSignal` also added
  to `resolveAppPort`, `waitForPidExit`, `waitForConnectable`, and `LauncherService.reconnect`.

### Changed

- **Non-blocking startup (T1)**: MCP `initialize` / `tools/list` perform zero I/O — all tool
  registrations are synchronous.  Launcher connections are established lazily on the first
  tool call, not at registration time.

- Single-writer semantics: tools that mutate launcher state check `getActiveWriteOp()` at
  entry and reject concurrent mutating calls with a clear error.

## [0.22.2] — 2026-06-22

### Fixed

- **`restart-instance` survives the launcher CDP drop it triggers (root cause fix)**: Three
  composable defects caused `restart-instance` (and siblings) to fail with the legacy
  `LinkedHelperUnreachableError` string even though the instance restarted successfully.
  All three are now closed:

  - **F1 — Launcher-independent restart verification**: `restartInstance` steps 4–6 now
    decouple "issue the start command" (needs launcher CDP briefly) from "verify the result"
    (must not need the launcher).  After the start command is issued, verification falls
    through to `waitForConnectable`, which uses `scanRunningInstances` / pure OS process
    inspection — no launcher CDP required.  The op can return `restarted:true, verified:true`
    while the launcher is still flapping.  Previously a `{status:"timeout"}` from
    `startInstanceWithRecovery` (caused by `discoverInstancePort` failing after the launcher
    port-hopped) produced an immediate early return with `verified:false`, even though the
    instance was running and connectable.  `RestartInstanceResult` gains an optional `note`
    field for the rare case where the launcher never recovered and process inspection is the
    sole information source.  The same process-inspection fallback is applied to
    `start-instance` (MCP tool) and `ensure-instances` (Phase 2).

  - **F2 — Resolve+connect+reconnect as one recoverable unit**: `acquireLauncherWithRecovery`
    previously called `resolveLauncherPort` (with its full 30 s retry budget) **outside** the
    `try { connect() } catch { reconnect() }` block, so a `LinkedHelperUnreachableError` thrown
    during port resolution bypassed recovery entirely.  The fast-path resolve call now uses
    `retryTimeout=0` (single scan, immediate fail) inside the function; any
    `LinkedHelperUnreachableError` from either resolve or connect is handled identically: fall
    to `reconnect()`, which re-discovers the launcher's current port fresh on each attempt
    (never pinned to a stale port like 49238) and retries with back-off up to the full budget.
    `LinkedHelperNotRunningError` still propagates immediately.

  - **F3 — Longer recovery budget**: `DEFAULT_LAUNCHER_RECOVERY_TIMEOUT_MS` raised from 30 s
    to **60 s** (also honoured by `LHREMOTE_LAUNCHER_RECOVERY_TIMEOUT_MS`), covering the
    observed worst-case port-hop window.  `reconnect()` passes this budget directly to
    `resolveAppPort` so the per-iteration discovery window matches the overall cap.

## [0.22.1] — 2026-06-22

### Fixed

- **Launcher write ops no longer fail instantly on a CDP blip (Bug 1)**: `restart-instance`,
  `start-instance`, `stop-instance`, `ensure-instances`, and `list-accounts` previously
  performed a single raw `connect()` call before entering the queue; if the launcher
  dropped CDP during that window the operation failed immediately with the legacy
  "Relaunch LinkedHelper with --remote-debugging-port" error instead of recovering.
  All five tools now call `acquireLauncherWithRecovery`, which re-discovers the
  launcher's current port via process inspection and retries the connection with the
  same 30 s cap as the existing operation-level `withLauncherRecovery`.  Callers use
  `launcher.currentPort` (new getter on `LauncherService`) to get the live port after
  potential recovery, so downstream ops (`discoverInstancePort`, settle barriers) always
  reference the right port.  The legacy error now only surfaces when recovery genuinely
  fails past the cap.

- **Non-ASCII / emoji names no longer mangled to `????` in `check-status` (Bug 2)**:
  `gather-raw-processes.ts` now prepends
  `[Console]::OutputEncoding = $OutputEncoding = [System.Text.Encoding]::UTF8;`
  to the PowerShell `Win32_Process` query.  Windows PowerShell 5.x defaults to OEM
  encoding; without this, multi-byte characters (e.g. the 🇺🇦 emoji in account names)
  were replaced with `?` before Node.js read them.  `list-accounts` (DB-sourced) was
  unaffected; this fix aligns `check-status` to show the same names.

## [0.22.0] — 2026-06-22

### Added

- **`restart-instance` MCP tool and CLI command (T3)**: Recycles a single stuck
  instance — stop → wait for PID exit → start → wait until connectable →
  verify `--app-id` match on a distinct port. Idempotent: no-op when already
  healthy unless `force:true`. Only the target account's process is touched;
  all other instances keep running. Returns
  `{ accountId, restarted, oldPid, newPid, cdpPort, verified, launcherRecovered }`.
- **Launcher operation queue (T1)**: All write/lifecycle operations
  (`start-instance`, `stop-instance`, `restart-instance`, `launch-app`,
  `quit-app`, and each internal start within `ensure-instances`) are serialised
  through a single in-process async mutex. After each op, a settle barrier waits
  for the launcher CDP to be reachable again and (for starts) the target instance
  to become connectable, before releasing the queue for the next operation. Converts
  "rapid starts → launcher drop → cascade" into "op → settle → op".
- **Instance readiness model (T2)**: `InstanceReadinessTracker` tracks per-PID
  state across successive scans; distinguishes `connectable | starting | degraded |
  stuck`. `waitForConnectable(accountId, opts)` polls until the account's instance
  is connectable on a real distinct port (or timeout), with optional cheap
  `isCdpPort` re-probe when a known port is supplied. `check-status` now includes
  a `readiness` field per instance.
- **Process inspection cache (T6)**: `gatherRawProcesses` results are cached for
  ~1 500 ms (configurable via `LHREMOTE_INSPECTION_CACHE_TTL_MS`) to avoid
  redundant Win32_Process WMI queries during poll loops. Cache is invalidated
  immediately after every lifecycle op via `invalidateProcessCache()`.
- **`waitForPidExit(pid, timeoutMs?)` (T5)**: Polls until a PID fully exits using
  signal-0 probing; used by `restart-instance` and the hardened `stop-instance`.
- **`docs/instance-stability.md`**: Explains the launcher-queue + readiness model,
  grace-window/transient-vs-stuck semantics, all config knobs with defaults and
  rationale, and the read-vs-write reliability boundary.

### Changed

- **`start-instance` (T5)**: Routes through the launcher queue; the settle barrier
  waits for the launcher to recover and the instance to become connectable before
  the next queued op can start. Verification uses `waitForConnectable` so a
  phantom/duplicate port is only declared `verified:false` after the full
  connectable timeout.
- **`stop-instance` (T5)**: Routes through the launcher queue; waits for the
  instance port to disappear via `waitForInstanceShutdown` before returning.
- **`ensure-instances` (T4)**: Each internal start is serialised through the
  launcher queue with a settle barrier between accounts (no more cascade).
  Verification uses parallel `waitForConnectable` in Phase 2 so accounts that
  take longer to settle are not mis-reported as `verified:false`. An unlicensed
  account with no process ever appearing is now reported as `status:"failed"` with
  a clear reason rather than a phantom success.
- **`check-status`**: `instances[]` entries now include `readiness:
  "connectable"|"starting"|"degraded"|"stuck"` alongside existing fields.

### Configuration (T7)

All new timings ship with sane defaults and are overridable via environment variables:

| Env var | Default | Meaning |
|---------|---------|---------|
| `LHREMOTE_GRACE_WINDOW_MS` | 30 000 | Grace window before a non-connectable instance is considered `stuck` |
| `LHREMOTE_CONNECTABLE_TIMEOUT_MS` | 45 000 | `waitForConnectable` overall timeout |
| `LHREMOTE_CONNECTABLE_INTERVAL_MS` | 1 500 | Poll interval inside `waitForConnectable` |
| `LHREMOTE_SETTLE_BARRIER_TIMEOUT_MS` | 30 000 | Queue settle barrier timeout |
| `LHREMOTE_INSPECTION_CACHE_TTL_MS` | 1 500 | Process inspection cache TTL |
| `LHREMOTE_LAUNCHER_RECOVERY_TIMEOUT_MS` | 30 000 | (existing) Launcher recovery cap |

## [0.21.0] — 2026-06-21

Baseline: upstream 0.20.1. This fork branches above upstream to eliminate the
`0.3.x < 0.20.1` semver confusion. All changes below are relative to upstream
0.20.1.

### Added

- **Launcher CDP auto-recovery (F3)**: before any launcher-dependent operation
  (`list-accounts`, `start-instance`, `stop-instance`, `list-workspaces`, …)
  the service detects an unreachable CDP endpoint and automatically re-discovers
  the launcher's current debugging port (dynamic; never assumed to be 9222) then
  reconnects with exponential backoff up to a configurable cap (default 30 s).
  Results include a `launcherRecovered: boolean` field so callers know a
  recovery took place.
- `LauncherService.reconnect(options?)` — explicit reconnect with port
  re-discovery and bounded backoff; cap configurable via `timeoutMs` option or
  `LHREMOTE_LAUNCHER_RECOVERY_TIMEOUT_MS` env var.
- `withLauncherRecovery(launcher, op, options?)` utility exported from core —
  runs an operation, catches launcher-CDP errors, calls `reconnect()` once, and
  retries; returns `{ result, launcherRecovered }`.
- Self-contained ESM bundle (`dist-bundle/lhremote-mcp.mjs`) and matching
  `.mcpb` package (`dist-mcpb/lhremote-0.21.0.mcpb`) for durable Claude
  Desktop extension deployment that does not depend on workspace symlinks.
- `docs/packaging.md` — how to rebuild the bundle and `.mcpb`, install steps,
  and the invariant that the shipped manifest must point at the bundled path.

### Fixed

- **Instance visibility (R1–R5)** (backport from 0.3.1): `check-status`
  `instances[]` now reflects OS-process-inspected running processes only
  (Win32_Process on Windows), not the full 7-account launcher roster.
  `instances[].cdpPort` / `connectable` carry live-probe values. Identity
  parsed from `--app-id`/`--user-li-id`/`--user-li` only; `--lh-account`
  (license-owner decoy) is ignored. Instances array remains correct when
  launcher CDP is unreachable.
- **Name-resolution** (backport from 0.3.1): `find-app` role classification
  uses `--type=` presence for helper-child detection and `resources\out\` path
  for instance main processes; `helperChildCount` added per entry.

### Security

- Command-line secrets (`--app-credentials`, `--upstream-proxy`, `--sentry` DSN,
  `socks5://` proxy URLs, encrypted passwords) are never captured, stored, or
  surfaced in any tool output, log, or auto-recovery path.

## [0.3.1] — 2026-06-21

### Fixed

- `check-status` `instances[]` now reflects only genuinely running processes from OS process inspection (Win32_Process on Windows), not all 7 configured accounts from the launcher roster (R1)
- `instances[].cdpPort` and `instances[].connectable` now carry real values from live process probing instead of always being `null` (R2)
- Instance identity (`accountId`, `name`, `email`) is parsed from `--app-id`/`--user-li-id`/`--user-li` only — `--lh-account` (license-owner decoy, identical across all instances) is now explicitly ignored (R3)
- `instances[]` remains correct when the launcher CDP is unreachable; `launcher.reachable` is a separate flag (R4)
- `find-app` role classification: `--type=` present → `helper-child` (excluded by default); `resources\out\` path → `instance`; otherwise `launcher`; added `helperChildCount` per entry (R5)

### Added

- `gather-raw-processes` shared utility — abstracts OS process listing with cmdlines (Win32_Process via PowerShell on Windows; ps-list `cmd` on other platforms)
- `FindAppOptions.includeHelpers` — opt-in to show helper-child processes in `find-app` output (CLI `--verbose` flag)
- `StatusReport.instances` — authoritative process-inspection-based array (same data as `runningInstances`, which is retained for backward compatibility)
- `docs/instance-visibility.md` — process taxonomy, cmdline identity fields, `--lh-account` trap, redaction requirements

### Security

- Command line secrets (`--app-credentials`, `--upstream-proxy`, `--sentry` DSN) are never captured, stored, or returned in any tool output or log

## [0.9.0] — 2026-04-01

### Added

- Humanization layer for all LinkedIn interactions — Gaussian delay distribution, page settling, humanized mouse movement via LH's VirtualMouse, click jitter, scroll randomization, post-action dwell, character-aware typing cadence with word/sentence boundary pauses, CDP fallback mouse path, session-level pacing with cool-down and micro-breaks, idle mouse drift, pre-focus hover, reading simulation, and humanized retries
- Smart port resolution with direct instance connection — auto-discovers instance CDP port without manual configuration
- Dialog dismissal on LauncherService (`dismissInstanceDialog`, `stopInstanceWithDialogDismissal`)
- `connectUiOnly()` on InstanceService for partial-start resilience
- `CDPClient` export from `@insoftex/lhremote-core`

### Changed

- Feed posts now use URL as primary identifier (URN dropped)
- Feed and post operations migrated from Voyager API interception to DOM scraping for LinkedIn SSR compatibility
- `FeedPost.url` is now nullable with automatic retry URL extraction
- Explicit `cdpPort` required for non-loopback host connections
- CLI no longer defaults `cdpPort` to `DEFAULT_CDP_PORT`

### Fixed

- Override `ELECTRON_RUN_AS_NODE` to restore CDP connectivity on LinkedHelper v2.113.9+
- Prevent health check infinite recursion and fix campaign runner start sequence
- Detect wrong CDP port and classify launcher vs instance processes
- Wire dialog-aware stop into `forceStopInstance` and crash recovery
- Use webpack account service cache for `listAccounts` performance
- Discover instance port before popup detection in `get-errors` and `dismiss-errors`
- Add `Array.isArray` guard in `discoverTargets`
- Remove dead VoyagerInterceptor code

## [0.8.0] — 2026-03-22

### Added

- `visit-profile` tool for visiting a LinkedIn profile as a standalone action
- `get-feed` tool for fetching the LinkedIn home feed
- `get-profile-activity` tool for viewing a profile's recent activity
- `search-posts` tool for searching LinkedIn posts
- `get-post` tool for retrieving single post details with comments
- `get-post-stats` tool for post engagement statistics
- `get-post-engagers` tool for listing users who engaged with a post
- `react-to-post` tool for reacting to LinkedIn posts
- `comment-on-post` tool for commenting on LinkedIn posts
- `like-person-posts` tool for liking a person's recent posts
- `message-person` tool for sending direct messages
- `send-invite` tool for sending connection invitations
- `send-inmail` tool for sending InMail messages
- `endorse-skills` tool for endorsing a person's LinkedIn skills
- `enrich-profile` tool for enriching stored profile data via VisitAndExtract
- `follow-person` tool for following LinkedIn profiles
- `remove-connection` tool for removing LinkedIn connections
- `get-action-budget` tool for querying daily action budget usage
- `get-throttle-status` tool for checking LinkedIn throttle status
- `campaign-erase` tool for permanent campaign deletion (bypasses soft delete)
- `dismiss-errors` tool for clearing instance UI error popups
- Instance UI popup detection via CDP with visibility filtering and cross-strategy deduplication
- Health checker integration for automatic instance popup detection
- Ephemeral campaign service for executing individual actions without persistent campaign setup
- DOM automation primitives for LinkedIn WebView interaction
- Voyager API interceptor for capturing LinkedIn API responses
- LinkedIn CSS selectors registry for robust element targeting

### Changed

- `campaign-delete` gained `hard` option for permanent deletion alongside the default soft delete
- `get-errors` enhanced to include instance UI popups
- `query-profile` gained URL-based lookup support

### Fixed

- Null school handling in profile data extraction
- Poll `canCollect` after navigation instead of single check
- Bound poll delay to remaining deadline time

## [0.7.0] — 2026-03-20

### Added

- `build-linkedin-url` tool for constructing LinkedIn URLs from entity types, reference data, and search parameters
- `resolve-linkedin-entity` tool for resolving LinkedIn entity identifiers to names and metadata
- `list-linkedin-reference-data` tool for listing LinkedIn reference data (industries, regions, company sizes, etc.)
- LinkedIn URL builder service with boolean expression support for complex search queries
- LinkedIn search URL builder for Sales Navigator advanced searches

### Fixed

- Navigate LinkedIn webview to source URL before collection
- Respect `force` flag in `launch-app` when a connectable app already exists
- Resolve Node.js execution context for launcher CDP injection

## [0.6.0] — 2026-03-17

### Added

- `list-collections` tool for listing LinkedHelper collections (Lists)
- `create-collection` and `delete-collection` tools for collection CRUD operations
- `add-people-to-collection` and `remove-people-from-collection` tools for managing collection membership
- `collect-people` tool for collecting people from LinkedIn pages into campaigns
- `import-people-from-collection` tool for importing collection members into a campaign
- `CollectionService` for LinkedHelper collection management via IPC
- Source type registry for LinkedIn page URL detection and classification

## [0.5.0] — 2026-03-17

### Added

- `LinkedHelperUnreachableError` to distinguish "LH not running" from "LH running but CDP unreachable"
- Proactive process conflict detection in `AppService.launch()` — prevents spawning duplicate LinkedHelper instances
- `force` option for `AppService.launch()` and `launch-app` MCP tool to kill stale processes before relaunching
- Process-level detection in `checkStatus()` when launcher is unreachable — reports discovered PIDs in `StatusReport`
- `LauncherService.connect()` now throws `LinkedHelperUnreachableError` (with PIDs) instead of the misleading `LinkedHelperNotRunningError` when LH processes are detected
- MCP error mapping for `LinkedHelperUnreachableError` with actionable restart guidance

## [0.4.0] — 2026-03-03

### Added

- `query-profiles-bulk` tool for batch profile lookups by multiple person IDs
- `campaign-remove-people` tool to remove targets from a campaign
- `campaign-update-action` tool for updating action settings
- `campaign-list-people` tool to enumerate campaign targets
- `includePositions` option for `query-profile` to include career history (positions)
- Profile data included in `campaign-status` results

### Fixed

- `scrape-messaging-history` now requires `personIds` parameter — previously crashed with empty config when no person IDs were provided
- Runtime validation for empty `personIds` at the core operation boundary

## [0.3.0] — 2026-03-02

### Added

- `includeHistory` option for `query-profiles` to search across past positions (company history), not just current employer
- Automatic chunking for `import-people-from-urls` — large URL sets are split into batches of 200 with aggregated results
- Rate limiting guidance section in Getting Started guide with recommended daily limits for VisitAndExtract campaigns
- Rate limiting note in `VisitAndExtract` action type description (surfaced by `describe-actions`)

### Changed

- Replaced SHA-pinned GitHub Actions with major version tags for readability and reduced Dependabot noise
- Added MCP Registry metadata for tool discoverability

## [0.2.2] — 2026-02-19

### Added

- Detection and surfacing of LinkedHelper UI errors, dialogs, and blocking popups
- Claude Code plugin packaging for IDE integration

### Fixed

- Missing `created_at` in `moveToNextAction` INSERT causing database errors
- Test fixture schema alignment with real LinkedHelper database

### Changed

- Removed unused `InstanceService.navigateToProfile` method
- Removed unused `InstanceService.triggerExtraction` method

## [0.2.1] — 2026-02-16

### Fixed

- Database opened read-only in `campaign-create` and `campaign-start` operations, causing "attempt to write a readonly database" errors
- Campaign config format documentation in MCP skill showing internal field names instead of portable document format

## [0.2.0] — 2026-02-16

### Added

- `campaign-create` tool for creating campaigns from YAML/JSON definitions with action chains
- `campaign-get`, `campaign-list`, `campaign-delete` tools for campaign CRUD operations
- `campaign-export` tool for exporting campaigns to YAML/JSON format
- `campaign-status` tool for querying campaign execution state
- `campaign-start` and `campaign-stop` tools for controlling campaign execution
- `campaign-update` tool for modifying existing campaigns
- `campaign-retry` tool for retrying failed campaign actions
- `campaign-move-next` tool for advancing campaign queue position
- `campaign-statistics` tool for campaign execution metrics
- `import-people-from-urls` tool for bulk-importing LinkedIn profiles into campaigns
- `campaign-add-action`, `campaign-remove-action`, `campaign-reorder-actions` tools for managing campaign action chains
- `campaign-exclude-list`, `campaign-exclude-add`, `campaign-exclude-remove` tools for campaign-action-level exclusion management
- `query-messages` tool for searching LinkedIn messaging history
- `scrape-messaging-history` tool for extracting full conversation threads
- `check-replies` tool for detecting new message replies
- `query-profile` tool for looking up profile data by URL or slug
- `query-profiles` tool for searching across stored profiles
- `describe-actions` tool for listing available LinkedHelper action types with configuration schemas
- `find-app` tool for detecting running LinkedHelper instances
- Campaign YAML/JSON format for portable campaign definitions
- Campaign database repository with CRUD and queue reset operations
- CampaignService for campaign lifecycle and execution management
- Action execution service for running LinkedHelper actions programmatically
- Action types catalog with advanced configuration schemas for all LinkedHelper action types
- `MessageRepository` for conversation and message database access
- `CampaignFormatError` integrated into domain error hierarchy
- URL validation for `navigateToProfile` to reject malformed LinkedIn URLs
- URL scheme validation in `CDPClient.navigate()` to reject non-HTTP(S) schemes
- Security warnings for `allowRemote` CDP parameter
- Claude Code plugin with `lhremote-mcp` skill for IDE integration
- SPDX license headers on all source files
- ESLint rule to enforce SPDX license headers on new files
- Dependency license compatibility check in CI
- CODEOWNERS for security-sensitive files
- Issue templates for bug reports and feature requests
- Dependabot configuration for automated dependency updates
- CONTRIBUTING guide with development setup instructions
- Getting started guide
- Architecture Decision Records (ADRs)
- Security documentation for localhost trust model, loopback validation, and MCP trust model
- npm provenance attestation for release publishing
- GitHub Pages documentation site built via pandoc on every CI run
- Test coverage reporting with Codecov integration and coverage thresholds

### Changed

- Replaced `better-sqlite3` with Node.js built-in `node:sqlite` module
- Extracted operations layer for 21 MCP/CLI tools, reducing duplication between CLI and MCP
- Decomposed `CampaignRepository` into focused repositories
- Enriched error reporting in `checkStatus` and CDP reconnection
- Exported `WrongPortError` from public API
- Pinned GitHub Actions to commit SHAs for supply-chain security
- Added `timeout-minutes` to all CI workflow jobs
- Moved E2E tests out of core to dedicated package
- Exported `DEFAULT_CDP_PORT` constant for consistent usage across packages
- Converted root devDependencies to pnpm workspace catalog refs
- Added `fail-fast: false` to CI matrix strategy
- Pinned npm version in release workflow
- Added license-check to release validation job

### Fixed

- Bare `parseInt` usage on `--max-results` CLI option (now uses explicit radix)
- Removed unused options from `launch-app`/`quit-app` CLI commands
- Windows compatibility for pnpm execution in CI scripts
- Explicit timer advancement for polling tests
- LIKE wildcard escaping for search queries
- Pagination for merged multi-database results in `query-profiles`

### Removed

- `visit-and-extract` tool and `ProfileService` — replaced by `query-profile` and `query-profiles` for data access, and campaign tools for automation

## [0.1.0] — 2026-02-04

### Added

- Unified `lhremote` meta-package combining CLI and MCP server into a single `lhremote` command with `mcp` subcommand
- `visit-and-extract` tool for visiting LinkedIn profiles and extracting structured data (name, positions, education, skills, emails)
- `check-status` health check tool for verifying LinkedHelper connection, running instances, and database state
- `start-instance` and `stop-instance` tools for managing LinkedHelper instances per LinkedIn account
- `launch-app`, `quit-app`, and `list-accounts` tools for application and account management
- MCP server with stdio transport for integration with Claude Desktop and other MCP clients
- CLI with human-readable and JSON output modes
- CDP client with WebSocket transport and target discovery
- SQLite database client for read-only access to LinkedHelper profile data
- Service layer for app lifecycle, launcher communication, instance management, and profile extraction
- E2E test infrastructure with real LinkedHelper integration
- Unit and integration test suites with mocked CDP protocol and headless Chromium

### Fixed

- Parallelized CDP discovery and hardened E2E test reliability
