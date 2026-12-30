# 03 · Scheduled SMS: immediate vs scheduled sends

Automation (Flow or Apex) sends a template by **inserting a `tdc_tsw__Scheduled_Sms__c` record**. The package trigger `ScheduleSMSTrigger` picks it up. Whether you fill the date fields decides what happens to that record afterwards.

## The rule

| Insert with | Package behaviour | Scheduled SMS record afterwards | Resulting SMS History `tdc_tsw__Scheduled_SMS__c` |
| --- | --- | --- | --- |
| `tdc_tsw__Scheduled_Time__c` **and** `tdc_tsw__Next_SMS_Send_Date__c` blank | Sends **immediately** (within seconds) | **Deleted** by the package (it ends up in the recycle bin, then is purged) | **blank** |
| Both set (e.g. `NOW() + 1 minute`) | Sends at the next scheduler minute on or after the time | **Kept**: `Status__c = Success`, `Last_SMS_Sent_Date__c` = send minute, `Next_SMS_Send_Date__c` cleared | **linked** to the Scheduled SMS |

**Consequence:** anything stored on the Scheduled SMS (our custom fields, such as the fallback flags, source message or template) survives **only for scheduled sends**. If later logic needs to get from an SMS History record (or a reply to it) back to the Scheduled SMS, the send **must be scheduled**, even if only 1 minute ahead.

## Evidence (`--dev-utkarsh--`, all-rows query on 2026-12-18)

- Scheduled SMS **with** `Scheduled_Time__c`: 362 rows, **0 deleted**.
- Scheduled SMS **without** `Scheduled_Time__c`: 2 rows, **both `IsDeleted = true`** (created 2026-12-16 07:23:23 and 07:25:22 by an immediate send). The SMS History records they produced (07:23:31 and 07:25:27, Delivered) have a blank `tdc_tsw__Scheduled_SMS__c`.
- The same happened on 2026-09-28: re-sends without dates gave SMS History with no Scheduled SMS link. Those deleted rows have since been purged from the recycle bin.

## Field behaviour

| Field | Type | What we saw |
| --- | --- | --- |
| `tdc_tsw__Scheduled_Time__c` | DateTime | Kept after the send. **Stored truncated to the minute**: a flow value of `NOW()+60s` = 08:44:46 + 60 s became `08:45:00`, and the send happened at 08:45:16. So "+1 min" really means "at the next scheduler minute", 0–60 s from now. |
| `tdc_tsw__Next_SMS_Send_Date__c` | DateTime | The pending pointer. Set on insert, **cleared once sent**. If it's still filled while `Status__c` is blank, the record never went out. |
| `tdc_tsw__Last_SMS_Sent_Date__c` | DateTime | Set by the package when it sends (equal to the scheduled minute). |
| `tdc_tsw__Status__c` | Picklist | `Success` after the send. Blank = not (yet) sent. |
| `tdc_tsw__Record_Scheduled_Time__c` | Text | Package-internal, not used by us. |

Always set **both** date fields to the same value. Every insert we've seen that worked set both. We haven't tested which of the two alone the package uses to decide between "immediate" and "scheduled". Don't rely on just one of them without testing it in a dev org first.

## Watch-outs

- **Stuck sends.** In the dev org, 13 Scheduled SMS have a blank `Status__c` and a filled `Next_SMS_Send_Date__c` and were never sent. They include three 1-minute test sends on 2026-12-16 (07:14, 07:18, 07:19) while identical ones at 07:22 and 07:24 went out. The cause isn't known yet (scheduler job, sender, timing). To monitor, query `Status__c = null AND Next_SMS_Send_Date__c < NOW()-5 minutes`.
- **Bad dates sit forever.** One record from an earlier flow version has `Scheduled_Time__c = 1899-12-31` (a time-only value). It was never sent and never cleaned up.
- **Immediate sends from the UI or bulk sends** also leave SMS History with no Scheduled SMS link. Don't design logic that expects every Outgoing message to have one.
- Creating a Scheduled SMS **sends a real message**. Under the production rules, treat every insert as a side effect.

## Telling a button tap from a typed reply

On an incoming SMS History (`Name = 'Incoming'`), `tdc_tsw__ContextId__c` is filled when the customer **tapped a quick-reply button**, whatever the button's text. It's blank when they **typed** the message. In Utkarsh - Dev (Sep–Dec 2026), 8 of 8 button replies ("Approve!", "View Order") had it and 5 of 5 typed messages didn't. `tdc_tsw__Message__c` (the message being replied to) is set for both. Use ContextId when automation must react to any button and not depend on its label. The Smart Retry reply flow used it briefly on 2026-12-18; it now accepts any reply, typed or button. Not yet checked: a typed swipe-reply (quoting a message) might also set it, so keep an opt-out check as well.

**What `tdc_tsw__Message__c` points to differs** (checked 2026-12-22, 55 incoming in Utkarsh - Dev): for a button tap it's the message whose button was tapped, even an older one. For a typed reply it's the **latest outgoing message to that number**, whatever the customer meant. Automation that matches a reply to a specific sent message only works for typed replies if nothing else was sent to that number in between.

## Status values on outgoing SMS History

`tdc_tsw__Status__c` isn't consistent: `failed`, `Failed`, `Send`, `Delivered`, `delivered` all occur. A WhatsApp error can be saved with status **`Send`** and an error code, with no later update to `failed` (2 of 8 131049 failures in one bulk send on 2026-12-21, plus 29 rows with 131056). To catch every failure, test `tdc_tsw__Error_Code__c` not blank, not `Status = 'failed'`.
