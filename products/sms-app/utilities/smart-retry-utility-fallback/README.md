# Smart Retry + Utility Fallback (WhatsApp)

When Meta refuses a WhatsApp **marketing** template with error **131049** ("not delivered to maintain healthy ecosystem engagement", the per-user marketing limit), this add-on:

1. **Smart Retry:** re-sends the same template, up to a maximum number of retries.
2. **Utility Fallback:** once the retries run out, it sends a **utility** template instead (for example "Your approval is pending, tap Approve"). Meta's per-user marketing limit doesn't apply to utility templates.
3. **Response handling:** when the customer replies to that utility message, the reply opens the 24-hour customer service window, and the add-on re-sends the **original marketing template**.

It is built only from SMS App objects plus 7 custom fields and 2 record-triggered flows. There's no Apex.

| | |
| --- | --- |
| Status | **v2** (config-driven, async) is **active** in `--dev-utkarsh--` (org alias "Utkarsh - Dev") since 2026-12-18; the "UK Experiments" prototype flows are deactivated. Cut to 8 settings, plus a final-state formula, reports and a permission set, on 2026-12-21. See [06](06-v2-config-driven-flows.md). **Alerts** on utility fallback problems (email to help@360degreeapps.com + bell to SMS App users) since 2026-12-30. Not installed in any customer org. |
| Reads/writes | `tdc_tsw__Message__c` (SMS History), `tdc_tsw__Scheduled_Sms__c` (Scheduled SMS), `tdc_tsw__Message_Template__c` |
| Channel | WhatsApp (the trigger is a Meta error code) |
| Last reviewed | 2026-12-18, from the live dev org (both flows: active version = latest version) |

## Proven in the dev org (2026-09-28 test)

Seven Opportunities were sent `my_first_marketing` (MARKETING):

| Time (UTC) | What happened |
| --- | --- |
| 08:44:43 | 7 × original send → `failed` / 131049. The flow sets `wa_retry_count__c = 1` and schedules a retry. |
| 08:45:16 | 7 × retry (1 min later) → **all failed again** with 131049. Max retries (1) reached → utility fallback `status_update_v1` (UTILITY) scheduled, `wa_utility_fallback_initiated__c = true`. |
| 08:46:05 | Utility template → **Delivered**. |
| 08:46:24 | Customer taps quick reply "Approve!" → the original marketing template is re-sent at 08:46:31 → **Delivered**. Source message marked `wa_utility_fallback_processed__c = true`. |

So the fallback path works: **the reply-unlocked marketing template was delivered**. The 1-minute retry recovered **0 of 7**, which means the retry delay as built doesn't help with 131049 (see [02-configuration.md](02-configuration.md)).

## Files

| File | Covers |
| --- | --- |
| [01-how-it-works.md](01-how-it-works.md) | Data model, both flows step by step, field lifecycle, how records link, sequence diagram |
| [02-configuration.md](02-configuration.md) | Every hardcoded value that should be configurable, and a proposed Custom Metadata design |
| [03-gaps-and-risks.md](03-gaps-and-risks.md) | Bugs, dead branches, rule clashes, and the 2026-09-02 runaway loop (180 sends) |
| [04-rollout-checklist.md](04-rollout-checklist.md) | What to change and check before installing in a customer org |
| [06-v2-config-driven-flows.md](06-v2-config-driven-flows.md) | v2 as built: the 8 settings, what's fixed in the flows, step-by-step behaviour, reports and report links, history of removed settings |
| [settings-and-behaviour.html](settings-and-behaviour.html) | Admin reference page: the 8 settings, where to edit them, exits of each flow, retry-timing calculator, reports with links ([artifact](https://claude.ai/artifact/5X5VhhmkLJzkmyX5cpJeyw)) |
| [05-branches-and-send-timing.md](05-branches-and-send-timing.md) | Live, dormant and test branches; which sends are immediate and which scheduled, and why the fallback must stay scheduled |
| [`reference/`](reference/) | Flow and field XML as retrieved from `--dev-utkarsh--` on 2026-12-18. **For reading only. Don't deploy it as-is** (it has hardcoded dev-org record IDs). |

## Before you install this anywhere

- It clashes with the SMS App rule **"No code inside the package's own saves"** ([`../../README.md`](../../README.md)): `auto_retry_test` is an after-save flow on `tdc_tsw__Message__c` that updates `$Record`. Before installing it in a customer org, **ask the user** how to resolve this. [03-gaps-and-risks.md](03-gaps-and-risks.md#1-rule-clash-runs-inside-the-packages-save) lists the options.
- It does DML in production (it creates Scheduled SMS records, which **send messages**). Apply the zero-side-effects audit in `critical-instructions/00-safety-and-deploy.md`, and keep it behind a setting that is off by default.
