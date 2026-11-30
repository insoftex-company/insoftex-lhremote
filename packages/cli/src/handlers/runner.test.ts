// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Oleksii PELYKH

import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("@insoftex/lhremote-core", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@insoftex/lhremote-core")>()),
  runnerStatus: vi.fn(),
  runnerStop: vi.fn(),
  runnerStart: vi.fn(),
}));

import { runnerStart, runnerStatus, runnerStop } from "@insoftex/lhremote-core";

import { handleRunnerStart, handleRunnerStatus, handleRunnerStop } from "./runner.js";

const result = { success: true as const, accountId: 7, runner: "idle" as const, previous: "campaigns" as const, changed: true };

describe("runner handlers", () => {
  const originalExitCode = process.exitCode;
  let stdout: string;
  let stderr: string;

  beforeEach(() => {
    process.exitCode = undefined;
    stdout = "";
    stderr = "";
    vi.spyOn(process.stdout, "write").mockImplementation((chunk) => {
      stdout += String(chunk);
      return true;
    });
    vi.spyOn(process.stderr, "write").mockImplementation((chunk) => {
      stderr += String(chunk);
      return true;
    });
  });

  afterEach(() => {
    process.exitCode = originalExitCode;
    vi.restoreAllMocks();
    vi.clearAllMocks();
  });

  it("prints the state as JSON", async () => {
    vi.mocked(runnerStatus).mockResolvedValue(result);
    await handleRunnerStatus({ accountId: 7, json: true });
    expect(runnerStatus).toHaveBeenCalledWith({ accountId: 7 });
    expect(JSON.parse(stdout)).toEqual(result);
    expect(process.exitCode).toBeUndefined();
  });

  it("prints the state as text", async () => {
    vi.mocked(runnerStop).mockResolvedValue(result);
    await handleRunnerStop({ accountId: 7 });
    expect(stdout).toBe("Account 7: campaign runner idle.\n");
  });

  it("passes wake only when given", async () => {
    vi.mocked(runnerStart).mockResolvedValue(result);
    await handleRunnerStart({ accountId: 7 });
    expect(runnerStart).toHaveBeenLastCalledWith({ accountId: 7, wake: false });
    await handleRunnerStart({ accountId: 7, wake: true });
    expect(runnerStart).toHaveBeenLastCalledWith({ accountId: 7, wake: true });
  });

  it("reports a failure with a non-zero exit code", async () => {
    vi.mocked(runnerStop).mockRejectedValue(new Error("Campaign runner is \"collecting\""));
    await handleRunnerStop({});
    expect(process.exitCode).toBe(1);
    expect(stderr).toContain("collecting");
  });
});
