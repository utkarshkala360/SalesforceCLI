# 02 · Design notes around the package

## Wunderbar "Source Name" (report name for bulk sends), 2026-12-03

Goal: show which report a bulk WhatsApp send came from on each SMS History row. Every attempt was rolled back from prod and sandbox:

| Option | Result |
| --- | --- |
| Before-insert trigger on `tdc_tsw__Message__c` | Rejected: it runs inside the package's own save. |
| Formula reading Custom Metadata slots + a scheduled sync job | Worked, but capped at about 25 reports (4,000-byte formula limit, ~141 bytes per CASE pair; 26–27 is the ceiling). Too limited. |
| Lookup on SMS History, filled by a job | Unlimited, but one write per report-sent message. Not chosen. |

Lesson: state the capacity and write-count trade-off up front before proposing anything on package objects.

## Destructive deploys

Removing `SMSHistoryTrigger` from sandbox-wunderbar with `--post-destructive-changes` also deleted the **local** same-named files in prod-wunderbar (the org deletion only hits the target). After any destructive deploy, check other customer folders that share the component names, and restore them with a read-only retrieve from their own org if needed.
