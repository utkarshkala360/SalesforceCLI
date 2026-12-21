# 02 · What should be configurable

This page is the 2026-09 analysis of the **prototype** flows. What was built is in [06](06-v2-config-driven-flows.md): 8 settings on `WA_Smart_Retry_Setting.Default` (2026-12-21). Every value below was hardcoded in the prototype. Two of them look configurable (input variables) but are overwritten by an Assignment, so they behave as constants.

## Inventory

| # | Setting | Today (dev org) | Where | Why make it configurable | Suggested default |
| --- | --- | --- | --- | --- | --- |
| 1 | **Master switch** for the whole add-on | none: always on while the flows are active | — | Repo rule: risky prod updates sit behind a setting that is off by default. Lets support switch it off without deactivating flows. | `false` |
| 2 | Smart Retry on/off | always on | — | Some customers want only the fallback (setting max retries to 0 also does this) | `true` |
| 3 | **Max retries** | `1` (input default 4 is overwritten by `set_max_retries_allowed`) | `auto_retry_test` | Volume and cost per customer. `0` = go straight to fallback. | `1` |
| 4 | **Retry delay / backoff** | 1 min. The 1 h path is dead (the decision is always true). The `f3hourlater` and `f5hourlater` formulas are unused, so backoff was planned. | `send_schedule_message`, `time_after_1_minute`, `scheduled_time` | The 1-min retry recovered **0/7** on 2026-09-28. 131049 is a rolling per-user limit, so retries need hours, not minutes. | e.g. 60 min, then ×N per attempt |
| 5 | **Retryable error codes** | `131049` only | flow entry condition | Other transient codes might qualify. Codes that can't be delivered (131026, invalid number) must **never** retry. | `131049` |
| 6 | Chain look-back window | 24 h (`NOW()-1`) | `wa_date_and_time_yesterday` | Must be longer than the delay between two attempts (each failure links only to the previous one). It also blocks a new chain for the same template and record that long after a fallback. | 48 h, or replace with an explicit link (see gaps) |
| 7 | Utility Fallback on/off | always on (input default `false` is overwritten by `Allow_Utility_Fallback`) | `auto_retry_test` | Needs an approved utility template, and not every customer has one | `false` until a template is mapped |
| 8 | **Fallback utility template** | record Id `a0EdN000003YjU1UAK` | `send_utility_fallback` (and the test branch) | Record Ids differ per org. It should map **per original template** (or per WhatsApp sender, related object, or language). | mapping table, no default |
| 9 | Fallback delay | 1 min | `time_after_1_minute` | Quiet hours, or spacing it from the failed retry | 1 min |
| 10 | Max fallbacks per record/window | "once", but only checked against the *previous* failure | `Check_if_Utility_Fallback_has_been_processed` | Stops repeated utility nudges to the same person | 1 per record per template per 7 days |
| 11 | **Which replies unlock the original** | any incoming reply to the fallback message | `Handle_Utility_Fallback_Responses` | Replies like "STOP" or "No" must not trigger marketing. Restrict to the quick-reply payload or keywords. | quick-reply text in an allow-list (e.g. `Approve!`) |
| 12 | Opt-out keywords to suppress | none | — | Compliance. Also check the package's opt-out field before sending. | STOP, UNSUBSCRIBE, … |
| 13 | Delay before re-sending the original | immediate (no dates, so the Scheduled SMS is deleted) | `process_original_message` | Immediate is fine for delivery. Use ≥ 1 min scheduled if the re-send must be traceable. Never apply "0 = immediate" to the **fallback** send, which must stay scheduled ([05](05-branches-and-send-timing.md)). | 0 (re-send), ≥ 1 min (fallback) |
| 14 | Max replies honoured per fallback | unlimited: the `wa_utility_fallback_processed__c` flag is set but never checked | Response flow | Each extra reply re-sends the marketing template | 1 |
| 15 | Related object | Opportunity only: `Opportunity__c` ← `Related_Object_Id__c` | every Create Scheduled SMS | A send from Lead or Contact fails the insert (wrong lookup type) | set the lookup that matches the Id prefix, or leave it blank |
| 16 | Channels in scope | implicit (WhatsApp error code) | — | State it explicitly | `WhatsApp` |
| 17 | Test hook keyword | `test_utility_fallback` | Response flow | Must not exist in production | removed, or gated by the master switch plus an admin-only sender |
| 18 | Quiet hours / business hours for retries | none | — | Don't send marketing retries at night | optional |

## What was built (2026-12-21)

The first build (2026-12-18) followed the proposal: 17 settings and a `WA_Fallback_Template_Map__mdt` type. The user then cut it to the minimum: a setting exists only if it will really change between orgs or over time. Full detail in [06](06-v2-config-driven-flows.md).

| # | Item | Outcome |
| --- | --- | --- |
| 1 | Master switch | **No setting.** Deactivate the flows. |
| 2 | Retry on/off | **No setting.** `Max_Retries__c = 0`. |
| 3 | Max retries | `Max_Retries__c` |
| 4 | Retry delay / backoff | `Retry_Delay_Hours__c`, minimum 1 h, same delay for every retry (no backoff) |
| 5 | Retryable error codes | `Retryable_Error_Codes__c` |
| 6 | Look-back window | `Lookback_Hours__c` |
| 7 | Fallback on/off | `Fallback_Enabled__c` |
| 8 | Fallback utility template | `Utility_Template_Id__c`: **one** utility template for every failed template. No mapping: the template to re-send is taken from the failed message. |
| 9 | Fallback delay | Fixed at 1 minute (must stay a scheduled send) |
| 10 | Max fallbacks | Fixed: one per chain (same record + template within the look-back) |
| 11 | Which replies unlock | `Unlock_Reply_Values__c`, blank = any reply, typed or button |
| 12 | Opt-out keywords | **No setting.** The SMS App's own unsubscribe keywords (SMS Setting records, `Type__c = 'Unsubscribe'`) |
| 13 | Re-send delay | Fixed: immediately |
| 14 | Max replies honoured | Fixed: one re-send per failure (`wa_utility_fallback_processed__c`) |
| 15 | Related object | Fixed: Opportunity lookup only for `006` Ids |
| 16 | Channels | Implicit (WhatsApp error codes) |
| 17 | Test keyword | Fixed text `test_utility_fallback`, only from numbers in `Test_Sender_Numbers__c` (blank = off) |
| 18 | Quiet hours | Not built |

## Where settings can live, so a fix doesn't need a new flow version

There is no "Flow Settings" page that holds variable values. Anything set inside the flow (a constant, a variable default, an Assignment, a formula literal) needs a new flow version to change. Record-triggered flows have no caller, so input variables can't be passed in either. Today's "settings" are exactly this pattern.

| Option | How the flow reads it | Change in prod without a new flow version? | In git / deployable? | Use for |
| --- | --- | --- | --- | --- |
| **Custom Metadata Type** | Get Records (CMDT queries don't count against the SOQL limit), then `{!cfg.Field__c}` | Yes: Setup → Custom Metadata Types → Manage Records, or deploy only the record | **Yes**: records are metadata (`customMetadata/*.md-meta.xml`) | **Everything structured**: limits, delays, code lists, template map, test allow-list |
| **Hierarchy Custom Setting** | `{!$Setup.WA_Smart_Retry__c.Is_Enabled__c}` straight in formulas and decisions (no Get Records) | Yes, instantly: Setup → Custom Settings → Manage. Can also be overridden per user or profile. | **No**: it's data, so it must be set in each org after deploy and isn't in `main` | Optional emergency **kill switch** only |
| Custom Label | `{!$Label.X}` (text only) | Yes (Setup) | Yes | Not recommended: no types, so numbers need converting |
| Flow constant / variable default / Assignment | — | **No**: new version | Yes | Nothing configurable |

**Built:** CMDT for all settings, so `main` matches the org (repo sync rule). No kill switch: deactivating the two flows is the off switch. Repo caveat: if someone edits a CMDT record in the prod UI, retrieve it and publish it (`repo-sync.mjs publish`), or the next deploy reverts it.

### What still needs a flow version

- The trigger (object, create/update, after-save or async) and the **start conditions**. Keep them broad and stable (`Name = 'Outgoing'`, `Status = 'failed'`), and do the error-code check inside the flow against the CMDT list. Trade-off: the flow then starts on every failed outgoing message and exits early.
- The branch structure and which fields are copied onto the Scheduled SMS.
- Scheduled Paths with a fixed offset. That doesn't affect us, because the delay goes into `Scheduled_Time__c` as a computed value.
