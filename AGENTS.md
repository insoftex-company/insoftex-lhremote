# insoftex-lhremote — instructions for AI agents

`CLAUDE.md` in this folder is the canonical instruction file for every agent runtime (Claude Code, Codex, OpenCode). Read it first, in full.

Agent roles: `agents/roles/<role>.md` (implementer, code-reviewer, tester, devops); see `agents/README.md`. Each extends the shared contract in
`insoftex-ai-workforce/agents/roles/`; load both, plus the task contract the coordinator gives you. Orca (the multi-agent IDE) does not discover these files.

Knowledge base: `docs/` is authoritative.
- Architecture: `docs/adr/` (decision records) and `docs/design/`.
- Testing: `CLAUDE.md` § Testing and `docs/adr/004-three-tier-testing-strategy.md`.
- Deployment: `docs/windows-host-layout.md`, `docs/packaging.md`, `docs/backup-restore.md`.

Open work: `backlog/INDEX.md`. A backlog item is not permission to do it.

Key rules (details in CLAUDE.md): commit on `main`; `pnpm lint` (style check) and `pnpm test` before pushing; E2E (end-to-end tests on real
LinkedHelper) only on lhserver (the production Windows server) with explicit approval; diagnostics bundles contain personal data; never
`--force` or `reset --hard`.
