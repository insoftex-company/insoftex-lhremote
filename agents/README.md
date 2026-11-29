# Agent roles for insoftex-lhremote

Project roles extending `insoftex-ai-workforce/agents/roles/` (restrict only, never broaden): [implementer](roles/implementer.md),
[code-reviewer](roles/code-reviewer.md) (Codex), [tester](roles/tester.md) (lhserver E2E), [devops](roles/devops.md) (release, Windows deploy).
Declarative only. Composition per worker: shared role → project role → `CLAUDE.md` + docs → task contract (given explicitly by the coordinator).
