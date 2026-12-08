# Manish Minerals prod: Pooja Team Member backfill (2026-11-26)

Pooja Chavan's Call Anchor Tasks had a blank `Team_Member__c`. The webhook's `TEAM_MEMBER_BY_AGENT_MOBILE` only had her
old number (919319300765), and she calls from 918657471239. Because of this, her Call Anchor calls were missing from
the "Pooja Daily Calls" report, which filters on Team Member.

- The code fix adds 918657471239 to the map and keeps the old number (deploy `0AfOX000001Luxt0AC`).
- The backfill set `Team_Member__c = 'Pooja Chavan'` on 240 Tasks that had `Call_Anchor_Call_Id__c` set, a blank
  `Team_Member__c`, and `Call_Anchor_Agent_Mobile__c` = +918657471239. 2 were done as a test, then 238 in bulk, with 0 failures.

## Files

- `tasks_backup.csv`: the 240 Tasks before the update (`Team_Member__c` was blank on all of them).
- `ROLLBACK_tasks_changed_ids.csv`: the IDs that were changed. To roll back, set `Team_Member__c` back to blank on these.
