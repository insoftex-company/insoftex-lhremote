// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Oleksii PELYKH

import {
  errorMessage,
  runnerStart,
  runnerStatus,
  runnerStop,
  type RunnerStatusOutput,
} from "@insoftex/lhremote-core";

/**
 * CLI handlers for the account's Campaign Runner: `runner-status`, `runner-stop` and `runner-start`. None of them
 * changes a campaign. Each prints JSON with `--json` and sets a non-zero exit code when the runner did not do what was
 * asked.
 */

interface ConnectionFlags {
  cdpPort?: number;
  cdpHost?: string;
  allowRemote?: boolean;
  accountId?: number;
  json?: boolean;
}

async function run(
  options: ConnectionFlags,
  call: (connection: Omit<ConnectionFlags, "json">) => Promise<RunnerStatusOutput>,
): Promise<void> {
  const { json, ...connection } = options;
  try {
    const result = await call(connection);
    process.stdout.write(
      json
        ? JSON.stringify(result, null, 2) + "\n"
        : `Account ${String(result.accountId)}: campaign runner ${result.runner}.\n`,
    );
  } catch (error) {
    process.stderr.write(`${errorMessage(error)}\n`);
    process.exitCode = 1;
  }
}

/** `runner-status`: read the runner's state. */
export function handleRunnerStatus(options: ConnectionFlags): Promise<void> {
  return run(options, (connection) => runnerStatus(connection));
}

/** `runner-stop`: stop the runner and wait until it is idle. */
export function handleRunnerStop(options: ConnectionFlags): Promise<void> {
  return run(options, (connection) => runnerStop(connection));
}

/** `runner-start`: start the runner (runs every active campaign of the account); needs `--wake`. */
export function handleRunnerStart(options: ConnectionFlags & { wake?: boolean }): Promise<void> {
  const { wake, ...rest } = options;
  return run(rest, (connection) => runnerStart({ ...connection, wake: wake === true }));
}
