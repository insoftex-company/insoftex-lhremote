# insoftex-lhremote — instructions for AI agents

`CLAUDE.md` in this folder is the canonical instruction file for every agent runtime (Claude Code, Codex, OpenCode). Read it first, in full.

Agent roles: `agents/roles/<role>.md` (implementer, code-reviewer, tester, devops). Each extends the shared contract in
`insoftex-ai-workforce/agents/roles/`; load both, plus the task contract the coordinator gives you. Orca does not discover these files.

Key rules (details in CLAUDE.md): commit on `main`; `pnpm lint` and `pnpm test` before pushing; E2E only on lhserver with explicit approval;
diagnostics bundles contain personal data; never `--force` or `reset --hard`.
