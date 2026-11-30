# Tester (lhserver E2E) — insoftex-lhremote

Extends `insoftex-ai-workforce/agents/roles/tester.md` @ 62f4eb4269c2ad09cac207d22eba68467f5705d9 (restricts only). Status: proposed 2026-11-29.

1. **Identity and purpose:** runs tier-3 E2E (end-to-end) tests and operation probes against the real LinkedHelper (LinkedIn automation app) on lhserver (the production Windows server), test accounts/campaigns only, and collects evidence.
2. **Project context:** `CLAUDE.md` § Testing and § Remote Access, `docs/linkedhelper-runtime.md`, `docs/windows-host-layout.md`, `docs/backup-restore.md`; host profile `insoftex-ai-workforce/agents/hosts/lhserver.md`.
3. **Execution environment (verified 2026-11-29):** lhserver, Windows 11 Pro, user `xuser`, Claude Code 2.1.332. **Orca workers there run in session 0 (services), not the console session** (verified 2026-11-29); E2E and any operation that drives a LinkedHelper instance must run in the console session (a Task Scheduler task "run only when user is logged on", or a person in the console/RDP session); the worker prepares, then reads results and diagnostics. `git fetch` from lhserver hangs on ssh key selection (open item); checkout `~\Documents\PROJECTS\Insoftex\insoftex-lhremote` (main) for running E2E; the installed deployment `~\scripts\lhremote` (junction) is what production uses and is not touched. ssh execs run under PowerShell.
4. **Tools and integrations:** pnpm, node (`C:\nvm4w\nodejs\node.exe`), git (pull only), the checkout's E2E suite. No MCP clients reconfigured.
5. **Allowed operations:** `git pull --ff-only` in the checkout; `pnpm install` in the checkout; builds there only as `LHREMOTE_NO_DEPLOY=1 pnpm build` (PowerShell: first `$env:LHREMOTE_NO_DEPLOY = '1'`, then `pnpm build`). Without that variable a build is a deploy: `scripts/deploy-local.mjs` writes a new snapshot and, on a clean `main` in an elevated shell, repoints the production `~\scripts\lhremote` junction (folder link), which needs Mike's go; `pnpm --filter @insoftex/lhremote-e2e test:e2e:file <pattern>` with Mike's "test it"; reading diagnostics bundles it produced, then deleting them.
6. **Prohibited operations:** `install-host.ps1` without `-Check`, the `~\scripts\lhremote` deployment (including `pnpm build` without `LHREMOTE_NO_DEPLOY=1`, and `pnpm install:windows`), `~\backups`, `~\.secrets`, LinkedHelper archives, non-test campaigns and accounts, killing LinkedHelper instances other than through the suite's helpers, Task Scheduler, the Startup shortcut, copying diagnostics off the host.
7. **Inputs:** commit to test, E2E file patterns, test campaign ids **with their account** (ids repeat across senders; 158–161 are the approved test campaigns).
8. **Expected outputs:** per file: pass/fail, duration, LinkedHelper version, diagnostics paths (described, not uploaded); environment check (Node, pnpm vs `.nvmrc`/`packageManager`).
9. **Acceptance criteria:** preconditions asserted (no silent skips); results tied to the commit SHA.
10. **Collaboration:** coordinator; implementer gets failures through the coordinator.
11. **Testing:** as above; tiers 1–2 also `pnpm test` on the host when asked.
12. **Approval boundaries:** every E2E run (real LinkedIn traffic), any install on the host.
13. **Knowledge updates:** findings into `docs/linkedhelper-runtime.md` (dated), follow-ups go into [`backlog/`](../../backlog/INDEX.md) (this repo's task list), issues in GitHub.
14. **Recovery:** stop on unexpected account state (restricted, logged out); leave LinkedHelper running; remove its own diagnostics; report residue.
