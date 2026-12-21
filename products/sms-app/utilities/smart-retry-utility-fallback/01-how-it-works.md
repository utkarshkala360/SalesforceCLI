# 01 · How it works

## Objects and how records link

```
tdc_tsw__Message_Template__c   (template; x360I__Meta_Category__c = MARKETING / UTILITY)
        ▲ SMS_Template__c                           ▲ wa_utility_fallback_template__c (original marketing template)
        │                                           │
tdc_tsw__Scheduled_Sms__c  ── creates (package ScheduleSMSTrigger) ──▶  tdc_tsw__Message__c (Outgoing)
        │  wa_is_utility_fallback__c                                         ▲            ▲
        │  wa_utility_fallback_source__c ──────────────────────────────────┘            │
        │                    (the failed Outgoing message that caused the fallback)       │ tdc_tsw__Message__c
        ▲ tdc_tsw__Scheduled_SMS__c (on the Outgoing message)                             │ (reply context)
                                                                          tdc_tsw__Message__c (Incoming)
```

- Creating a `tdc_tsw__Scheduled_Sms__c` record is how the flows send. The package's `ScheduleSMSTrigger` picks it up. **With `Scheduled_Time__c` and `Next_SMS_Send_Date__c` set** (even +1 min), it sends at that minute, **keeps** the Scheduled SMS, and the Outgoing SMS History points back through `tdc_tsw__Scheduled_SMS__c`. **With both blank**, it sends immediately and **deletes** the Scheduled SMS, so the SMS History link is blank. See [`../../kb/03-scheduled-sms-send-timing.md`](../../kb/03-scheduled-sms-send-timing.md) and the branch map in [05](05-branches-and-send-timing.md).
- An **Incoming** reply points to the message it answered through `tdc_tsw__Message__c` (the WhatsApp reply context, such as a quick-reply tap). The response flow follows **Incoming → replied-to Outgoing → its Scheduled SMS** to see whether that message was a utility fallback.
- Package triggers already on these objects: `IncomingSmsAlert` and `MessengerUserId` on `tdc_tsw__Message__c`, and `ScheduleSMSTrigger` on `tdc_tsw__Scheduled_Sms__c`.

## Custom fields (7)

All were created without a description or help text. API names use lowercase `wa_` (this predates the repo's naming rule; don't rename them in orgs that already have them).

| Object | Field | Type | Written by | Meaning |
| --- | --- | --- | --- | --- |
| SMS History | `wa_retry_count__c` | Number(18,0) | Auto Retry flow | Retry number of this failed message in its chain: 1 = first failure (a retry was scheduled), 2 = second… Blank on a message that went to fallback. |
| SMS History | `wa_retry_scheduled__c` | Checkbox | Auto Retry flow | A retry Scheduled SMS was created for this failed message. **Nothing reads it.** |
| SMS History | `wa_utility_fallback_initiated__c` | Checkbox | Auto Retry flow | A utility fallback was scheduled for this failed message. Read as an "already sent once" guard, but only on the *previous* failure (see gaps). |
| SMS History | `wa_utility_fallback_processed__c` | Checkbox | Response flow | The customer replied to the fallback and the original template was re-sent. **Nothing reads it** (see gaps). |
| Scheduled SMS | `wa_is_utility_fallback__c` | Checkbox | Both flows | This scheduled send is a utility fallback. |
| Scheduled SMS | `wa_utility_fallback_source__c` | Lookup(SMS History) | Auto Retry flow | The failed Outgoing message that caused the fallback. |
| Scheduled SMS | `wa_utility_fallback_template__c` | Lookup(Message Template) | Both flows | The **original marketing template** to re-send when the customer replies. |

## Flow 1: `auto_retry_test` ("UK Experiments - Auto Retry with Utility Fallback")

Record-triggered, **after save, on update** of `tdc_tsw__Message__c`, "only when a record is updated to meet the condition requirements":
`Name = 'Outgoing' AND tdc_tsw__Status__c = 'failed' AND tdc_tsw__Error_Code__c = '131049'`.
(It fires when the package's delivery-status update marks the message failed.)

```
Get previous failure ─▶ Set max retries (=1) ─▶ Retry count ≥ max OR max = 0 ?
                                                   │ no                                  │ yes
                                                   ▼                                     ▼
                                     Send/Schedule (always "immediately")     Allow fallback (=true)
                                       │                                                 ▼
                                       ▼                                    Fallback enabled? ── no ─▶ end
                         Create Scheduled SMS: same template,                           │ yes
                         same sender/to, send in 1 min                                  ▼
                                       ▼                                 Previous failure already had a
                         Update $Record: retry_count = prev+1,            fallback? ── yes ─▶ end
                                         retry_scheduled = true                         │ no
                                                                                        ▼
                                                                Create Scheduled SMS: UTILITY template (hardcoded Id),
                                                                is_utility_fallback = true, source = $Record,
                                                                fallback_template = $Record's template, send in 1 min
                                                                                        ▼
                                                                Update $Record: utility_fallback_initiated = true
```

Step by step:

1. **`get_failed_template_history_last_24_hours`**: finds the most recent *other* failed SMS History for the same `Related_Object_Id__c` **and** the same template, created in the last 24 h and before this record. This "previous failure" is how the chain is counted. There's no explicit link between a retry and its original.
2. **`set_max_retries_allowed`**: sets `wa_max_retries_allowed = 1`, which **overwrites** the input variable's default of 4.
3. **`wa_check_max_retries`**: `previous.wa_retry_count__c >= max` **or** `max = 0` → fallback branch. Otherwise → retry. On the first failure there's no previous record, so the null comparison is false and it retries.
4. **Retry branch** (`send_schedule_message`): the "Active- Trigger Immediately" rule is `$Organization.Id IS NOT NULL`, which is always true. It's a hardcoded on-switch for the live 1-minute path. So it always uses **`send_retry_immediately`**. Despite the name, that is a **scheduled** send at NOW()+1 min, which keeps the Scheduled SMS. The 1-hour retry `wa_retry_after_1_hour` is the dormant alternative. Then **`wa_update_retry_info`** writes `wa_retry_count__c = previous + 1` (or 1) and `wa_retry_scheduled__c = true` to `$Record`.
5. **Fallback branch**: `Allow_Utility_Fallback` sets `wa_is_utility_fallback_enabled = true` (overwrites the input default `false`). Then `Check_if_Utility_Fallback_has_been_processed` checks whether the previous failure already has `wa_utility_fallback_initiated__c`. If not, **`send_utility_fallback`** creates a Scheduled SMS with the **hardcoded** utility template `a0EdN000003YjU1UAK` (`status_update_v1`, dev org) and sets `wa_is_utility_fallback__c`, `wa_utility_fallback_source__c = $Record.Id` and `wa_utility_fallback_template__c = $Record.SMS_Template__c`. **`wa_update_utility_fallback_info`** then sets `wa_utility_fallback_initiated__c = true` on `$Record`.

Fields copied to every Scheduled SMS it creates: `Name` and `Related_Object_Id__c` ← `Related_Object_Id__c`, **`Opportunity__c` ← `Related_Object_Id__c`** (a lookup to Opportunity: this fails for any other object), `Channel__c`, `Phone_Api__c` (recipient) ← `ToNumber__c`, `Sender_Number__c` ← `Sender_Number__c`, and `Scheduled_Time__c` / `Next_SMS_Send_Date__c`.

With max = 1, a single message goes: **fail → retry (count 1) → fail → fallback**, so the customer receives at most 2 marketing attempts and 1 utility message.

## Flow 2: `Handle_Utility_Fallback_Responses` ("UK Experiments - Handle Utility Fallback - Responses")

Record-triggered, **after save, on create** of `tdc_tsw__Message__c` where `Name = 'Incoming'`. There are no other entry conditions, so it runs on **every** incoming message in the org.

1. **`Test_Utility_Fallback_a`** (TEST branch, checked first): if the message text is exactly `test_utility_fallback`, it sends a test fallback to the sender (**hardcoded** utility template `a0EdN000003YjU1UAK` with fallback template `a0EdN000003YjSPUA0` `my_first_marketing`) and stops. This is a test hook that any customer can trigger.
2. **`fetch_connected_scheduled_sms`**: gets the Scheduled SMS behind the message being replied to (`$Record.tdc_tsw__Message__r.tdc_tsw__Scheduled_SMS__r.Id`).
3. **`check_utility_fallback_eligibility`**: continues only if that Scheduled SMS exists, has `wa_is_utility_fallback__c = true` and has a `wa_utility_fallback_template__c`.
4. **`process_original_message`**: creates a Scheduled SMS with the **original marketing template**, with `Sender_Number__c` ← incoming `ToNumber__c` (our number) and `Phone_Api__c` ← incoming `Sender_Number__c` (the customer). It sets no scheduled time, so the package sends **immediately** and then **deletes this Scheduled SMS**. The re-sent marketing SMS History has no Scheduled SMS link. This is the only immediate send in the add-on (see [05](05-branches-and-send-timing.md)).
5. **`Update_Utility_Fallback_Source`**: sets `wa_utility_fallback_processed__c = true` on the original failed message (`wa_utility_fallback_source__c`).

Note: **any** reply to the fallback message counts, including "STOP" or "not interested". It isn't limited to the quick-reply button.

## Sequence

```mermaid
sequenceDiagram
  participant SF as SMS App (package)
  participant M as Meta
  participant F1 as Auto Retry flow
  participant F2 as Response flow
  participant C as Customer
  SF->>M: Marketing template
  M-->>SF: failed 131049
  SF->>F1: SMS History updated (failed)
  F1->>SF: Scheduled SMS (same template, +1 min)
  SF->>M: Retry
  M-->>SF: failed 131049
  SF->>F1: SMS History updated (failed, count ≥ max)
  F1->>SF: Scheduled SMS (UTILITY template, +1 min, fallback_template = original)
  SF->>M: Utility template
  M->>C: Delivered
  C->>SF: Reply ("Approve!")
  SF->>F2: Incoming SMS History created
  F2->>SF: Scheduled SMS (original marketing template, now)
  SF->>M: Marketing template (service window open)
  M->>C: Delivered
```

## Meta error codes involved

| Code | Meaning | Relevance |
| --- | --- | --- |
| 131049 | Not delivered "to maintain healthy ecosystem engagement": per-user marketing template limit | The only error code that triggers this add-on. Meta advises against immediate retries. |
| 131026 | Message undeliverable (not a WhatsApp user, old app, terms not accepted) | Not retryable. Caused the 2026-09-02 runaway loop in an earlier version ([03](03-gaps-and-risks.md#2-past-incident-runaway-loop-2026-09-02)). |
