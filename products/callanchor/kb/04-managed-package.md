# 04 · Managed package `x360_callanchor` (decisions, 2026-11-12)

A unified 2GP managed package for **new** customers. Existing customer folders stay as they are. Source of truth: `../sf_package_call_anchor/docs/DESIGN.md`. This page is a summary and may lag behind it.

- **Security:** strict CRUD/FLS/sharing. No security review yet.
- **Config:** Custom Metadata + a setup LWC app, used by our team and by customer admins.
- **Agent mapping:** a packaged User phone field, editable in bulk from the setup app. Fallback: a User phone field, then the running/integration user, or skip (option).
- **Matching:** an ordered chain of objects (e.g. Opportunity → Lead → Contact) with configurable phone fields per step, related-record matching (Opportunity via Account/Contact), and disposition-field → record-field filters (project, brand, department). Phone match on the last X digits (default 10). Agent department is not used for routing.
- **Multiple matches:** log on one record only (the recording syncs to one record): newest created, newest modified, oldest, or reject, set globally. **No match:** log without a parent, or skip.
- **Records:** the call log is a closed Task (Call) and the follow-up is an open Task. Both can be switched to custom objects. The follow-up date/time maps to Date, Time or DateTime fields. The same `call.id` always updates the existing record. Field mapping is fully configurable (table view). The default Subject is `Call - {call.callType} - {calc.calleeName}`.
- **Permission sets:** the admin assigns them. The setup app offers all users / admins only / custom.
- **UI:** the recording player and reports/dashboards are mandatory (Task-based; they must adapt if a custom call-log object is chosen). No screen-flow popup.
- **Extensibility:** a global plugin with `beforeMatch` / `afterMatch` / `afterLog`, plus the `Call_Logged__e` platform event. Disposition filters can split on a delimiter.
- **ECA:** packaged with global OAuth. The package surfaces the Consumer Key/Secret, Refresh Token and Webhook URL for the Call Anchor portal.
- **Response contract:** POST/GET `/x360_callanchor/CallAnchorWebhook/v1/` (GET = health check). Root keys: `code`, `status`, `recordId`, `event`, `relatedRecords`, `log`.
  - `recordId` (the call-log Id, null when nothing is logged) must be the **only** root key ending in "Id". There's no `callId` at the root, because the app picks the recording parent from root Id-like keys.
  - `relatedRecords` is keyed by role (callLog / followUp / matched / agent), for debugging only.
  - Config skips return 2XX (`CALL_SKIPPED`). The log is always on, with no masking. Duplicate recording Files on re-sync are accepted. No webhook log storage.
