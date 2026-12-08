# Manish Minerals prod: Call Anchor owner backfill (2026-11-26)

Moved Call Anchor records owned by the integration user (Apeksha Nair, `0056F00000B86YyQAJ`) to the agent's
mapped user, following `OWNER_USERNAME_BY_AGENT_MOBILE` in `CallAnchorWebService`.

| Object     | Updated | → Sales (`0056F00000CEMKeQAP`) | → Management (`0056F00000CEMKhQAP`) |
| ---------- | ------- | ------------------------------ | ----------------------------------- |
| Task       | 753     | 651                            | 102                                 |
| Enquiry__c | 417     | 395                            | 22                                  |

Scope: only records owned by the integration user.

- Tasks: `Call_Anchor_Call_Id__c` is set and the agent mobile is mapped.
- Enquiries: created by the webhook, i.e. by the integration user within 5 s of their first Call Anchor Task,
  with `Phone__c` equal to that call's callee phone.

Calls from Vaishali, Manish Nevatia and the test agent were left alone: their user has an Identity licence.

## Files

- `tasks_backup.csv`, `enquiries_backup.csv`: all Call Anchor Tasks and linked Enquiries, as they were before the update.
- `ROLLBACK_*_changed_ids.csv`: every changed record, as `Id,OwnerId` (new) and `OldOwnerId`.

## Rollback

Build an `Id,OwnerId` CSV from the `Id` and `OldOwnerId` columns, then run
`sf data update bulk -o "Manish Minerals - Production" --sobject <Task|Enquiry__c> --file <csv>`.
Check first that the records haven't been reassigned since.
