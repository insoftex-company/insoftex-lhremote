// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Oleksii PELYKH

import type { RunnerState } from "../types/index.js";
import { resolveAccount } from "../services/account-resolution.js";
import { withInstanceDatabase } from "../services/instance-context.js";
import { CampaignService } from "../services/campaign.js";
import { CampaignExecutionError } from "../services/errors.js";
import { delay } from "../utils/delay.js";
import { buildCdpOptions, type ConnectionOptions } from "./types.js";

/**
 * The account's Campaign Runner on its own: read it, stop it, start it. None of these changes a campaign
 * (`is_paused` stays as it is), so after a start exactly the campaigns that were active before run again.
 */

const POLL_INTERVAL = 1_000;
/** A stop waits for the step in progress to finish. */
const STOP_TIMEOUT = 120_000;
const START_TIMEOUT = 30_000;

export type RunnerInput = ConnectionOptions;

export interface RunnerStatusOutput {
  readonly success: true;
  readonly accountId: number;
  readonly runner: RunnerState;
}

export interface RunnerChangeOutput extends RunnerStatusOutput {
  /** The state before the call. */
  readonly previous: RunnerState;
  /** False when the runner already was in the wanted state and nothing was called. */
  readonly changed: boolean;
}

export interface RunnerStartInput extends RunnerInput {
  /** Must be true: the runner runs **every** active campaign of the account. */
  readonly wake: boolean;
}

async function withRunner<T>(
  input: RunnerInput,
  callback: (service: CampaignService, accountId: number) => Promise<T>,
): Promise<T> {
  const accountId = await resolveAccount(input.cdpPort, buildCdpOptions(input));
  return withInstanceDatabase(input.cdpPort, accountId, ({ instance, db }) =>
    callback(new CampaignService(instance, db), accountId),
  );
}

async function waitForRunner(service: CampaignService, wanted: RunnerState, timeout: number): Promise<RunnerState> {
  const deadline = Date.now() + timeout;
  let state = await service.getRunnerState();
  while (state !== wanted && Date.now() < deadline) {
    await delay(POLL_INTERVAL);
    state = await service.getRunnerState();
  }
  if (state !== wanted) {
    throw new CampaignExecutionError(
      `Campaign runner reads "${state}", not "${wanted}", after ${String(timeout)}ms`,
    );
  }
  return state;
}

export async function runnerStatus(input: RunnerInput): Promise<RunnerStatusOutput> {
  return withRunner(input, async (service, accountId) => ({
    success: true as const,
    accountId,
    runner: await service.getRunnerState(),
  }));
}

/**
 * Stop the runner (`campaignController.stop()`) and wait until it is idle. Never starts it, not even to unstick a
 * runner left in `stopping-campaigns`, and refuses while the instance is doing something else (collecting).
 */
export async function runnerStop(input: RunnerInput): Promise<RunnerChangeOutput> {
  return withRunner(input, async (service, accountId) => {
    const previous = await service.getRunnerState();
    if (previous === "idle") {
      return { success: true as const, accountId, runner: previous, previous, changed: false };
    }
    if (previous === "campaigns") {
      await service.stopRunner();
    } else if (previous !== "stopping-campaigns") {
      throw new CampaignExecutionError(`Campaign runner is "${previous}"; not stopping it`);
    }
    const runner = await waitForRunner(service, "idle", STOP_TIMEOUT);
    return { success: true as const, accountId, runner, previous, changed: true };
  });
}

/** Start the runner (`campaignController.start()`) and wait until it reads `campaigns`. */
export async function runnerStart(input: RunnerStartInput): Promise<RunnerChangeOutput> {
  if (!input.wake) {
    throw new CampaignExecutionError(
      "Starting the runner runs every active campaign of the account; pass wake to confirm",
    );
  }
  return withRunner(input, async (service, accountId) => {
    const previous = await service.getRunnerState();
    if (previous === "campaigns") {
      return { success: true as const, accountId, runner: previous, previous, changed: false };
    }
    if (previous !== "idle") {
      throw new CampaignExecutionError(`Campaign runner is "${previous}"; not starting it`);
    }
    await service.startRunner();
    const runner = await waitForRunner(service, "campaigns", START_TIMEOUT);
    return { success: true as const, accountId, runner, previous, changed: true };
  });
}
