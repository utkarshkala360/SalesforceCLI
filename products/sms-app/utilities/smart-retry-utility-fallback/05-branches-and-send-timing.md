# 05 · Branch map: live, dormant and test, and how each one sends

Every branch that sends does so by creating a `tdc_tsw__Scheduled_Sms__c`. Whether that send is **immediate** or **scheduled** decides whether the Scheduled SMS record (and our `wa_*` fields on it) survives. See the package rule in [`../../kb/03-scheduled-sms-send-timing.md`](../../kb/03-scheduled-sms-send-timing.md): **immediate send = Scheduled SMS deleted and the SMS History link left blank; scheduled send (even +1 min) = kept.**

## Branch map

| Flow | Element (Create Scheduled SMS) | Branch type | Reached when | `Scheduled_Time__c` / `Next_SMS_Send_Date__c` | Send mode | Record kept? |
| --- | --- | --- | --- | --- | --- | --- |
| Auto Retry | `send_retry_immediately` | **Live** | Retry count below max. Decision rule "Active- Trigger Immediately" = `$Organization.Id IS NOT NULL`, which is **always true** (a hardcoded on-switch) | `time_after_1_minute` (both) | scheduled, +1 min | yes |
| Auto Retry | `wa_retry_after_1_hour` | **Dormant** | Default outcome of "Send / Schedule". Unreachable while the rule above is always true | `scheduled_time` = NOW()+1 h (both) | scheduled, +1 h | yes |
| Auto Retry | `send_utility_fallback` | **Live** | Retry count ≥ max (forced to 1), fallback forced on, previous failure had no fallback | `time_after_1_minute` (both) | scheduled, +1 min | **yes, and it must be** (see below) |
| Response | `Send_Utility_Fallback` | **Test** | Incoming text is exactly `test_utility_fallback`. Checked **first**, before the live logic, on every Incoming message | `time_after_1_minute` (both) | scheduled, +1 min | yes |
| Response | `process_original_message` | **Live** | The reply's message → its Scheduled SMS has `wa_is_utility_fallback__c = true` and a `wa_utility_fallback_template__c` | **neither set** | **immediate** | **no (deleted)** |

The "immediately" in `send_retry_immediately` and in the rule label means "+1 minute **scheduled**", not an immediate send. That looks deliberate: it keeps the Scheduled SMS record. Don't "simplify" it into a dateless insert.

## Why the timing choices matter

1. **The utility fallback must be scheduled.** The response flow finds the fallback like this: Incoming `$Record` → `tdc_tsw__Message__r` (the utility message the customer replied to) → `tdc_tsw__Scheduled_SMS__r` → reads `wa_is_utility_fallback__c`, `wa_utility_fallback_template__c` and `wa_utility_fallback_source__c`. If the fallback were sent immediately, the Scheduled SMS would be deleted and the link blank. The reply would then match nothing, and the original marketing template would **never be re-sent**, with no error anywhere.
2. **The re-send of the original is immediate, which is fine today.** Nothing reads its Scheduled SMS afterwards. As a result:
   - the re-sent marketing SMS History has **no link back** to the fallback or the original failure. Reporting has to go through `wa_utility_fallback_processed__c` on the original failed message;
   - if the re-send fails again with 131049, the Auto Retry flow treats it as a **new failure** in the same chain (same related record + template within 24 h). The previous failure already has `wa_utility_fallback_initiated__c = true`, so it stops there. If you ever need to track the re-send (to cap it, or report delivery), schedule it +1 min and store the source on it.
3. **The retry is scheduled, but nothing reads its Scheduled SMS.** Retry chains are inferred from SMS History (same related record + template + failed + 24 h), not through the Scheduled SMS. This is partly *because* the first, original send is usually immediate (bulk or UI) and has no Scheduled SMS to link to.
4. **+1 min is really "next minute".** The package truncates `Scheduled_Time__c` to the minute, so the actual delay is 0–60 s. For 131049 that's effectively an immediate retry, and it recovered 0/7 on 2026-09-28.

## Test branch: what it does and what it leaves behind

- **Trigger:** anyone, on any WhatsApp number connected to the org, sends `test_utility_fallback`. There's no user, profile or number check.
- **Sends** the hardcoded utility template `a0EdN000003YjU1UAK` back to the sender, with `wa_is_utility_fallback__c = true` and `wa_utility_fallback_template__c = a0EdN000003YjSPUA0` (`my_first_marketing`). It sets **no `wa_utility_fallback_source__c`**, because no failed message exists.
- **The customer replies → the live branch runs:** it re-sends `my_first_marketing` immediately. `Update_Utility_Fallback_Source` then filters on a blank Id and updates nothing. That's harmless, but it means a test run never sets `wa_utility_fallback_processed__c`.
- `Channel__c` is hardcoded `'WhatsApp'`, and `Opportunity__c` ← `Related_Object_Id__c` (so it fails for non-Opportunity senders).
- **Dev-org runs:** on 2026-12-16 there were 5 test sends (07:14, 07:18, 07:19, 07:22, 07:24). The last two were delivered, and both "Approve!" replies re-sent the marketing template (delivered 07:23:31 and 07:25:27). The first three are **stuck** (Status blank, `Next_SMS_Send_Date__c` still set, never sent), and the cause hasn't been found. Older stuck test rows from 2026-08-27 include one with `Scheduled_Time__c = 1899-12-31`.
- Because it's checked first, a customer who types `test_utility_fallback` as a *reply* to a real fallback gets the test path, not the live one.

**For production:** remove the test branch. If a test path is needed, gate it behind the master switch **and** an allow-list of internal sender numbers in Custom Metadata.

## Variables and settings per branch

| Variable / formula | Declared | Actually used | Notes |
| --- | --- | --- | --- |
| `wa_max_retries_allowed` | input, default 4 | **1** (overwritten by `set_max_retries_allowed`) | Live |
| `wa_is_utility_fallback_enabled` | input, default false | **true** (overwritten by `Allow_Utility_Fallback` on the fallback path) | Live |
| `time_after_1_minute` | NOW()+60 s | retry, fallback, test | truncated to the minute by the package |
| `scheduled_time` | NOW()+1 h | dormant 1-hour retry only | |
| `f1hourlater`, `f3hourlater`, `f5hourlater`, `current_time` | formulas | **unused** | Look like planned backoff steps |
| `wa_date_and_time_yesterday` | NOW()-1 | retry-chain look-back | 24 h |
| `asd`, `count`, `last_retry_count` | variables | **unused** | Leftovers |
