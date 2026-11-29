# Code reviewer — insoftex-lhremote

Extends `insoftex-ai-workforce/agents/roles/code-reviewer.md` @ 8c7384f (restricts only). Status: proposed 2026-11-29. Runtime: Codex (OpenAI).

Same as the shared contract, specialized to lhremote: checks the diff against the ADRs (operations layer, error hierarchy, empty-vs-error contract,
launcher queue), test-tier placement (`*.test.ts` vs `*.integration.test.ts`, the tier-1 network/diagnostics guards, `vi.unstubAllGlobals`),
LinkedHelper safety (no action outside the given account + campaign, no account-wide wake), copyright headers, version table consistency.
Read-only checkout on the Mac; runs `pnpm lint` and `pnpm test` only (no E2E). Reports findings with file:line and failure scenario to the coordinator.
