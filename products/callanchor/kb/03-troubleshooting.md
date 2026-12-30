# 03 · Troubleshooting (symptom → cause → fix)

| Symptom | Cause | Fix |
| --- | --- | --- |
| Webhook returns 500, or tests fail with `No such column 'Call_Anchor_…__c' on entity 'Task'` | The running user (the connecting user, or the test user) has no FLS on new fields | Assign the feature permission set to the user who connected the app; in tests, `runAs` a user holding it |
| Tests fail with "Variable does not exist: tmpVar1" or "fields being inaccessible on Sobject User" | User field deployed in the same deploy as the Apex that uses it, **or** Task/Event field permissions wiped by an `Activity.X` permset redeploy | Deploy the field first; use `Task.X` / `Event.X` in the permission set and verify with the FieldPermissions query |
| Permission set deploy "Succeeded" but users lost field access | `Activity.X` entries on redeploy | Same as above |
| Integration stops after a person leaves | The webhook runs as the user who connected the app; deactivating them revokes the token. Refresh tokens also expire after 365 days. | A customer admin reconnects the app; give them the permission set |
| Duplicate recordings on Tasks | Apex downloads `recordingUrl` | Remove it; the app uploads the File itself |
| Recording shows on one Task only | The app attaches the File to one Task of the call | Read-side: `CallAnchorRecordingController` reads sibling Tasks by `Call_Anchor_Call_Id__c` |
| Follow-up Tasks get the "Call" record type | Permset-granted record type became the default | Set `RecordTypeId` explicitly on every insert |
| Customer receives e-mail or WhatsApp again after a call | A flow fires on any Lead or Opportunity update (no ISCHANGED) | Don't update those records, or put it behind an off-by-default flag; point out the flow |
| Lead owner changed after a CLI or REST update | Lead assignment rule fires on REST updates | PATCH with `Sforce-Auto-Assign: FALSE` (`critical-instructions/data-operations.md`) |
| Agent not found | Phone format differs, user inactive, or field empty | Last-10-digit match; check `Call_Anchor_Phone_Mapping` list view |
| App keeps retrying | Webhook returned non-2XX for a config skip | Return 2XX with a skip status |

## Report XML on custom report types

- Column tokens use `$`: `Task$CreatedDate`, `Obj$Lookup__c.Field__c`. The dot tokens shown by the Analytics REST describe are invalid in metadata.
- Buckets can't use Phone fields; use a text formula copy.
- Matrix or summary reports with `showDetails=false` still need at least one `<columns>` entry, and columns can't repeat a grouping field.
- Remove `<language>` from `<filter>`. Booleans come back as `0`/`1`.
- On prod, `--dry-run` can't use `NoTestRun`; leave out `--test-level` for metadata-only deploys.
- After deploying, run each report via `/analytics/reports/<id>?includeDetails=false` to confirm it returns rows.
- Row-level formulas (`customDetailFormulas`) are rejected on "A with or without B" (outer-join) report types: `columns-field: Invalid value specified: CDF1`. Use an inner-join type.
- At most 2 row-level formulas per report (`cannot exceed 2 custom detail fields`).
- Grouping by a row-level formula fails (`Grouping: Invalid value specified: CDF1`) when the formula reads child-object fields, or when the report is a matrix and the formula is a column grouping. Group by real fields and sum a numeric formula instead.
- Report `description` max 255 characters.
- Date values in filter `criteriaItems` use the deploying user's locale (`12/14/2026` on Wunderbar), not ISO; `timeFrameFilter` start/end dates stay ISO.
- Joined reports (`MultiBlock`) can mix standard and custom report types on the same base object (Opportunity): blocks on the standard type use `joinTable` `o`, custom types `Opportunity`; common grouping `STAGE_NAME` / `OPPORTUNITY_NAME`. Cross-block formula: `B1#RowCount + B2#RowCount`.
- SMS History: SMS/MMS bulk sends also carry `tdc_tsw__Batch_Job_ID__c`; filter on Channel = WhatsApp when counting bulk WhatsApp.
