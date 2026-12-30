# 04 · Rollout checklist (customer org)

Use this when installing Smart Retry + Utility Fallback in a customer org. Global rules (`critical-instructions/`) and the SMS App rules apply as well.

## Decide first (ask the user)

- [ ] How to resolve the "no code inside package saves" clash: async path, scheduled design, or keep the after-save flow ([03 §1](03-gaps-and-risks.md#1-rule-clash-runs-inside-the-packages-save)).
- [ ] Field naming for new installs: keep `wa_*` or switch to the repo convention ([03 §6](03-gaps-and-risks.md#6-repo-conventions-needed-before-productising)).
- [ ] Max retries, retry delay/backoff, and which replies unlock the original ([02](02-configuration.md)).

## Prerequisites in the customer org

- [ ] SMS App (`tdc_tsw`) installed, with a WhatsApp sender connected.
- [ ] At least one **approved UTILITY** template (`x360I__Meta_Category__c = UTILITY`, `x360I__Meta_Status__c = APPROVED`) with a quick-reply button, plus the marketing templates it covers. Fill in the template map.
- [ ] Which objects the sends come from (Opportunity / Lead / Contact). Fix the `Opportunity__c` mapping if it isn't only Opportunity.
- [ ] Audit what already fires on `tdc_tsw__Message__c` and `tdc_tsw__Scheduled_Sms__c`: package triggers (`IncomingSmsAlert`, `MessengerUserId`, `ScheduleSMSTrigger`) and **any customer flows on Incoming messages** (auto-replies, lead routing) that would also run on the "Approve!" reply.

## Build (in `customers/<customer>/`, never in `products/`)

- [ ] Fields from `reference/fields/`, with `description` and help text added.
- [ ] Config Custom Metadata `WA_Smart_Retry_Setting__mdt` with its `Default` record. Set `Utility_Template_Id__c` to **this org's** utility template Id. Deploy the flows **inactive** first (they have no master switch).
- [ ] Formulas `WA_Message_State__c` and `WA_Is_Sent__c` / `WA_Is_Delivered__c` / `WA_Is_Read__c` (deploy before the reports), report folder WA Smart Retry, dashboard WA Smart Retry (set its running user and template filter values per org), permission set `WA_Smart_Retry_Reports`; assign the permission set to report users.
- [ ] Flows rebuilt from `reference/flows/`, with: settings read from CMDT (no overwriting Assignments), no hardcoded Ids, the test branch removed, a working delay decision, the processed/opt-out/reply-allow-list checks, an explicit "is this already a fallback?" check, and a `description` on each flow.
- [ ] A permission set granting read on the new fields only.
- [ ] Deploy with `node scripts/sync/deploy.mjs customers/<customer>/…`. Flows deploy as new versions; activate them deliberately.

## Test (sandbox first)

- [ ] 131049 failure → retry scheduled at the configured delay, `wa_retry_count__c` = 1.
- [ ] Retry fails → fallback sent, `wa_utility_fallback_initiated__c` set, Scheduled SMS has `source` and `fallback_template`.
- [ ] Reply with the allowed button → original re-sent and delivered, `processed` set. A second reply → **no** second send.
- [ ] Reply "STOP" → nothing sent.
- [ ] 131026 or another error → nothing happens.
- [ ] The fallback message itself fails → nothing happens (no loop).
- [ ] The fallback Scheduled SMS is **kept** after sending (Status `Success`, linked from its SMS History). If it's missing, the send went out immediately and reply matching will fail.
- [ ] No Scheduled SMS stuck with Status blank and `Next_SMS_Send_Date__c` in the past.
- [ ] Send from a non-Opportunity record → no insert error.
- [ ] Master switch off → nothing happens.

## After go-live

- Report on SMS History grouped by `wa_retry_count__c`, `wa_utility_fallback_initiated__c` and `wa_utility_fallback_processed__c` for recovery rates. Watch for more than N sends per recipient per day (loop canary).
- Record per-customer settings and results in `customers/<customer>/docs/sms-app/`.
