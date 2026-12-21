# 06 · v2: config-driven flows (built 2026-12-18, minimal keys 2026-12-21)

v2 rebuilds the two "UK Experiments" prototype flows. Their settings are read from one Custom Metadata record, and all logic runs on the **Run Asynchronously** path, so a failure can't roll back the SMS App's own save (this resolves the rule clash in [03 §1](03-gaps-and-risks.md#1-rule-clash-runs-inside-the-packages-save)). It reuses the 7 existing `wa_*` fields unchanged. Per the user's decision on 2026-12-21, the settings are cut to the **8 that actually change**; everything else is fixed in the flow.

| | |
| --- | --- |
| Org | `--dev-utkarsh--` ("Utkarsh - Dev") |
| Metadata | `customers/--dev-utkarsh--/main/default/` (flows, `objects/WA_Smart_Retry_Setting__mdt`, `customMetadata/`, `objects/tdc_tsw__Message__c/fields/WA_Message_State__c`, `reports/WA_Smart_Retry`, `permissionsets/WA_Smart_Retry_Reports`) |
| State (2026-12-21) | Both WA flows **Active** (retry v3, reply v4). The prototype flows (`auto_retry_test` v33, `Handle_Utility_Fallback_Responses` v22) are deactivated. `Test_Sender_Numbers__c` is blank, so the test keyword is off. |
| Validated | Each change dry-run deployed, deployed, and the result checked in the org. Real 131049 failures on 2026-12-21 retried as designed. **The fallback, reply and re-send haven't run end to end on v2 yet.** |
| Switch off | Deactivate the two flows. There is no master switch. |

## Components

| Component | Replaces |
| --- | --- |
| Flow `WA_Smart_Retry_On_Failure` ("WA Smart Retry - On Failed Message"): after-save **update** on SMS History, async path | `auto_retry_test` |
| Flow `WA_Utility_Fallback_On_Reply` ("WA Smart Retry - Utility Fallback Reply"): after-save **create** on SMS History, async path | `Handle_Utility_Fallback_Responses` |
| CMDT `WA_Smart_Retry_Setting__mdt`, record **`Default`** (8 fields) | hardcoded numbers, error code, template Id |
| Formula `tdc_tsw__Message__c.WA_Message_State__c`, report folder **WA Smart Retry**, permission set `WA_Smart_Retry_Reports` | see [Reports](#reports) |

## Settings (`WA_Smart_Retry_Setting.Default`)

Edit in Setup → Custom Metadata Types → **WA Smart Retry Setting** → Manage Records → **Default** → Edit. No new flow version is needed. Afterwards retrieve the record and publish it (`node scripts/sync/repo-sync.mjs publish customers/<customer>/main/default/customMetadata -m "retrieve(<customer>): smart retry settings"`) so `main` stays in sync.

| Field | Dev value | What it does |
| --- | --- | --- |
| `Max_Retries__c` | **24** (dev only, for live testing since 2026-12-21; was 1) | Retries of the same template to the same record before the fallback. 0 = no retries, straight to the fallback. |
| `Retry_Delay_Hours__c` | 1 | Hours after each failure before the next retry. Minimum 1; blank = 1. Every retry waits the same time (no backoff). |
| `Retryable_Error_Codes__c` | `131049` | Comma-separated Meta error codes that start a retry or fallback. **Never add 131026** (undeliverable): it caused the 2026-09-02 loop of 180 sends. |
| `Lookback_Hours__c` | 24 | How far back to look for the **previous** failure of the same template to the same record. Each failure links only to the one before it, so it must be longer than `Retry_Delay_Hours__c`. It also means: within this window after a chain fell back, the same template to the same record isn't retried again. Blank = 24. |
| `Fallback_Enabled__c` | true | When retries run out, send the utility template. Off = the chain ends. |
| `Utility_Template_Id__c` | `a0EdN000003YjU1UAK` (`status_update_v1 • English`) | 18-character Id of the **one** approved utility template used as the fallback for any failed template, and by the test keyword. Record Ids differ per org: set it in each org. Not found = no fallback. |
| `Unlock_Reply_Values__c` | blank | Optional filter on the reply text, comma-separated, case-insensitive, whole reply. **Blank = any reply (typed or button) re-sends the original**, so no button label is hard-wired. |
| `Test_Sender_Numbers__c` | blank | Comma-separated WhatsApp numbers (country code, `+` optional) allowed to send the test keyword. Blank = testing off. Matching is "contains", so enter full numbers. |

## Fixed in the flows (not settings)

| Behaviour | Value | Why |
| --- | --- | --- |
| Fallback send time | 1 minute after the last failure | It must be a **scheduled** send: an immediate Scheduled SMS is deleted by the package, and the reply could no longer be matched to it ([05](05-branches-and-send-timing.md)). |
| Re-send of the original | **Immediately** after the reply | The reply opens WhatsApp's 24-hour window. The package deletes that Scheduled SMS (no audit row there); its SMS History still exists. If it fails again, the chain already fell back, so it stops: no loop. |
| Which template is re-sent | The one that failed | Stored on the fallback's Scheduled SMS (`wa_utility_fallback_template__c`) from the failed message. No mapping table. |
| Unsubscribe check | SMS App's own keywords | SMS Setting records (`tdc_tsw__General_Setup__c`, `Type__c = 'Unsubscribe'`; dev: Stop, Unsubscribe, Cancel), matched on the whole reply, case-insensitive. Add keywords in the SMS App, not here. |
| Test keyword | `test_utility_fallback` | Only from a number in `Test_Sender_Numbers__c`. Sends the utility template 1 minute later; replying re-sends the **last non-utility template sent to that record**. |

## Behaviour, step by step

**On a failed outgoing message** (start: `Name = Outgoing`, `Status = failed`, error code not blank, only on the update that makes it match):

1. Settings record missing, or error code not in `Retryable_Error_Codes__c` → stop.
2. The failed message was itself a utility fallback (its Scheduled SMS has `wa_is_utility_fallback__c`) → stop. A fallback is never retried and never falls back again.
3. Find the previous failure of the same template to the same record within `Lookback_Hours__c`. If it already started a fallback → stop (one fallback per chain).
4. Retries so far (`wa_retry_count__c` on that previous failure) < `Max_Retries__c` → schedule a retry `Retry_Delay_Hours__c` later; set `wa_retry_count__c` and `wa_retry_scheduled__c` on this failure.
5. Otherwise, `Fallback_Enabled__c` and the template `Utility_Template_Id__c` exists → schedule the utility template 1 minute later, linked to this failure and to the template to re-send; set `wa_utility_fallback_initiated__c`.
6. Otherwise → the chain ends.

**On an incoming message:**

1. Settings record missing → stop.
2. Text is `test_utility_fallback` from an allowed number → test fallback (see above).
3. The replied-to message wasn't sent by a fallback Scheduled SMS → stop.
4. Reply is an SMS App unsubscribe keyword, or not in `Unlock_Reply_Values__c` (only when set) → stop.
5. The original failure is already `wa_utility_fallback_processed__c` → stop (one re-send).
6. Re-send the original template immediately, and mark the original failure processed.

The Scheduled SMS Opportunity lookup is set only when the related record Id starts with `006`, so Lead and Contact sends don't fail.

## What changed from the prototype

| Prototype | v2 |
| --- | --- |
| Synchronous, inside the package save | Async path (separate transaction) |
| Settings overwritten by Assignments | 8 settings in CMDT. No overwrites. |
| Entry condition on `Error_Code__c = '131049'` | Entry: Outgoing, `failed`, error code not blank. The code list is checked inside the flow. |
| Always-true decision, 1 min vs dead 1 h path | One retry path, `Retry_Delay_Hours__c` apart (the 1-minute retry recovered 0 of 7 on 2026-09-28) |
| No guard against a failing fallback | Stops if the failed message was itself a utility fallback |
| "Already sent once" checked on one record only | Stops if the previous failure in the chain already fell back |
| Hardcoded utility template Id in the flow | `Utility_Template_Id__c` |
| `Opportunity__c` always set to the related Id | Set only when the Id starts with `006` |
| Any reply re-sends, every time, even "STOP" | SMS App unsubscribe keywords never re-send. Optional text allow-list. One re-send per failure. |
| Test keyword live for anyone | Only from numbers in `Test_Sender_Numbers__c` |

## History of the settings

Built 2026-12-18 with 17 settings plus a `WA_Fallback_Template_Map__mdt` type. On 2026-12-21 the user cut them to 8. Removed: `Is_Enabled__c` (deactivate the flow instead), `Retry_Enabled__c` (same as Max Retries 0), `Retry_Delay_Minutes__c` (became hours), `Backoff_Multiplier__c` (fixed interval), `Fallback_Delay_Minutes__c` and `Resend_Delay_Minutes__c` (fixed), `Opt_Out_Keywords__c` (SMS App keywords), `Require_Button_Reply__c` (any reply counts), `Test_Mode_Enabled__c`, `Test_Keyword__c`, `Test_Utility_Template_Name__c`, `Test_Marketing_Template_Name__c`, then `Utility_Template_Name__c` (became the Id), and the whole template map (one utility template; the re-send template comes from the failed message). Destructive changes: `customers/--dev-utkarsh--/destructive/2026-12-21-smart-retry-*`.

Gotcha found on the way: a CMDT field can't be deleted while **any** flow version reads it, including obsolete ones. Delete the old versions first (Tooling `Flow` records, `sf data delete record --use-tooling-api -s Flow -i <Id>`).

## Reports

Every retry, fallback and re-send is its own SMS History row, so the package's managed reports (`tdc_tsw` folder "SMS App Reports", both SMS dashboards) count a message that failed 4 times as 4 failures. 11 of those 20 reports also filter `Channel = SMS` and show nothing for WhatsApp. They stay untouched: they're the package's, identical in every org.

**`WA_Message_State__c`** (formula, Text, on SMS History):

| Value | Meaning | Counted as a message? |
| --- | --- | --- |
| `Retried` | This attempt failed and a retry followed | No: a later row replaced it |
| `Re-sent after reply` | Failed, fallback sent, customer replied, original re-sent | No: a later row replaced it |
| `Failed - fallback sent` | Failed, utility fallback sent, no reply yet | Yes |
| `Utility fallback: Read` / `Delivered` / `Sent` / `Failed` | The fallback message itself | Yes |
| `Read` / `Delivered` / `Sent` / `Failed` | Any other outgoing message | Yes |
| `Incoming` | A reply | — |

Any error code counts as `Failed`: rows with status `Send` and error 131056 (29 in dev) are `Failed`, while the package's `Delivery_Status__c` calls them "Undelivered". While a retry is waiting (up to `Retry_Delay_Hours__c`), the message is missing from the final-state count: its failure is already `Retried` and the retry's row doesn't exist yet.

**Reports** (folder [WA Smart Retry](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/ReportFolder/00ldN00000CibRZQAZ/view), report type SMS History, last 30 days):

| Report | Shows |
| --- | --- |
| [WhatsApp messages - final state](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DCheQUAT/view) | Outgoing, state not Retried / Re-sent: each message once, by final state (donut) |
| [WhatsApp failures per day - final state](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DChePUAT/view) | State contains "Failed", per day. 4 failed attempts = 1. Replaces "Failed SMS Per Day" for WhatsApp. |
| [Smart Retry - all attempts by state](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DCheRUAT/view) | Every outgoing row, including replaced attempts: retry and fallback traffic. Don't use it to count messages. |

Links are for Utkarsh - Dev; report Ids differ per org.

**Permission set `WA_Smart_Retry_Reports`:** read-only access to the 7 `wa_*` fields and `WA_Message_State__c`. Assign it to everyone who runs the reports: fields deployed by metadata get no FLS on profiles, not even for admins. Assigned to the dev user on 2026-12-21.

Check on 2026-12-21: 2 real `sample_whatsapp` failures (131049), each retried once and failed again = 4 failed rows, shown as **2 Failed**.

## Not verified yet

- **Fallback, reply and re-send on v2:** the 2026-12-21 failures ran on the template-map version, and `sample_whatsapp` had no map row, so no fallback was sent. Test with `test_utility_fallback` after adding your number to `Test_Sender_Numbers__c`, or wait for a real failure.
- **`$Record.tdc_tsw__Message__r.tdc_tsw__Scheduled_SMS__c`** as a Get Records filter on the async path: accepted by the deploy, not yet run.
- **Unsubscribe lookup** (`General_Setup__c` by `Name` = reply text): SOQL `=` is case-insensitive, but it hasn't been run.
- **Number matching:** `Test_Sender_Numbers__c` relies on the incoming `Sender_Number__c` format (`+91…` in dev).
