# 03 · Gaps and risks (prototype as of 2026-12-18)

## 1. Rule clash: runs inside the package's save

The SMS App rule in [`products/sms-app/README.md`](../../README.md) says: no triggers or before-save flows on package objects, because a failure in our code rolls back the package's own save.

- `auto_retry_test` is after-save on **update** of `tdc_tsw__Message__c`, and it updates `$Record` and inserts Scheduled SMS in the **same transaction** as the package's status update. If our insert fails (for example the Opportunity lookup on a Lead send, see 4), the **failed status itself can roll back**, and SMS History is left showing an old status.
- `Handle_Utility_Fallback_Responses` is after-save on **create** of every Incoming message. If it fails, the package can **lose the inbound message log**.

Options for the user to choose from (don't pick one yourself):

| Option | Effect |
| --- | --- |
| A. Move all logic to the flow's **Run Asynchronously** path (after-save, async) | Separate transaction, so a failure can't roll back the package. Still a flow on the package object. Lowest effort. |
| B. **Scheduled-path / scheduled flow** that queries failed 131049 messages every N minutes | Fully outside the package save. Matches "read-side or scheduled designs only". Also gives real backoff (#4 in [02](02-configuration.md)). |
| C. Keep it as is | Breaks the rule. Needs an explicit user decision for each customer. |

## 2. Past incident: runaway loop (2026-09-02)

From 14:31 to 17:30 UTC on 2026-09-02, the dev org sent the **utility** template `status_update_v1` to the same Opportunity **once a minute for 3 hours**: **180 failed sends**, all error **131026** (undeliverable), each flagged `wa_utility_fallback_initiated__c = true`. An earlier version of the flow (no longer in the org) re-triggered on the fallback message's own failure. The current version only enters on 131049, which avoids this specific case. Lessons:

- Never retry or fall back on an error that can't be delivered.
- A fallback message must never itself be eligible for retry or fallback. Today that's only implicit: the fallback template differs, so it's a new "chain". Add an explicit check (`Scheduled SMS.wa_is_utility_fallback__c` → skip).
- Have a hard cap per recipient per day, independent of the chain logic.

## 3. Logic bugs and dead code

| Issue | Effect |
| --- | --- |
| Assignments overwrite the input variables (`wa_max_retries_allowed` 4 → 1, `wa_is_utility_fallback_enabled` false → true) | The "settings" don't work. The flag can't disable the fallback. |
| `send_schedule_message` rule is `$Organization.Id IS NOT NULL` | A hardcoded on-switch: the 1-min path is always live, and the 1-hour retry (`wa_retry_after_1_hour`) is dormant. Changing the delay means editing the flow. `f1hourlater`, `f3hourlater` and `f5hourlater` are unused. |
| Utility fallback depends on being a **scheduled** send | If anyone changes it to a dateless (immediate) insert, the package deletes the Scheduled SMS, the reply can't be matched, and the original is never re-sent, with no error. Keep both date fields set ([05](05-branches-and-send-timing.md)). |
| Re-send of the original is immediate | Its Scheduled SMS is deleted, so nothing links the delivered marketing message back to the fallback. Schedule it +1 min if delivery of the re-send must be tracked or capped. |
| Stuck scheduled sends | 3 test sends on 2026-12-16 (and older rows) were never sent: Status blank, `Next_SMS_Send_Date__c` still set. Cause unknown. Monitor before go-live. |
| The retry chain is inferred (same related record + same template + failed + last 24 h) | A legitimate second campaign with the same template to the same record within 24 h counts as a retry. One record with two phone numbers shares a chain (no `ToNumber__c` filter). The query doesn't filter on error code. Fix: an explicit `wa_retry_source__c` lookup on Scheduled SMS, like `wa_utility_fallback_source__c`. |
| "Already sent once" only checks the **previous** failure's `wa_utility_fallback_initiated__c` | It doesn't stop a new fallback for a later chain on the same record. |
| `wa_utility_fallback_processed__c` is written but never read | Every extra reply to the fallback message re-sends the marketing template. |
| `wa_retry_scheduled__c` is written but never read | Reporting only. Fine, but say so in its description. |
| Unused variables `asd`, `count`, `last_retry_count` and unused formula `current_time` | Clean up. |

## 4. Portability and hardcoding

- **Hardcoded record Ids**: `a0EdN000003YjU1UAK` (utility) and `a0EdN000003YjSPUA0` (marketing, test branch). They break in any other org and violate the global rule "no hardcoded record IDs". Use the template map in [02](02-configuration.md).
- **`Opportunity__c` ← `Related_Object_Id__c`** on every Scheduled SMS insert. It only works when the original send came from an Opportunity. For Lead or Contact sends the insert fails, and with 1 above that's inside the package transaction.
- The response flow copies `Opportunity__c` from the incoming message, which may be blank.

## 5. Compliance and customer experience

- Any reply unlocks the marketing template, including "STOP". There's no opt-out check.
- The test hook (`test_utility_fallback`) is live in the response flow: anyone can text it and trigger a send.
- The utility template must be **genuinely utility**. Meta re-categorises promotional "utility" templates as marketing, and then the fallback hits the same limit. Template wording such as "Your delivery approval is pending" must match a real transaction for that customer.
- **Salesforce can't see a re-categorisation directly** (checked in `--dev-utkarsh--` on 2026-12-30). `x360I__Meta_Category__c` and `x360I__Meta_Status__c` on `tdc_tsw__Message_Template__c` (SMS Add-On I package) are written when the template is created and not synced back: `status_update_v1` still reads `PENDING`, last changed 2026-09-02, although it has been delivered 17 times since. SMS History has no pricing or category field. Meta reports category changes (`template_category_update`) and pauses (`message_template_status_update`) only to the app webhook, which our backend receives, not Salesforce. In the org, the only sign is the fallback message failing: **131049 on a utility template** means Meta now treats it as marketing; 132015 and 132016 mean the template is paused or disabled. Since 2026-12-30 the retry flow alerts the team on every such failure and blocks a fallback whose stored category isn't UTILITY: see [06 Alerts](06-v2-config-driven-flows.md#alerts-utility-fallback-problems-2026-12-30). A real fix for the stale fields is for our backend to write the webhook's category and status to these fields.
- No quiet hours.

## 6. Repo conventions (needed before productising)

- Field names are lowercase `wa_*`. The repo convention is `<Feature>_<Purpose>__c`, Title_Snake_Case. For new installs, decide once (e.g. `WA_Retry_Count__c`) and never rename the fields in an org that already has them.
- Fields have no `description` (mandatory under `critical-instructions/objects-and-fields.md`) and no help text.
- The flows have no `description`. The labels are "UK Experiments …" and one API name is `auto_retry_test`.
- No permission set grants the 7 fields. The flows run in system context, but reports and users need FLS.
- Flow entry for messages: `critical-instructions/flows.md` requires ISCHANGED or "only when updated to meet criteria" on flows that send messages. Flow 1 complies (`doesRequireRecordChangedToMeetCriteria = true`). Flow 2 is create-only, so it's fine.
