// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Oleksii PELYKH

import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("../services/account-resolution.js", () => ({
  resolveAccount: vi.fn().mockResolvedValue(7),
}));
vi.mock("../services/instance-context.js", () => ({
  withInstanceDatabase: vi.fn(),
}));
vi.mock("../services/campaign.js", () => ({
  CampaignService: vi.fn(),
}));
vi.mock("../utils/delay.js", () => ({
  delay: vi.fn(async (ms: number) => {
    vi.advanceTimersByTime(ms);
  }),
}));

import { CampaignService } from "../services/campaign.js";
import { withInstanceDatabase } from "../services/instance-context.js";
import { runnerStart, runnerStatus, runnerStop } from "./runner.js";

/** A runner that reads `states` in order (the last one repeats). */
function fakeRunner(...states: string[]) {
  const service = {
    getRunnerState: vi.fn(async () => (states.length > 1 ? states.shift() : states[0])),
    startRunner: vi.fn(),
    stopRunner: vi.fn(),
  };
  vi.mocked(CampaignService).mockImplementation(function () {
    return service as unknown as CampaignService;
  });
  return service;
}

describe("runner operations", () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.mocked(withInstanceDatabase).mockImplementation(async (_port, accountId, callback) =>
      callback({ accountId, instance: {}, db: {} } as never),
    );
  });

  afterEach(() => {
    vi.useRealTimers();
    vi.clearAllMocks();
  });

  it("status reads the state and changes nothing", async () => {
    const service = fakeRunner("campaigns");
    await expect(runnerStatus({})).resolves.toEqual({ success: true, accountId: 7, runner: "campaigns" });
    expect(service.startRunner).not.toHaveBeenCalled();
    expect(service.stopRunner).not.toHaveBeenCalled();
  });

  it("stop stops a running runner and waits for idle", async () => {
    const service = fakeRunner("campaigns", "stopping-campaigns", "idle");
    await expect(runnerStop({})).resolves.toMatchObject({ runner: "idle", previous: "campaigns", changed: true });
    expect(service.stopRunner).toHaveBeenCalledOnce();
    expect(service.startRunner).not.toHaveBeenCalled();
  });

  it("stop leaves an idle runner alone", async () => {
    const service = fakeRunner("idle");
    await expect(runnerStop({})).resolves.toMatchObject({ runner: "idle", changed: false });
    expect(service.stopRunner).not.toHaveBeenCalled();
  });

  it("stop only waits on a stopping runner, never starting or re-stopping it", async () => {
    const service = fakeRunner("stopping-campaigns", "idle");
    await expect(runnerStop({})).resolves.toMatchObject({ runner: "idle" });
    expect(service.stopRunner).not.toHaveBeenCalled();
    expect(service.startRunner).not.toHaveBeenCalled();
  });

  it("stop refuses while collecting", async () => {
    const service = fakeRunner("collecting");
    await expect(runnerStop({})).rejects.toThrow(/collecting/);
    expect(service.stopRunner).not.toHaveBeenCalled();
  });

  it("stop fails when the runner never gets idle", async () => {
    fakeRunner("campaigns", "stopping-campaigns");
    await expect(runnerStop({})).rejects.toThrow(/stopping-campaigns/);
  });

  it("start refuses without wake and touches nothing", async () => {
    const service = fakeRunner("idle");
    await expect(runnerStart({ wake: false })).rejects.toThrow(/wake/);
    expect(withInstanceDatabase).not.toHaveBeenCalled();
    expect(service.startRunner).not.toHaveBeenCalled();
  });

  it("start starts an idle runner and reads it back", async () => {
    const service = fakeRunner("idle", "initializing", "campaigns");
    await expect(runnerStart({ wake: true })).resolves.toMatchObject({ runner: "campaigns", previous: "idle", changed: true });
    expect(service.startRunner).toHaveBeenCalledOnce();
  });

  it("start leaves a running runner alone", async () => {
    const service = fakeRunner("campaigns");
    await expect(runnerStart({ wake: true })).resolves.toMatchObject({ changed: false });
    expect(service.startRunner).not.toHaveBeenCalled();
  });

  it("start fails when the runner stays idle", async () => {
    fakeRunner("idle");
    await expect(runnerStart({ wake: true })).rejects.toThrow(/idle/);
  });

  it("start refuses a busy runner", async () => {
    const service = fakeRunner("stopping-campaigns");
    await expect(runnerStart({ wake: true })).rejects.toThrow(/stopping-campaigns/);
    expect(service.startRunner).not.toHaveBeenCalled();
  });
});
