# Adding steps to an existing LinkedHelper campaign

How to add a step (a "block", for example `SendPersonToWebhook`) to a campaign that already exists, safely.

Established 2026-12-01 (lhserver time) on the production machine: LinkedHelper (LH) **2.140.19**, `lhremote` **0.28.7**.
Other versions are not checked.

**Labels:**
- **Observed:** seen at runtime, in a log or in `lh.db`.
- **Source:** read from LH's `app.asar` or this repo.
- **Reported:** from the operator or coordinator that night. No saved log shows it.

## Do not

- **Do not use `campaign-add-action` or `campaign-clone-action` on a real campaign.** They can break the whole
  campaign ([LHR-025](../backlog/LHR-025.md)).
- **Do not use `campaign-reorder-actions` to move a new step to position 1.** LH refuses it.
- **Do not press Start** (UI or `campaign-start`). It also starts the account's Campaign Runner, which runs
  every active campaign.
- **Do not experiment on real campaigns.** Use the TEST campaigns on account 329925 (Mike Florko).

## What goes wrong

### Moving a step to position 1 is refused

`campaign-reorder-actions` calls LH's `moveActionInCampaignChain`. LH answers:

```
Can't move 'Action' #608. `Action` 506 target is not empty
```

The first step holds, or has held, people. Stopping the campaign does not help. *Observed on 355899:51
(stopped; step 506 had 0 queued, 11 processed) and on 329925:150.*

### `campaign-add-action` can break the campaign

- It inserts rows straight into `lh.db` and writes no `working_intervals` rows (working hours). *Source:
  `CampaignRepository.addAction`.*
- Rows appear later with a wrong `campaign_id`, or not at all. *Observed:*
  - 355899:51, step 607 got `campaign_id` 57 (that account had no campaign 57);
  - 329925:150, step 723 got 162 (no such campaign) and step 724 got none.
- LH's `campaigns.getActionsInfo` then fails with `missing working hours for {type:action, campaignId,
  actionId}`. The UI shows the campaign with no steps, "Action not found" and "Failed to fetch campaigns".
  *The popup "Failed to fetch campaigns" is in the log; the rest is reported.*
- `lhremote` reads refuse while such an error popup is open (`LinkedHelper UI is blocked`). *Observed.*

## The working method: `createAction`

Use LH's own renderer call, the one the UI uses. It writes correct working hours. *Observed on TEST campaign
329925:161: both new steps got `working_intervals` rows with `campaign_id` 161, and `getActionsInfo` returned
all four steps.*

```js
const actions = window.mainWindowService.mainWindow.source.people.actions;
const spec = {
  campaignId,
  name: "Run exit (EspoCRM)",
  target: [],
  excludeList: [],
  config: {
    actionType: "SendPersonToWebhook",
    overridePlatform: null,
    coolDown: 0,
    maxActionResultsPerIteration: -1,
    // copy url shape and exportSettings from a webhook step created in the UI
    actionSettings: { url, convertMultiLine, exportAsFlatObject, exportSettings },
  },
  liAccount, // the campaign's liAccountId
};

await actions.createAction(spec);              // step at the END
await actions.createAction({ ...spec, at: 0 }); // step at POSITION 1
```

- Pass `target`, `excludeList` and `liAccount`. A call without them failed with ``invalid `people` ``.
  *Observed.*
- `at: 0` **inserts** a new step first. It does not move one.
- `lhremote` has no command for this. Run it from a one-off Node script:

  ```js
  const core = await import(pathToFileURL(CORE_INDEX_JS).href); // deployed @insoftex/lhremote-core
  const instance = new core.InstanceService(
    await core.resolveInstancePort(undefined, undefined, undefined, accountId),
  );
  await instance.connect();
  await instance.evaluateUI(`(async () => { /* the calls above */ })()`);
  instance.disconnect();
  ```

### What happens to people

`createAction` can queue people into the new step. Know this before you run it.

| Position | Effect | Evidence |
| --- | --- | --- |
| `at: 0` | The old first step's **Queued** people move to the new step. | Observed on 329925:150: 114 people left step 623 and are queued on the new step 725. Source agrees. |
| End (no `at`) | People **Successful** at the old last step are queued into the new step. So people who already finished will run it. | **Source only.** Not observed. |

The second row matters most for steps that act on a person (a message, an invite, a webhook). Check the old
last step's Successful count first. If it is not 0, decide whether those people should run the new step.

## Where to run writes

Run every LH write in the **console session** (session 1), through a one-shot interactive scheduled task:

```
schtasks /Create /TN lh-one-shot /TR C:\Users\xuser\lh-release\job.cmd /SC ONCE /ST 23:59 /RU xuser /IT /F
schtasks /Run /TN lh-one-shot
schtasks /Delete /TN lh-one-shot /F
```

A plain SSH session is session 0. Writes from there can report success without applying. *This is a rule from
the operator. The 2026-12-01 logs do not prove it: two removals looked the same from session 0 and session 1
(see Removing a step).* Where scripts and logs belong: [Windows host layout](windows-host-layout.md).

## Procedure

1. **Back up `lh.db`** of every account you will write to. Use SQLite's online backup (`.backup`, or
   `backup()` from `node:sqlite`), not a file copy. Check it with `PRAGMA quick_check`. The backup holds
   personal data: keep it on the server and delete it when done.
2. **Record the state:** campaign state, `isPaused`, `isValid`, the step order, people per step (queued and
   processed), and `runner-status` of every account.
3. **Stop the campaign:** `campaign-pause` (UI "Stopped", `is_paused` 1).
4. **Add the steps** with `createAction`.
5. **Verify:**
   - `getActionsInfo(campaignId, undefined, undefined, undefined, liAccount)` returns every step, with no
     error;
   - the order is entry first, exit last (latest `campaign_versions` row → `campaign_version_actions`);
   - the new steps' `working_intervals` rows carry **this** campaign's `campaign_id`;
   - people per original step are unchanged, except the moves in the table above.
6. **Resume:** `campaign-unpause`. The campaign goes back to "Queued". It does not start the Campaign Runner
   (*Source: it only calls `setCampaignPaused(id, false)`; the rest is reported*).
7. **Read `runner-status` after every change**, including step 6.

`isValid` can read empty (`null`) right after a change. *Observed.* The UI checks the campaign again when
you open it. *Reported.* Open it and confirm before you rely on the campaign.

If any read differs from what you expect, stop. Leave the campaign Stopped and ask.

## Repairing a campaign broken by `campaign-add-action`

Copy the schedule of a healthy step to each broken step, with LH's own calls (console session):

```js
const wh = window.mainWindowService.mainWindow.source.workingHours;
const schedule = await wh.getWorkingHours({ type: "action", campaignId, actionId: healthyActionId }, liAccount);
await wh.saveWorkingHours(schedule, { type: "action", campaignId, actionId: brokenActionId }, liAccount);
```

- *Observed on 355899:51:* step 607 got 7 rows for campaign 51; chain, Stopped state and people were
  unchanged. The 7 wrong rows (campaign 57) stayed. `is_valid` still read 0 right after.
- Afterwards `getActionsInfo` returns all steps, and the UI revalidates the campaign when it is opened.
  *Reported.*
- Close any error popup first, or `lhremote` reads refuse.

## Removing a step

`campaign-remove-action <campaignId> <actionId>`, from the console session. First check that the step holds 0
people.

- *Observed:* removing step 608 of 355899:51 from the console session took it out of the live chain.
- `campaign-get`, `campaign-status` and `campaign-statistics` may **still list** removed steps. They are
  orphan rows. Check the live chain: the latest `campaign_versions` row → `campaign_version_actions`.
  *Observed on 329925:150: 723 and 724 stayed listed.*
