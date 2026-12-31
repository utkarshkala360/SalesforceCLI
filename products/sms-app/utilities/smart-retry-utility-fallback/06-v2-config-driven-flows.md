# 06 · v2: config-driven flows (built 2026-12-18, minimal keys 2026-12-21)

v2 rebuilds the two "UK Experiments" prototype flows. Their settings are read from one Custom Metadata record, and all logic runs on the **Run Asynchronously** path, so a failure can't roll back the SMS App's own save (this resolves the rule clash in [03 §1](03-gaps-and-risks.md#1-rule-clash-runs-inside-the-packages-save)). It reuses the 7 existing `wa_*` fields unchanged. Per the user's decision on 2026-12-21, the settings are cut to the **8 that actually change**; everything else is fixed in the flow.

| | |
| --- | --- |
| Org | `--dev-utkarsh--` ("Utkarsh - Dev") |
| Metadata | `customers/--dev-utkarsh--/main/default/` (flows, `objects/WA_Smart_Retry_Setting__mdt`, `customMetadata/`, `objects/tdc_tsw__Message__c/fields/WA_Message_State__c` and `WA_Fallback_Alert__c`, `notificationtypes/WA_Smart_Retry_Alert`, `reports/WA_Smart_Retry`, `permissionsets/WA_Smart_Retry_Reports`) |
| State (2026-12-23) | Both WA flows **Active** (retry v4, reply v5; fixes from the 2026-12-22 review, see [below](#fixes-from-the-2026-12-22-review)). The prototype flows (`auto_retry_test` v33, `Handle_Utility_Fallback_Responses` v22) are deactivated. `Test_Sender_Numbers__c` is blank, so the test keyword is off. |
| Validated | Each change dry-run deployed, deployed, and the result checked in the org. Real 131049 failures on 2026-12-21 retried as designed: 5 of 6 chains were delivered after 2–13 hourly retries. **End to end on 2026-12-22** (006dN00000FaR4HQAV): 24 retries → utility fallback 14:53 UTC, delivered → "Approve!" tap 25 s later → original re-sent at once → it failed **131049 again** and the chain stopped (no loop). A reply does **not** lift the 131049 cap. |
| Switch off | Deactivate the two flows. There is no master switch. |

## Components

| Component | Replaces |
| --- | --- |
| Flow `WA_Smart_Retry_On_Failure` ("WA Smart Retry - On Failed Message"): after-save **update** on SMS History, async path | `auto_retry_test` |
| Flow `WA_Utility_Fallback_On_Reply` ("WA Smart Retry - Utility Fallback Reply"): after-save **create** on SMS History, async path | `Handle_Utility_Fallback_Responses` |
| CMDT `WA_Smart_Retry_Setting__mdt`, record **`Default`** (9 fields) | hardcoded numbers, error code, template Id |
| Field `tdc_tsw__Message__c.WA_Fallback_Alert__c`, notification type `WA_Smart_Retry_Alert` | fallback alerts (2026-12-30), see [Alerts](#alerts-utility-fallback-problems-2026-12-30) |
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
| `Alert_Emails__c` | `help@360degreeapps.com` | Comma-separated addresses for utility fallback alerts (added 2026-12-30, user decision). Blank = no email; the bell notification is sent either way. Set it in every org. |

## Fixed in the flows (not settings)

| Behaviour | Value | Why |
| --- | --- | --- |
| Fallback send time | 1 minute after the last failure | It must be a **scheduled** send: an immediate Scheduled SMS is deleted by the package, and the reply could no longer be matched to it ([05](05-branches-and-send-timing.md)). |
| Re-send of the original | **Immediately** after the reply | The reply opens WhatsApp's 24-hour window. The package deletes that Scheduled SMS (no audit row there); its SMS History still exists. If it fails again, the chain already fell back, so it stops: no loop. |
| Which template is re-sent | The one that failed | Stored on the fallback's Scheduled SMS (`wa_utility_fallback_template__c`) from the failed message. No mapping table. |
| Reply window | 72 hours | Only a fallback sent in the last 72 hours can be unlocked, so a message weeks later doesn't re-send an old campaign. Formula `fxReplyWindowStart`. |
| Typed reply matching | By number | A typed reply is linked by the package to the **latest** outgoing message to that number. If that isn't the fallback, the latest fallback (with a source, in the window) to the same customer and business number is used. A button tap on another message never unlocks. |
| Unsubscribe check | SMS App's own keywords | SMS Setting records (`tdc_tsw__General_Setup__c`, `Type__c = 'Unsubscribe'`; dev: Stop, Unsubscribe, Cancel), matched on the whole reply, case-insensitive. Add keywords in the SMS App, not here. |
| Test keyword | `test_utility_fallback` | Only from a number in `Test_Sender_Numbers__c`. Sends the utility template 1 minute later; replying re-sends the **last non-utility template sent to that record**. |

## Behaviour, step by step

**On a failed outgoing message** (start: create or update, `Name = Outgoing`, error code not blank, only when the record changes to match. Status isn't tested: the package sometimes saves a failure as `Send`):

1. Settings record missing, error code not in `Retryable_Error_Codes__c`, no related record, no template, or the template is the utility template → stop.
2. The failed message was itself a utility fallback (its Scheduled SMS has `wa_is_utility_fallback__c`) → stop. A fallback is never retried and never falls back again.
3. Find the previous failure (outgoing, any error code) of the same template to the same record within `Lookback_Hours__c` (never less than 2 × `Retry_Delay_Hours__c` + 1, so a short window can't reset the count and retry forever). If it already started a fallback → stop (one fallback per chain).
4. Retries so far (`wa_retry_count__c` on that previous failure) < `Max_Retries__c` → schedule a retry `Retry_Delay_Hours__c` later; set `wa_retry_count__c` and `wa_retry_scheduled__c` on this failure.
5. Otherwise, `Fallback_Enabled__c` and the template `Utility_Template_Id__c` exists → schedule the utility template 1 minute later, linked to this failure and to the template to re-send; set `wa_utility_fallback_initiated__c`.
6. Otherwise → the chain ends.

**On an incoming message:**

1. Settings record missing → stop.
2. Text is `test_utility_fallback` from an allowed number → test fallback (see above).
3. Find the fallback: the reply's linked message was sent by a fallback Scheduled SMS (last 72 h); or, for a typed reply, the latest fallback to this number (last 72 h). None → stop.
4. Reply is an SMS App unsubscribe keyword, or not in `Unlock_Reply_Values__c` (only when set) → stop.
5. The original failure is already `wa_utility_fallback_processed__c` → stop (one re-send).
6. Re-send the original template immediately to the fallback's record and number, and mark the original failure processed.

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

**Funnel fields** (formula, Number 0/1, on SMS History, Outgoing rows only; summed in reports):

| Field | 1 when |
| --- | --- |
| `WA_Is_Sent__c` | Accepted by WhatsApp: delivered or read, or status isn't failed and there's no error code (the same rule as `Failed` in `WA_Message_State__c`) |
| `WA_Is_Delivered__c` | `Delivered__c` or `Read__c` |
| `WA_Is_Read__c` | `Read__c` |

They make the funnel cumulative: a read message is also delivered and sent. In dev data, `Read__c` on an outgoing row always comes with `Delivered__c`; `Read__c` on Incoming rows means an agent read it, which is why the fields require Outgoing.

**Engaged** = the message has at least one Incoming child (`Incoming.tdc_tsw__Message__c` points at the replied-to outgoing row). Done with a report cross filter ("SMS History with SMS History, SMS Type = Incoming"), so each message counts once however many replies it got. Fallback engaged includes unsubscribe replies and test replies; link clicks (`tdc_tsw__Clicks__c`) aren't used (0 rows with clicks in dev).

**Not available: the outcome of the primary re-sent after a fallback reply.** `Create_Resend` sends immediately; the package deletes the Scheduled SMS, so the new Message row has no `Scheduled_SMS__c` and nothing links it to the fallback (its `Source__c` is `GlobalSMSSender`, like a manual send). The dashboard shows only how many were re-sent (`Re-sent after reply` rows). To track sent/delivered/read/engaged for them, the re-send would have to be a +1 min scheduled send stamped with `wa_utility_fallback_source__c` (needs a flow and formula change; not done).

Seen in dev: 2 rows are `Retried` but later turned `Read` (a late status after the failure): the recipient may have got the message twice.

**Dashboard** [WhatsApp Smart Retry](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Dashboard/01ZdN000009mzDhUAI/view) (folder WA Smart Retry): row 1 primary funnel (messages, sent, delivered, read, engaged, failed); row 2 utility fallback funnel (fallbacks, sent, delivered, read, engaged, primary re-sent); tables "Primary funnel by template" and "Utility fallback funnel by day" (counts and rates); charts final state, failures per day, final state by template, all attempts by state; a message log table. All 11 reports in the folder are on this one dashboard (19 components) of SMS History rows. Dashboard filters: **Template** (the org's templates), **Date** (Today, Yesterday, Last 7 / 30 days, This / Last month) and **Final state**. Runs as the dev user (`SpecifiedUser`), so every viewer sees all messages. Template filter values are this org's template Names: edit the dashboard to add new templates.

**Reports** (folder [WA Smart Retry](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/ReportFolder/00ldN00000CibRZQAZ/view), report type SMS History, default last 30 days). Each shows its chart on top and the SMS History rows below; viewers can change date, template and state in Filters:

| Report | Shows |
| --- | --- |
| [WhatsApp messages - final state](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DCheQUAT/view) | Outgoing, state not Retried / Re-sent: each message once, by final state (donut) |
| [WhatsApp failures per day - final state](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DChePUAT/view) | State contains "Failed", per day. 4 failed attempts = 1. Replaces "Failed SMS Per Day" for WhatsApp. |
| [Smart Retry - all attempts by state](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DCheRUAT/view) | Every outgoing row, including replaced attempts: retry and fallback traffic. Don't use it to count messages. |
| [WhatsApp final state by template](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DCiSPUA1/view) | Each message once, by template and final state (stacked bar) |
| [WhatsApp message log - final state](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DCiSQUA1/view) | Tabular, one row per message, newest first; feeds the dashboard table |
| [WhatsApp funnel - primary messages](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DDWfOUAX/view) | Primary messages (final state, no fallbacks) by template: Sum of the 3 funnel fields + Sent/Delivered/Read % of messages |
| [WhatsApp engaged - primary messages](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DDWfMUAX/view) | Primary messages with at least one reply (cross filter) |
| [WhatsApp failed - primary messages](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DDWfNUAX/view) | Primary messages with `WA_Is_Sent__c = 0` |
| [WhatsApp funnel - utility fallback](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DDWfKUAX/view) | State starts with "Utility fallback", by day, same sums and rates |
| [WhatsApp engaged - utility fallback](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DDWfJUAX/view) | Fallbacks with at least one reply |
| [WhatsApp primary re-sent after fallback](https://utkarshkala-dev-ed.develop.lightning.force.com/lightning/r/Report/00OdN00000DDWfLUAX/view) | `Re-sent after reply` rows, by original template |

Links are for Utkarsh - Dev; report Ids differ per org.

**Permission set `WA_Smart_Retry_Reports`:** read-only access to the 7 `wa_*` fields, `WA_Message_State__c` and the 3 `WA_Is_*` funnel fields. Assign it to everyone who runs the reports: fields deployed by metadata get no FLS on profiles, not even for admins. Assigned to the dev user on 2026-12-21.

Check on 2026-12-21: 2 real `sample_whatsapp` failures (131049), each retried once and failed again = 4 failed rows, shown as **2 Failed**.

Check on 2026-12-22 (last 30 days), reports and dashboard equal a SOQL tally: primary 53 messages / 32 sent / 30 delivered / 22 read / 4 engaged / 21 failed; fallback 2 / 2 / 2 / 2 / 2 engaged / 0 re-sent.

## Alerts: utility fallback problems (2026-12-30)

Salesforce can't see Meta re-categorising a template ([03 §5](03-gaps-and-risks.md#5-compliance-and-customer-experience)), so the retry flow (v5) alerts on every problem it can see:

| Issue (`WA_Fallback_Alert__c`) | When | Fallback sent? |
| --- | --- | --- |
| `Fallback failed <code>` | The fallback message itself failed with **any** error code. Checked before the retryable-code test. **131049, 131050 and 130472 are titled "treated as MARKETING by Meta"**: these apply only to marketing, so Meta now charges the template as marketing. 1320xx = template paused, disabled, missing or wrong parameters; 131042/131031/368/131045/133010/131048 = account or number problem; 131026 = that customer only. | Yes (it failed) |
| `Fallback blocked: <reason>` | Retries ran out but the utility template's stored **Meta category isn't UTILITY**, its **Meta status is REJECTED, PAUSED, DISABLED, DELETED, PENDING_DELETION or LIMIT_EXCEEDED**, or it's **Inactive** in the SMS App. Blank category and PENDING pass (often not synced). | **No**, so it's never sent as marketing |
| `Fallback template not found` | `Utility_Template_Id__c` blank, invalid or not in the org (also a fault on the lookup) | No |
| `Fallback not created` | Creating the fallback Scheduled SMS failed (fault path, error text included) | No |

Each alert sends:

- **Email** to `Alert_Emails__c` (Send Email action): issue, meaning, what to do, org name, Org Id, org URL, template name and Id, stored Meta category and status, SMS App status, SMS History link, error code and message, business number, last 4 digits of the customer number, related record Id, current settings.
- **Bell + mobile notification** (type `WA_Smart_Retry_Alert`, opens the SMS History record) to active users with an **SMS App seat** (`UserPackageLicense`). Orgs with a site-wide licence have no seats; then it goes to active users with the package permission set `SMS_App_Permission_Set`. Maximum 500 recipients (Salesforce limit); above that the bell fails and the row reads `… (bell failed: …)`.

**Grouping:** the first message with an issue is stamped with the key and alerts. Another message with the same key **created** in the last 6 hours gets `<key> (in earlier alert)` and no alert. Fixed in the flow, not a setting. Two failures in the same second can both alert. Email and bell have fault paths, so neither failure rolls back the stamp or stops the other.

**Who sends:** the async path runs as the user whose save started it, i.e. the package's status-update user (in dev the user who connected the app). In dev that user was also the only recipient and no bell appeared, although the action succeeded: check the bell with a second user.

**Package dependency:** the flow now reads `x360I__Meta_Category__c` and `x360I__Meta_Status__c`, so it deploys only to orgs with **SMS Add-On I** (`x360I`).

Tested 2026-12-30 in dev on a 2026-09-02 fallback row (131026, cleared and set again): stamped `Fallback failed 131026`, email to help@360degreeapps.com sent (`WF_EMAIL_SENT` in the debug log; 3 test emails went out), bell action succeeded, nothing scheduled. The blocked, not-found and create-error paths passed the deploy validation only; they haven't run.

Not covered: a fallback **delivered but billed as marketing** (Meta doesn't report the billed category to Salesforce; it shows up later as 131049 on fallbacks), and a fallback Scheduled SMS that **never sends** (stuck, see [03](03-gaps-and-risks.md#3-logic-bugs-and-dead-code)): that needs a scheduled check.

## Fixes from the 2026-12-22 review

Deployed 2026-12-23 (retry v4, reply v5). Review found:

| Finding | Fix |
| --- | --- |
| Failures saved with status `Send` + error code never retried (2 of 8 on 2026-12-21) | Entry and previous-failure query test the error code, not the status. Entry is create **and** update. |
| `Retry_Delay_Hours__c` ≥ `Lookback_Hours__c` would reset the count every time: endless retries | Window is at least 2 × delay + 1 hour |
| A failed fallback was stopped only through its Scheduled SMS | Also stops when the template is `Utility_Template_Id__c` |
| Blank record or template matched every such message in the chain query | Stops when either is blank |
| Typed reply missed the fallback when anything else went to the number afterwards | Lookup by number (see the reply-matching row above) |
| Any reply weeks later re-sent an old campaign | 72-hour reply window |
| Re-send went to the record the package linked the reply to | Record, number, channel and Opportunity come from the fallback |
| `Unlock_Reply_Values__c` with spaces after commas never matched | Spaces around commas ignored |

Still open (not fixed, by choice so far):

- **No hard cap** per number per day. Two failures of the same template to the same record a few seconds apart can make one pick the other as "previous" before its count is saved, which resets the count. Unlikely, but not bounded. A real fix is an explicit chain link on the Scheduled SMS (new field).
- **Two replies seconds apart** can both re-send the original (both read "not processed"). Needs a unique key field to rule out.
- **No quiet hours**: retries run around the clock (one was delivered at 00:06 IST).
- **Opt-out:** the retry flow doesn't check opt-out between attempts; the reply flow blocks only an exact keyword ("Stop." passes). Check whether the package blocks sends to opted-out numbers itself.
- **Two numbers on one record** share one chain; only one gets the fallback.
- **No fault paths**: an error rolls the run back (no retry, no re-send) and only sends the flow error email.

## Not verified yet

- **Typed-reply lookup by number** and the **72-hour window**: deployed 2026-12-23, not yet run by a real reply.
- **Unsubscribe lookup** (`General_Setup__c` by `Name` = reply text): SOQL `=` is case-insensitive, but it hasn't been run.
- **Number matching:** `Test_Sender_Numbers__c` relies on the incoming `Sender_Number__c` format (`+91…` in dev).
